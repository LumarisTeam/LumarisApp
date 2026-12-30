import 'dart:convert';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:crypto/crypto.dart';

import 'models.dart';

class ImportInfo {
  const ImportInfo({
    required this.uri,
    required this.prefix,
    required this.show,
    required this.hide,
  });

  final String uri;
  final String? prefix;

  /// `null` means no `show` combinator (all names visible).
  final Set<String>? show;
  final Set<String> hide;

  bool exposes(String name) {
    if (hide.contains(name)) return false;
    final allowed = show;
    return allowed == null || allowed.contains(name);
  }
}

class FileContext {
  FileContext._({
    required this.relativePath,
    required this.content,
    required this.unit,
    required this.imports,
    required List<int> lineStarts,
  }) : _lineStarts = lineStarts;

  final String relativePath;
  final String content;
  final CompilationUnit unit;
  final List<ImportInfo> imports;
  final List<int> _lineStarts;

  static FileContext parse(String relativePath, String content) {
    final result = parseString(
      content: content,
      path: relativePath,
      throwIfDiagnostics: false,
    );
    if (result.errors.isNotEmpty) {
      final first = result.errors.first;
      throw GovernanceError(
        '无法解析 $relativePath: ${first.diagnosticCode.lowerCaseName} '
        '(偏移 ${first.offset})',
      );
    }
    final imports = <ImportInfo>[];
    for (final directive in result.unit.directives) {
      if (directive is! ImportDirective) continue;
      final uri = directive.uri.stringValue;
      if (uri == null) continue;
      final showCombinator = directive.combinators
          .whereType<ShowCombinator>()
          .firstOrNull;
      final hideNames = <String>{};
      for (final combinator
          in directive.combinators.whereType<HideCombinator>()) {
        hideNames.addAll(combinator.hiddenNames.map((id) => id.name));
      }
      imports.add(
        ImportInfo(
          uri: uri,
          // ignore: experimental_member_use
          prefix: directive.prefixName?.lexeme,
          show: showCombinator?.shownNames.map((id) => id.name).toSet(),
          hide: hideNames,
        ),
      );
    }
    return FileContext._(
      relativePath: relativePath,
      content: content,
      unit: result.unit,
      imports: imports,
      lineStarts: _computeLineStarts(content),
    );
  }

