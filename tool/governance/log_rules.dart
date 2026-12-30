import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'common.dart';
import 'models.dart';

const String logSensitiveRule = 'log-sensitive-direct';
const String logBypassRule = 'log-bypass-exit';

const Set<String> _sensitiveSubstrings = <String>{
  'authorization',
  'cookie',
  'token',
  'password',
  'passwd',
  'secret',
  'apikey',
  'credential',
  'studentid',
  'studentnumber',
  'sessionid',
  '学号',
  '密码',
  '凭据',
  '令牌',
};

const Set<String> _sensitiveExactWords = <String>{
  'pwd',
  'header',
  'headers',
  'body',
  'request',
  'response',
  'requestoptions',
  'query',
  'queryparameters',
  'url',
  'uri',
  'href',
  'endpoint',
  'data',
  'session',
};

bool _looksSensitiveName(String rawName) {
  final normalized = rawName.toLowerCase().replaceAll(
    RegExp(r'[^a-z0-9\u4e00-\u9fff]'),
    '',
  );
  if (normalized.isEmpty) return false;
  if (_sensitiveExactWords.contains(normalized)) return true;
  for (final word in _sensitiveSubstrings) {
    if (normalized.contains(word)) return true;
  }
  return false;
}

final RegExp _credentialInLiteral = RegExp(
  r'''(token|password|passwd|pwd|cookie|secret|authorization|studentid|student_id|学号|密码|凭据|令牌)\s*[:=：]''',
  caseSensitive: false,
);

final RegExp _queryStringPattern = RegExp(r'[?&][A-Za-z0-9_\-]+=');

final RegExp _bearerPattern = RegExp(
  r'\b(bearer|basic)\s+\S{4,}',
  caseSensitive: false,
);

bool _literalLooksSensitive(String value) {
  return _credentialInLiteral.hasMatch(value) ||
      _queryStringPattern.hasMatch(value) ||
      _bearerPattern.hasMatch(value);
}

class _SensitiveExpressionDetector extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (_looksSensitiveName(node.name)) found = true;
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    if (_literalLooksSensitive(node.value)) found = true;
    super.visitSimpleStringLiteral(node);
  }

  @override
  void visitStringInterpolation(StringInterpolation node) {
    for (final element in node.elements) {
      if (element is InterpolationString &&
          _literalLooksSensitive(element.value)) {
        found = true;
      }
    }
    super.visitStringInterpolation(node);
  }
}

bool _argumentsContainSensitive(ArgumentList arguments) {
  final detector = _SensitiveExpressionDetector();
  for (final argument in arguments.arguments) {
    argument.argumentExpression.accept(detector);
    if (detector.found) return true;
  }
  return false;
}

bool _isNamedType(
  FileContext file,
  TypeAnnotation? type,
  String uri,
  Set<String> names,
) {
  if (type is! NamedType) return false;
  final name = type.name.lexeme;
  if (!names.contains(name)) return false;
  final prefix = type.importPrefix?.name.lexeme;
  return file.exposes(uri, prefix, name);
}

bool _isLoggerType(FileContext file, TypeAnnotation? type) =>
    _isNamedType(file, type, 'package:logger/logger.dart', const {'Logger'});

bool _isDartIoStdout(FileContext file, Expression target) {
  if (target is SimpleIdentifier) {
    return target.name == 'stdout' || target.name == 'stderr';
  }
  if (target is PrefixedIdentifier) {
    final prefix = target.prefix.name;
    final name = target.identifier.name;
    return (name == 'stdout' || name == 'stderr') &&
        file.exposes('dart:io', prefix, name);
  }
  return false;
}

bool _isDartDeveloperTarget(FileContext file, Expression target) {
  if (target is SimpleIdentifier) {
    return file.exposes('dart:developer', target.name, 'log');
  }
  return false;
}

bool _isLoggerCreation(FileContext file, InstanceCreationExpression node) {
  return _isLoggerType(file, node.constructorName.type);
}

bool _isLoggerConstructorCall(FileContext file, MethodInvocation node) {
  if (node.methodName.name != 'Logger') return false;
  final target = node.target;
  if (target == null) {
    return file.exposes('package:logger/logger.dart', null, 'Logger');
  }
  if (target is SimpleIdentifier) {
    return file.exposes('package:logger/logger.dart', target.name, 'Logger');
  }
  return false;
}

const Set<String> _loggerInstanceMethods = <String>{
  't',
  'd',
  'i',
  'w',
  'e',
  'f',
  'log',
};

