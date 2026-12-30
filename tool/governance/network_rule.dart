import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'common.dart';
import 'models.dart';

const String networkDirectRule = 'ui-network-direct';
const String networkReviewRule = 'ui-network-review';

const String _dioUri = 'package:dio/dio.dart';
const String _httpUri = 'package:http/http.dart';
const String _httpIoClientUri = 'package:http/io_client.dart';
const String _dartIoUri = 'dart:io';

enum _NetKind { dio, httpClient, httpRequest, ioHttpClient, ioHttpRequest }

class _KindInfo {
  const _KindInfo(this.kind, {required this.known});

  const _KindInfo.unknown() : kind = null, known = false;

  final _NetKind? kind;

  /// Whether the receiver type was resolved (including explicit non-network
  /// types). Unknown receivers are candidates for manual review.
  final bool known;
}

const _KindInfo _unknownReceiver = _KindInfo.unknown();

const Set<String> _dioClasses = <String>{
  'Dio',
  'DioForNative',
  'DioForBrowser',
  'DioMixin',
};
const Set<String> _httpClientClasses = <String>{'Client', 'BaseClient'};
const Set<String> _httpRequestClasses = <String>{
  'Request',
  'MultipartRequest',
  'StreamedRequest',
  'BaseRequest',
};
const Set<String> _httpTopLevelFunctions = <String>{
  'get',
  'post',
  'put',
  'delete',
  'patch',
  'head',
  'read',
  'readBytes',
};
const Set<String> _dioSendMethods = <String>{
  'get',
  'post',
  'put',
  'delete',
  'patch',
  'head',
  'request',
  'requestStream',
  'download',
  'fetch',
  'getUri',
  'postUri',
  'putUri',
  'deleteUri',
  'patchUri',
  'headUri',
  'requestUri',
  'downloadUri',
};
const Set<String> _httpClientSendMethods = <String>{
  'get',
  'post',
  'put',
  'delete',
  'patch',
  'head',
  'read',
  'readBytes',
  'send',
};
const Set<String> _ioClientSendMethods = <String>{
  'get',
  'getUrl',
  'post',
  'postUrl',
  'put',
  'putUrl',
  'delete',
  'deleteUrl',
  'patch',
  'patchUrl',
  'head',
  'headUrl',
  'open',
  'openUrl',
};
const Set<String> _reviewMethodNames = <String>{
  'get',
  'post',
  'put',
  'delete',
  'patch',
  'head',
  'request',
  'send',
  'requestStream',
  'fetch',
  'download',
  'readBytes',
  'getUrl',
  'postUrl',
  'openUrl',
  'getUri',
  'postUri',
  'putUri',
  'deleteUri',
  'patchUri',
  'headUri',
  'requestUri',
  'downloadUri',
};
const Set<String> _networkNamedArguments = <String>{
  'uri',
  'url',
  'path',
  'options',
  'headers',
  'body',
  'data',
  'request',
  'baseUrl',
  'responseType',
  'followRedirects',
};
const Set<String> _networkArgumentNames = <String>{
  'uri',
  'url',
  'endpoint',
  'request',
  'options',
  'headers',
};
const Set<String> _networkRequestTypes = <String>{
  'Request',
  'RequestOptions',
  'Options',
  'Uri',
};

_NetKind? _canonicalKind(FileContext file, String? prefix, String name) {
  if (_dioClasses.contains(name) && file.exposes(_dioUri, prefix, name)) {
    return _NetKind.dio;
  }
  if (_httpClientClasses.contains(name) &&
      file.exposes(_httpUri, prefix, name)) {
    return _NetKind.httpClient;
  }
  if (_httpRequestClasses.contains(name) &&
      file.exposes(_httpUri, prefix, name)) {
    return _NetKind.httpRequest;
  }
  if (name == 'IOClient' && file.exposes(_httpIoClientUri, prefix, name)) {
    return _NetKind.httpClient;
  }
  if (name == 'HttpClient' && file.exposes(_dartIoUri, prefix, name)) {
    return _NetKind.ioHttpClient;
  }
  if (name == 'HttpClientRequest' && file.exposes(_dartIoUri, prefix, name)) {
    return _NetKind.ioHttpRequest;
  }
  return null;
}