  ({int line, int column}) position(int offset) {
    var low = 0;
    var high = _lineStarts.length - 1;
    while (low < high) {
      final mid = (low + high + 1) >> 1;
      if (_lineStarts[mid] <= offset) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return (line: low + 1, column: offset - _lineStarts[low] + 1);
  }

  bool importsUri(String uri) => imports.any((item) => item.uri == uri);

  String? prefixForUri(String uri) {
    for (final item in imports) {
      if (item.uri == uri) return item.prefix;
    }
    return null;
  }

  /// Whether [prefix] (or an unprefixed import when null) can expose [name]
  /// from [uri].
  bool exposes(String uri, String? prefix, String name) {
    for (final item in imports) {
      if (item.uri == uri && item.prefix == prefix && item.exposes(name)) {
        return true;
      }
    }
    return false;
  }
}

List<int> _computeLineStarts(String source) {
  final starts = <int>[0];
  for (var i = 0; i < source.length; i++) {
    if (source.codeUnitAt(i) == 0x0A) starts.add(i + 1);
  }
  return starts;
}

String normalizeNode(AstNode node) {
  final masked = _maskStringLiterals(node.toSource());
  return masked
      .replaceAll(RegExp(r'\b\d+(?:\.\d+)?\b'), '<num>')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String _maskStringLiterals(String source) {
  final out = StringBuffer();
  var i = 0;
  bool isIdentChar(String char) => RegExp(r'[A-Za-z0-9_$]').hasMatch(char);
  while (i < source.length) {
    var raw = false;
    if (source[i] == 'r' &&
        i + 1 < source.length &&
        (source[i + 1] == "'" || source[i + 1] == '"') &&
        (i == 0 || !isIdentChar(source[i - 1]))) {
      raw = true;
      i++;
    }
    if (i >= source.length) break;
    final quote = source[i];
    if (quote == "'" || quote == '"') {
      final triple =
          i + 2 < source.length &&
          source[i + 1] == quote &&
          source[i + 2] == quote;
      final delimiter = triple ? quote * 3 : quote;
      i += delimiter.length;
      while (i < source.length) {
        if (!raw && source[i] == r'\') {
          i += 2;
          continue;
        }
        if (source.startsWith(delimiter, i)) {
          i += delimiter.length;
          break;
        }
        i++;
      }
      out.write('<str>');
    } else {
      out.write(source[i]);
      i++;
    }
  }
  return out.toString();
}

String fingerprintFor({
  required String rule,
  required String file,
  required String declaration,
  required AstNode node,
}) {
  final normalized = '$rule|$file|$declaration|${normalizeNode(node)}';
  return sha256.convert(utf8.encode(normalized)).toString().substring(0, 12);
}

GovernanceFinding makeFinding({
  required FileContext file,
  required String rule,
  required String declaration,
  required AstNode node,
  int? offset,
}) {
  final at = file.position(offset ?? node.offset);
  return GovernanceFinding(
    rule: rule,
    file: file.relativePath,
    line: at.line,
    column: at.column,
    declaration: declaration,
    fingerprint: fingerprintFor(
      rule: rule,
      file: file.relativePath,
      declaration: declaration,
      node: node,
    ),
  );
}

/// Visitor that tracks enclosing declaration names for stable fingerprints.
abstract class ScopedVisitor extends RecursiveAstVisitor<void> {
  final List<String> _scopes = <String>[];

  String get declaration => _scopes.isEmpty ? '<top-level>' : _scopes.join('.');

  List<String> get scopeStack => List.unmodifiable(_scopes);

  void pushScope(String name) => _scopes.add(name);

  void popScope() => _scopes.removeLast();

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    pushScope(node.namePart.typeName.lexeme);
    super.visitClassDeclaration(node);
    popScope();
  }

  @override
  void visitMixinDeclaration(MixinDeclaration node) {
    pushScope(node.name.lexeme);
    super.visitMixinDeclaration(node);
    popScope();
  }

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    pushScope(node.namePart.typeName.lexeme);
    super.visitEnumDeclaration(node);
    popScope();
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    pushScope(node.name?.lexeme ?? '<unnamed>');
    super.visitExtensionDeclaration(node);
    popScope();
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    pushScope(node.name.lexeme);
    super.visitMethodDeclaration(node);
    popScope();
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    pushScope(node.name?.lexeme ?? 'new');
    super.visitConstructorDeclaration(node);
    popScope();
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    pushScope(node.name.lexeme);
    super.visitFunctionDeclaration(node);
    popScope();
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    for (final variable in node.fields.variables) {
      pushScope(variable.name.lexeme);
      variable.initializer?.accept(this);
      popScope();
    }
  }

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) {
    for (final variable in node.variables.variables) {
      pushScope(variable.name.lexeme);
      variable.initializer?.accept(this);
      popScope();
    }
  }
}

bool isStringLiteralExpression(Expression expression) {
  return expression is SimpleStringLiteral ||
      expression is StringInterpolation ||
      expression is AdjacentStrings;
}

/// Returns only the literal (non-interpolated) text segments.
String literalText(Expression expression) {
  if (expression is SimpleStringLiteral) return expression.value;
  if (expression is StringInterpolation) {
    final buffer = StringBuffer();
    for (final element in expression.elements) {
      if (element is InterpolationString) {
        buffer.write(element.value);
      }
    }
    return buffer.toString();
  }
  if (expression is AdjacentStrings) {
    return expression.strings.map(literalText).join();
  }
  return '';
}

final RegExp _visibleLetter = RegExp(
  r'[A-Za-z\u00C0-\u024F\u0370-\u03FF\u0400-\u04FF\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]',
);

bool hasVisibleLetters(String text) => _visibleLetter.hasMatch(text);