bool _isDirectLogSink(
  FileContext file,
  MethodInvocation node,
  Set<String> loggerVariables,
) {
  final name = node.methodName.name;
  final target = node.target;
  if (target == null) {
    if (name == 'print' ||
        name == 'debugPrint' ||
        name == 'debugPrintThrottled' ||
        name == 'debugPrintSynchronously') {
      return true;
    }
    if (name == 'log' && file.exposes('dart:developer', null, 'log')) {
      return true;
    }
    return false;
  }
  if (_isDartIoStdout(file, target) &&
      const {'write', 'writeln', 'writeCharCode', 'writeAll'}.contains(name)) {
    return true;
  }
  if (_isDartDeveloperTarget(file, target) && name == 'log') return true;
  if (target is InstanceCreationExpression &&
      _isLoggerType(file, target.constructorName.type)) {
    return true;
  }
  if (target is MethodInvocation && _isLoggerConstructorCall(file, target)) {
    return true;
  }
  if (target is SimpleIdentifier &&
      loggerVariables.contains(target.name) &&
      _loggerInstanceMethods.contains(name)) {
    return true;
  }
  return false;
}

class _LogRuleVisitor extends ScopedVisitor {
  _LogRuleVisitor(this.file);

  final FileContext file;
  final List<GovernanceFinding> findings = <GovernanceFinding>[];
  final List<Set<String>> _loggerVarScopes = <Set<String>>[];
  final Set<String> _persistentLoggerVars = <String>{};

  bool get _isUnifiedLoggerImplementation =>
      file.relativePath == 'lib/core/utils/app_logger.dart';

  bool _isLoggerExpression(Expression? expression) {
    if (expression is MethodInvocation) {
      return _isLoggerConstructorCall(file, expression);
    }
    if (expression is InstanceCreationExpression) {
      return _isLoggerType(file, expression.constructorName.type);
    }
    return false;
  }

  Set<String> get _visibleLoggerVars => <String>{
    ..._persistentLoggerVars,
    for (final scope in _loggerVarScopes) ...scope,
  };

  @override
  void visitBlock(Block node) {
    _loggerVarScopes.add(<String>{});
    super.visitBlock(node);
    _loggerVarScopes.removeLast();
  }

  @override
  void visitVariableDeclarationList(VariableDeclarationList node) {
    final explicitLogger = node.type != null
        ? _isNamedType(file, node.type, 'package:logger/logger.dart', const {
            'Logger',
          })
        : false;
    for (final variable in node.variables) {
      if (explicitLogger || _isLoggerExpression(variable.initializer)) {
        if (_loggerVarScopes.isNotEmpty) {
          _loggerVarScopes.last.add(variable.name.lexeme);
        } else {
          _persistentLoggerVars.add(variable.name.lexeme);
        }
      }
      variable.initializer?.accept(this);
    }
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    final explicitLogger = node.fields.type != null
        ? _isNamedType(
            file,
            node.fields.type,
            'package:logger/logger.dart',
            const {'Logger'},
          )
        : false;
    for (final variable in node.fields.variables) {
      if (explicitLogger || _isLoggerExpression(variable.initializer)) {
        _persistentLoggerVars.add(variable.name.lexeme);
      }
    }
    super.visitFieldDeclaration(node);
  }

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) {
    final explicitLogger = node.variables.type != null
        ? _isNamedType(
            file,
            node.variables.type,
            'package:logger/logger.dart',
            const {'Logger'},
          )
        : false;
    for (final variable in node.variables.variables) {
      if (explicitLogger || _isLoggerExpression(variable.initializer)) {
        _persistentLoggerVars.add(variable.name.lexeme);
      }
    }
    super.visitTopLevelVariableDeclaration(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final parent = node.parent;
    if (_isLoggerConstructorCall(file, node)) {
      final isTargetOfOuter =
          parent is MethodInvocation && parent.target == node;
      if (!isTargetOfOuter && !_isUnifiedLoggerImplementation) {
        findings.add(
          makeFinding(
            file: file,
            rule: logBypassRule,
            declaration: declaration,
            node: node,
          ),
        );
      }
    }
    if (_isDirectLogSink(file, node, _visibleLoggerVars)) {
      final sensitive = _argumentsContainSensitive(node.argumentList);
      final rule = sensitive ? logSensitiveRule : logBypassRule;
      findings.add(
        makeFinding(
          file: file,
          rule: rule,
          declaration: declaration,
          node: node,
          offset: node.methodName.offset,
        ),
      );
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    // `Logger().i(...)` is already covered at the invocation; only standalone
    // Logger construction is reported as a bypass.
    final parent = node.parent;
    final isTargetOfInvocation =
        parent is MethodInvocation && parent.target == node;
    if (!isTargetOfInvocation &&
        !_isUnifiedLoggerImplementation &&
        _isLoggerCreation(file, node)) {
      findings.add(
        makeFinding(
          file: file,
          rule: logBypassRule,
          declaration: declaration,
          node: node,
        ),
      );
    }
    super.visitInstanceCreationExpression(node);
  }
}

List<GovernanceFinding> scanLogRules(FileContext file) {
  final visitor = _LogRuleVisitor(file);
  file.unit.accept(visitor);
  return visitor.findings;
}