_KindInfo _resolveType(FileContext file, TypeAnnotation? type) {
  if (type is! NamedType) return const _KindInfo(null, known: true);
  final name = type.name.lexeme;
  if (name == 'dynamic' || name == 'Object') return _unknownReceiver;
  final prefix = type.importPrefix?.name.lexeme;
  final kind = _canonicalKind(file, prefix, name);
  if (kind != null) return _KindInfo(kind, known: true);
  return const _KindInfo(null, known: true);
}

_NetKind? _kindFromCreation(FileContext file, InstanceCreationExpression node) {
  final type = node.constructorName.type;
  return _canonicalKind(file, type.importPrefix?.name.lexeme, type.name.lexeme);
}

bool _isHttpPrefix(FileContext file, String prefix, String name) =>
    file.exposes(_httpUri, prefix, name);

_NetKind? _kindFromInvocationConstructor(
  FileContext file,
  MethodInvocation node,
) {
  final name = node.methodName.name;
  final target = node.target;
  if (target == null) {
    return _canonicalKind(file, null, name);
  }
  if (target is SimpleIdentifier) {
    return _canonicalKind(file, target.name, name);
  }
  return null;
}

bool _looksLikeClassName(String name) {
  if (name.isEmpty) return false;
  final first = name[0];
  return first == first.toUpperCase() && first != first.toLowerCase();
}

bool _isImportPrefix(FileContext file, String name) =>
    file.imports.any((item) => item.prefix == name);

class _FieldCollector extends RecursiveAstVisitor<void> {
  _FieldCollector(this.file);

  final FileContext file;
  final Map<String, Map<String, _KindInfo>> typeFields =
      <String, Map<String, _KindInfo>>{};
  final Map<String, Map<String, _KindInfo>> typeMethods =
      <String, Map<String, _KindInfo>>{};
  final Map<String, _KindInfo> topFields = <String, _KindInfo>{};
  final Map<String, _KindInfo> topFunctions = <String, _KindInfo>{};
  final List<String> _types = <String>[];

  String? get _currentType => _types.isEmpty ? null : _types.last;

  _KindInfo _fromDeclaration(TypeAnnotation? type, Expression? initializer) {
    if (type != null) return _resolveType(file, type);
    if (initializer is InstanceCreationExpression) {
      final kind = _kindFromCreation(file, initializer);
      if (kind != null) return _KindInfo(kind, known: true);
      return const _KindInfo(null, known: true);
    }
    if (initializer is MethodInvocation) {
      final kind = _kindFromInvocationConstructor(file, initializer);
      if (kind != null) return _KindInfo(kind, known: true);
      if (initializer.target == null &&
          _looksLikeClassName(initializer.methodName.name)) {
        return const _KindInfo(null, known: true);
      }
    }
    return _unknownReceiver;
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    _types.add(node.namePart.typeName.lexeme);
    super.visitClassDeclaration(node);
    _types.removeLast();
  }

