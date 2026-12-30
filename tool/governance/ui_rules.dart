import 'package:analyzer/dart/ast/ast.dart';

import 'common.dart';
import 'models.dart';

const String bottomSheetRule = 'ui-bottom-sheet-direct';
const String visibleLiteralRule = 'ui-visible-literal';

const Set<String> _copyNamedArguments = <String>{
  'hintText',
  'labelText',
  'helperText',
  'errorText',
  'counterText',
  'prefixText',
  'suffixText',
  'tooltip',
  'semanticLabel',
  'semanticsLabel',
  'label',
  'title',
  'message',
  'text',
};

const Set<String> _flutterUiPackages = <String>{
  'material_ui',
  'flutter/material.dart',
  'flutter/cupertino.dart',
  'flutter/widgets.dart',
  'cupertino_ui',
  'luamris_ui',
};

bool _exposesFlutterName(FileContext file, TypeAnnotation? type, String name) {
  if (type is! NamedType) return false;
  if (type.name.lexeme != name) return false;
  final prefix = type.importPrefix?.name.lexeme;
  return file.imports.any((item) {
    if (item.prefix != prefix || !item.exposes(name)) return false;
    return _flutterUiPackages.any(item.uri.contains);
  });
}

bool _isTextConstructor(FileContext file, InstanceCreationExpression node) {
  if (!_exposesFlutterName(file, node.constructorName.type, 'Text')) {
    return false;
  }
  final constructorName = node.constructorName.name?.name;
  return constructorName == null || constructorName == 'rich';
}

bool _exposesFlutterSymbol(FileContext file, String? prefix, String name) {
  return file.imports.any((item) {
    if (item.prefix != prefix || !item.exposes(name)) return false;
    return _flutterUiPackages.any(item.uri.contains);
  });
}

bool _isTextInvocation(FileContext file, MethodInvocation node) {
  final target = node.target;
  final name = node.methodName.name;
  if (name == 'Text') {
    if (target == null) return _exposesFlutterSymbol(file, null, 'Text');
    if (target is SimpleIdentifier) {
      return _exposesFlutterSymbol(file, target.name, 'Text');
    }
    return false;
  }
  if (name == 'rich' && target is SimpleIdentifier) {
    return _exposesFlutterSymbol(file, null, target.name) &&
        target.name == 'Text';
  }
  return false;
}

void _checkTextArguments(
  FileContext file,
  MethodInvocation node,
  List<GovernanceFinding> findings,
  String declaration,
) {
  final arguments = node.argumentList.arguments;
  if (arguments.isEmpty) return;
  final first = arguments.first;
  if (first is NamedArgument) return;
  if (!_isVisibleString(first.argumentExpression)) return;
  findings.add(
    makeFinding(
      file: file,
      rule: visibleLiteralRule,
      declaration: declaration,
      node: node,
      offset: first.argumentExpression.offset,
    ),
  );
}

bool _isVisibleString(Expression expression) {
  if (!isStringLiteralExpression(expression)) return false;
  final literal = literalText(expression);
  return hasVisibleLetters(literal);
}

class _UiRuleVisitor extends ScopedVisitor {
  _UiRuleVisitor(this.file);

  final FileContext file;
  final List<GovernanceFinding> findings = <GovernanceFinding>[];

  void addFinding(String rule, AstNode node, {int? offset}) {
    findings.add(
      makeFinding(
        file: file,
        rule: rule,
        declaration: declaration,
        node: node,
        offset: offset,
      ),
    );
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'showModalBottomSheet') {
      addFinding(bottomSheetRule, node, offset: node.methodName.offset);
    }
    if (_isTextInvocation(file, node)) {
      _checkTextArguments(file, node, findings, declaration);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (_isTextConstructor(file, node)) {
      final arguments = node.argumentList.arguments;
      if (arguments.isNotEmpty) {
        final first = arguments.first;
        if (first is! NamedArgument &&
            _isVisibleString(first.argumentExpression)) {
          addFinding(
            visibleLiteralRule,
            node,
            offset: first.argumentExpression.offset,
          );
        }
      }
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitNamedArgument(NamedArgument node) {
    final name = node.name.lexeme;
    if (_copyNamedArguments.contains(name) &&
        _isVisibleString(node.argumentExpression)) {
      addFinding(
        visibleLiteralRule,
        node,
        offset: node.argumentExpression.offset,
      );
    }
    super.visitNamedArgument(node);
  }
}

List<GovernanceFinding> scanUiRules(FileContext file) {
  final visitor = _UiRuleVisitor(file);
  file.unit.accept(visitor);
  return visitor.findings;
}