  @override
  void visitMixinDeclaration(MixinDeclaration node) {
    _types.add(node.name.lexeme);
    super.visitMixinDeclaration(node);
    _types.removeLast();
  }

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    _types.add(node.namePart.typeName.lexeme);
    super.visitEnumDeclaration(node);
    _types.removeLast();
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    _types.add(node.name?.lexeme ?? '<unnamed>');
    super.visitExtensionDeclaration(node);
    _types.removeLast();
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    final type = _currentType;
    for (final variable in node.fields.variables) {
      final info = _fromDeclaration(node.fields.type, variable.initializer);
      if (type == null) {
        topFields[variable.name.lexeme] = info;
      } else {
        typeFields.putIfAbsent(
          type,
          () => <String, _KindInfo>{},
        )[variable.name.lexeme] = info;
      }
    }
  }

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) {
    for (final variable in node.variables.variables) {
      topFields[variable.name.lexeme] = _fromDeclaration(
        node.variables.type,
        variable.initializer,
      );
    }
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    topFunctions[node.name.lexeme] = node.returnType != null
        ? _resolveType(file, node.returnType)
        : _unknownReceiver;
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final type = _currentType;
    if (type != null) {
      typeMethods.putIfAbsent(
        type,
        () => <String, _KindInfo>{},
      )[node.name.lexeme] = node.returnType != null
          ? _resolveType(file, node.returnType)
          : _unknownReceiver;
    }
    super.visitMethodDeclaration(node);
  }
}

class _NetworkRuleVisitor extends ScopedVisitor {
  _NetworkRuleVisitor(this.file) {
    final collector = _FieldCollector(file);
    file.unit.accept(collector);
    _typeFields.addAll(collector.typeFields);
    _typeMethods.addAll(collector.typeMethods);
    _topFields.addAll(collector.topFields);
    _topFunctions.addAll(collector.topFunctions);
  }

  final FileContext file;
  final Map<String, Map<String, _KindInfo>> _typeFields =
      <String, Map<String, _KindInfo>>{};
  final Map<String, Map<String, _KindInfo>> _typeMethods =
      <String, Map<String, _KindInfo>>{};
  final Map<String, _KindInfo> _topFields = <String, _KindInfo>{};
  final Map<String, _KindInfo> _topFunctions = <String, _KindInfo>{};
  final List<String> _declaringTypes = <String>[];
  final List<Map<String, _KindInfo>> _locals = <Map<String, _KindInfo>>[];
  final List<GovernanceFinding> findings = <GovernanceFinding>[];

  String? get _currentType =>
      _declaringTypes.isEmpty ? null : _declaringTypes.last;

  _KindInfo? _lookupField(String name) {
    final type = _currentType;
    if (type != null) {
      final field = _typeFields[type]?[name];
      if (field != null) return field;
    }
    return _topFields[name];
  }

  _KindInfo? _lookupFunctionReturn(String name) {
    final type = _currentType;
    if (type != null) {
      final method = _typeMethods[type]?[name];
      if (method != null) return method;
    }
    return _topFunctions[name];
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    _declaringTypes.add(node.namePart.typeName.lexeme);
    super.visitClassDeclaration(node);
    _declaringTypes.removeLast();
  }

  @override
  void visitMixinDeclaration(MixinDeclaration node) {
    _declaringTypes.add(node.name.lexeme);
    super.visitMixinDeclaration(node);
    _declaringTypes.removeLast();
  }

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    _declaringTypes.add(node.namePart.typeName.lexeme);
    super.visitEnumDeclaration(node);
    _declaringTypes.removeLast();
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    _declaringTypes.add(node.name?.lexeme ?? '<unnamed>');
    super.visitExtensionDeclaration(node);
    _declaringTypes.removeLast();
  }

  void _pushLocals(FormalParameterList? parameters) {
    final scope = <String, _KindInfo>{};
    if (parameters != null) {
      for (final parameter in parameters.parameters) {
        final name = parameter.name?.lexeme;
        if (name == null) continue;
        if (parameter.type != null) {
          scope[name] = _resolveType(file, parameter.type);
        } else {
          scope[name] = _lookupField(name) ?? _unknownReceiver;
        }
      }
    }
    _locals.add(scope);
  }

  void _popLocals() => _locals.removeLast();

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    _pushLocals(node.parameters);
    super.visitMethodDeclaration(node);
    _popLocals();
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    _pushLocals(node.functionExpression.parameters);
    super.visitFunctionDeclaration(node);
    _popLocals();
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    _pushLocals(node.parameters);
    super.visitConstructorDeclaration(node);
    _popLocals();
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    _pushLocals(node.parameters);
    super.visitFunctionExpression(node);
    _popLocals();
  }

  @override
  void visitBlock(Block node) {
    _locals.add(<String, _KindInfo>{});
    super.visitBlock(node);
    _locals.removeLast();
  }

  @override
  void visitVariableDeclarationList(VariableDeclarationList node) {
    final explicit = node.type != null ? _resolveType(file, node.type) : null;
    for (final variable in node.variables) {
      final info = explicit ?? _inferExpression(variable.initializer);
      if (_locals.isNotEmpty) {
        _locals.last[variable.name.lexeme] = info;
      }
      // 顶层/类字段类型由 _FieldCollector 按声明类隔离收集，这里只跟踪局部变量。
      variable.initializer?.accept(this);
    }
  }

  _KindInfo _lookup(String name) {
    for (var i = _locals.length - 1; i >= 0; i--) {
      if (_locals[i].containsKey(name)) return _locals[i][name]!;
    }
    return _lookupField(name) ?? _unknownReceiver;
  }

  _KindInfo _inferExpression(Expression? expression) {
    if (expression == null) return _unknownReceiver;
    if (expression is ParenthesizedExpression) {
      return _inferExpression(expression.expression);
    }
    if (expression is PostfixExpression) {
      return _inferExpression(expression.operand);
    }
    if (expression is PrefixExpression) {
      return _inferExpression(expression.operand);
    }
    if (expression is AsExpression) {
      return _resolveType(file, expression.type);
    }
    if (expression is InstanceCreationExpression) {
      final kind = _kindFromCreation(file, expression);
      return kind != null
          ? _KindInfo(kind, known: true)
          : const _KindInfo(null, known: true);
    }
    if (expression is SimpleIdentifier) return _lookup(expression.name);
    if (expression is PrefixedIdentifier) {
      if (expression.prefix.name == 'this') {
        return _lookupField(expression.identifier.name) ?? _unknownReceiver;
      }
      return _unknownReceiver;
    }
    if (expression is PropertyAccess) {
      if (expression.target is ThisExpression) {
        return _lookupField(expression.propertyName.name) ?? _unknownReceiver;
      }
      return _unknownReceiver;
    }
    if (expression is MethodInvocation) {
      final constructorKind = _kindFromInvocationConstructor(file, expression);
      if (constructorKind != null) {
        return _KindInfo(constructorKind, known: true);
      }
      final target = expression.target;
      final name = expression.methodName.name;
      if (target == null) {
        final methodReturn = _lookupFunctionReturn(name);
        if (methodReturn != null) return methodReturn;
        if (_looksLikeClassName(name)) {
          return const _KindInfo(null, known: true);
        }
        return _unknownReceiver;
      }
      if (target is ThisExpression) {
        final methodReturn = _lookupFunctionReturn(name);
        if (methodReturn != null) return methodReturn;
        return _unknownReceiver;
      }
      if (target is SimpleIdentifier &&
          _looksLikeClassName(name) &&
          _isImportPrefix(file, target.name)) {
        return const _KindInfo(null, known: true);
      }
      return _unknownReceiver;
    }
    if (expression is ConditionalExpression) {
      final left = _inferExpression(expression.thenExpression);
      final right = _inferExpression(expression.elseExpression);
      if (left.kind != null && left.kind == right.kind) return left;
      if (left.kind == null &&
          right.kind == null &&
          left.known &&
          right.known) {
        return const _KindInfo(null, known: true);
      }
      return _unknownReceiver;
    }
    if (expression is BinaryExpression && expression.operator.lexeme == '??') {
      final left = _inferExpression(expression.leftOperand);
      final right = _inferExpression(expression.rightOperand);
      if (left.kind != null) return left;
      return right;
    }
    if (expression is IsExpression || expression is BooleanLiteral) {
      return const _KindInfo(null, known: true);
    }
    return _unknownReceiver;
  }

  bool _isHttpTopLevel(MethodInvocation node) {
    final name = node.methodName.name;
    if (!_httpTopLevelFunctions.contains(name)) return false;
    final target = node.target;
    if (target == null) {
      return file.exposes(_httpUri, null, name);
    }
    if (target is SimpleIdentifier && _isHttpPrefix(file, target.name, name)) {
      return true;
    }
    return false;
  }

  bool _matchesSendMethod(_NetKind kind, String name) {
    return switch (kind) {
      _NetKind.dio => _dioSendMethods.contains(name),
      _NetKind.httpClient => _httpClientSendMethods.contains(name),
      _NetKind.httpRequest => name == 'send',
      _NetKind.ioHttpClient => _ioClientSendMethods.contains(name),
      _NetKind.ioHttpRequest => name == 'close',
    };
  }

  bool _argumentLooksLikeRequest(Expression expression) {
    if (isStringLiteralExpression(expression)) {
      final text = literalText(expression);
      return text.contains('/') ||
          text.contains('?') ||
          text.contains('://') ||
          text.startsWith('http');
    }
    if (expression is SimpleIdentifier) {
      final normalized = expression.name.toLowerCase();
      return _networkArgumentNames.contains(normalized) ||
          normalized.endsWith('url') ||
          normalized.endsWith('uri');
    }
    if (expression is MethodInvocation) {
      final target = expression.target;
      return target is SimpleIdentifier &&
          target.name == 'Uri' &&
          const {
            'parse',
            'https',
            'http',
            'tryParse',
          }.contains(expression.methodName.name);
    }
    if (expression is InstanceCreationExpression) {
      final type = expression.constructorName.type;
      if (type.name.lexeme == 'Uri') return true;
      if (_networkRequestTypes.contains(type.name.lexeme)) {
        return true;
      }
    }
    if (expression is PropertyAccess) {
      final normalized = expression.propertyName.name.toLowerCase();
      return _networkArgumentNames.contains(normalized) ||
          normalized.endsWith('url') ||
          normalized.endsWith('uri');
    }
    if (expression is ParenthesizedExpression) {
      return _argumentLooksLikeRequest(expression.expression);
    }
    return false;
  }

  bool _looksLikeNetworkCall(MethodInvocation node) {
    for (final argument in node.argumentList.arguments) {
      if (argument is NamedArgument) {
        final label = argument.name.lexeme;
        if (_networkNamedArguments.contains(label) ||
            label.toLowerCase().endsWith('url')) {
          return true;
        }
        if (_argumentLooksLikeRequest(argument.argumentExpression)) return true;
      } else if (_argumentLooksLikeRequest(argument.argumentExpression)) {
        return true;
      }
    }
    return false;
  }

  void _addFinding(String rule, MethodInvocation node) {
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

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final name = node.methodName.name;
    if (_isHttpTopLevel(node)) {
      _addFinding(networkDirectRule, node);
      super.visitMethodInvocation(node);
      return;
    }
    final target = node.target;
    if (target != null) {
      final info = _inferExpression(target);
      final kind = info.kind;
      if (kind != null && _matchesSendMethod(kind, name)) {
        _addFinding(networkDirectRule, node);
      } else if (kind == null &&
          !info.known &&
          _reviewMethodNames.contains(name) &&
          _looksLikeNetworkCall(node)) {
        _addFinding(networkReviewRule, node);
      }
    }
    super.visitMethodInvocation(node);
  }
}

List<GovernanceFinding> scanUiNetworkRules(FileContext file) {
  if (!file.relativePath.startsWith('lib/ui/')) return const [];
  final visitor = _NetworkRuleVisitor(file);
  file.unit.accept(visitor);
  return visitor.findings;
}
