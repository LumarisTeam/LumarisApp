import 'package:dio/dio.dart';

import '../services/network_exception.dart';

/// 统一日志脱敏。
///
/// 原则：
/// - 保留操作名、错误类型和状态码等可安全展示的诊断信息；
/// - 默认不输出凭据、请求头、请求体、响应详情和带查询参数的 URL；
/// - 对未知对象只保留类型名，不调用其 `toString()`；
/// - 对无法可靠识别的自由文本，保守替换已知敏感模式，其余仍需人工评审。
class LogRedactor {
  LogRedactor._();

  static const String masked = '[REDACTED]';

  static const Set<String> _sensitiveKeyWords = <String>{
    'authorization',
    'cookie',
    'token',
    'password',
    'passwd',
    'pwd',
    'secret',
    'apikey',
    'credential',
    'sessionid',
    'session',
    'studentid',
    'studentnumber',
    '学号',
    '密码',
    '凭据',
    '令牌',
  };

  /// 这些字段通常承载请求/响应详情，默认整体隐藏。
  static const Set<String> _detailKeyWords = <String>{
    'header',
    'headers',
    'body',
    'data',
    'request',
    'response',
    'requestoptions',
    'query',
    'queryparameters',
    'cookies',
  };

  static final RegExp _schemeUrlPattern = RegExp(
    r'''\b([a-z][a-z0-9+.\-]*://)([^\s/"'<>@]+@)?([^\s"'<>?#]+)(\?[^\s"'<>)]*)?(#[^\s"'<>)]*)?''',
    caseSensitive: false,
  );

  static final RegExp _relativeQueryPattern = RegExp(
    r'''(^|[\s"'(=,])(/[^\s"'<>?#]*)\?[^\s"'<>)]*''',
  );

  static final RegExp _quotedPairPattern = RegExp(
    r'''(["'])([^"'\r\n]{1,80})\1(\s*:\s*)("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\[REDACTED\]|[^,}\]]+)''',
  );

  static final RegExp _pairPattern = RegExp(
    r'''([A-Za-z_][A-Za-z0-9_\-]*|[\u4e00-\u9fff]{2,8})(\s*[:=：]\s*)("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\[REDACTED\]|[^\s,;}\]\\]+)''',
  );

  static final RegExp _cookieHeaderPattern = RegExp(
    r'''\b(cookie|set-cookie)\s*[:=]\s*[^\r\n]+''',
    caseSensitive: false,
  );

  static final RegExp _authHeaderPattern = RegExp(
    r'''\b(authorization|proxy-authorization)\s*[:=]\s*(?:(bearer|basic|token|digest)\s+)?[^\s,;'"}\]]+''',
    caseSensitive: false,
  );

  static final RegExp _standaloneAuthScheme = RegExp(
    r'''\b(bearer|basic|token|digest)\s+[A-Za-z0-9._~+/=\-]{4,}''',
    caseSensitive: false,
  );

  static final RegExp _sectionHeaderPattern = RegExp(
    r'^(\s*)(headers|request headers|response headers|body|request body|response body|data)\s*:\s*(.*)$',
    caseSensitive: false,
  );

  /// 判断字段名是否属于需要整体隐藏的凭据或请求详情。
  static bool isRedactedKey(Object? key) {
    if (key is! String) return false;
    final normalized = key.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9\u4e00-\u9fff]'),
      '',
    );
    if (normalized.isEmpty) return false;
    for (final word in _sensitiveKeyWords) {
      if (normalized.contains(word)) return true;
    }
    return _detailKeyWords.contains(normalized);
  }

  /// 判断文本字段名是否属于凭据类字段（不含请求详情通用字段）。
  static bool isSensitiveKey(Object? key) {
    if (key is! String) return false;
    final normalized = key.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9\u4e00-\u9fff]'),
      '',
    );
    if (normalized.isEmpty) return false;
    for (final word in _sensitiveKeyWords) {
      if (normalized.contains(word)) return true;
    }
    return false;
  }

  /// 对自由文本进行脱敏。
  static String redactText(String input) {
    if (input.isEmpty) return input;
    // 先整体隐藏跨行括号块，再处理 headers/body/data 段落，避免 body: { 被
    // 提前改写成 [REDACTED] 后破坏括号匹配、让后续多行内容暴露。
    var text = _redactBracketBlocks(input);
    text = _redactRequestSections(text);
    text = text.replaceAllMapped(_schemeUrlPattern, (match) {
      final scheme = match.group(1)!;
      final userInfo = match.group(2);
      final hostAndPath = match.group(3)!;
      final query = match.group(4);
      final fragment = match.group(5);
      if (userInfo == null && query == null && fragment == null) {
        return match.group(0)!;
      }
      final buffer = StringBuffer(scheme);
      if (userInfo != null) buffer.write('$masked@');
      buffer.write(hostAndPath);
      if (query != null) buffer.write('?$masked');
      if (fragment != null) buffer.write('#$masked');
      return buffer.toString();
    });
    text = text.replaceAllMapped(
      _relativeQueryPattern,
      (match) => '${match.group(1)}${match.group(2)}?$masked',
    );
    text = text.replaceAllMapped(_cookieHeaderPattern, (match) {
      return '${match.group(1)}: $masked';
    });
    text = text.replaceAllMapped(_authHeaderPattern, (match) {
      // 已经是脱敏占位符时不要再补一次右括号。
      if (match.group(0)!.contains('[REDACTED')) return match.group(0)!;
      final scheme = match.group(2);
      return '${match.group(1)}: ${scheme == null ? '' : '$scheme '}$masked';
    });
    text = text.replaceAllMapped(_quotedPairPattern, (match) {
      final key = match.group(2)!;
      final value = match.group(4)!;
      if (!isRedactedKey(key) || value == masked || value.startsWith(masked)) {
        return match.group(0)!;
      }
      return '${match.group(1)}$key${match.group(1)}${match.group(3)}$masked';
    });
    text = text.replaceAllMapped(_pairPattern, (match) {
      final key = match.group(1)!;
      final value = match.group(3)!;
      if (!isRedactedKey(key) ||
          value == masked ||
          value.startsWith(masked) ||
          const {'Bearer', 'Basic', 'Token', 'Digest'}.contains(value)) {
        return match.group(0)!;
      }
      return '$key${match.group(2)}$masked';
    });
    text = text.replaceAllMapped(
      _standaloneAuthScheme,
      (match) => '${match.group(1)} $masked',
    );
    return text;
  }

  /// 将任意日志消息转换为可安全输出的字符串。
  static String redactMessage(Object? message) {
    if (message == null) return 'null';
    if (message is String) return redactText(message);
    if (message is num || message is bool) return message.toString();
    if (message is Map || message is Iterable) {
      return _formatStructured(message);
    }
    if (message is DioException || message is NetworkException) {
      return _summarizeError(message);
    }
    if (message is Error || message is Exception) {
      return _summarizeError(message);
    }
    // 不对未知对象调用 toString()，避免自定义 toString 泄露内容或产生副作用。
    return '<${message.runtimeType}>';
  }

  /// 将异常对象转换为只保留类型与安全状态码的字符串。
  static String? redactError(Object? error) {
    if (error == null) return null;
    if (error is String) return redactText(error);
    if (error is Map || error is Iterable) return _formatStructured(error);
    return _summarizeError(error);
  }

  /// 清理堆栈中的文本模式，同时保留调用帧结构。
  static StackTrace? redactStackTrace(StackTrace? stackTrace) {
    if (stackTrace == null) return null;
    return StackTrace.fromString(redactText(stackTrace.toString()));
  }

  /// 获取仅含类型和状态码的错误摘要，供日志与错误日志文件复用。
  static String summarizeError(Object error) => _summarizeError(error);

  static String _summarizeError(Object error) {
    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      final type = error.type.name;
      return statusCode == null
          ? 'DioException($type)'
          : 'DioException($type, statusCode: $statusCode)';
    }
    if (error is NetworkException) {
      final details = <String>[];
      if (error.statusCode != null) {
        details.add('statusCode: ${error.statusCode}');
      }
      if (error.apiCode != null) details.add('apiCode: ${error.apiCode}');
      final suffix = details.isEmpty ? '' : '(${details.join(', ')})';
      return '${error.runtimeType}$suffix';
    }
    return '${error.runtimeType}';
  }

  static String _formatStructured(Object? value, {int depth = 0}) {
    if (depth > 8) return '…';
    if (value == null) return 'null';
    if (value is String) return '"${redactText(value)}"';
    if (value is num || value is bool) return value.toString();
    if (value is Map) {
      final parts = <String>[];
      for (final entry in value.entries) {
        final rawKey = entry.key;
        final keyText = rawKey is String ? rawKey : '<${rawKey.runtimeType}>';
        if (isRedactedKey(rawKey)) {
          parts.add('${redactText(keyText)}: $masked');
        } else {
          parts.add(
            '${redactText(keyText)}: ${_formatStructured(entry.value, depth: depth + 1)}',
          );
        }
      }
      return '{${parts.join(', ')}}';
    }
    if (value is Iterable) {
      return '[${value.map((item) => _formatStructured(item, depth: depth + 1)).join(', ')}]';
    }
    if (value is DioException || value is NetworkException) {
      return _summarizeError(value);
    }
    if (value is Error || value is Exception) {
      return _summarizeError(value);
    }
    return '<${value.runtimeType}>';
  }

  /// 将多行文本中的 headers/body/data 段落整体替换，避免原始请求详情漏出。
  static String _redactRequestSections(String input) {
    if (!input.contains('\n')) {
      final line = _redactSectionLine(input);
      return line ?? input;
    }
    final lines = input.split('\n');
    final output = <String>[];
    int? sectionIndent;
    for (final rawLine in lines) {
      final line = rawLine.endsWith('\r')
          ? rawLine.substring(0, rawLine.length - 1)
          : rawLine;
      final indent = line.length - line.trimLeft().length;
      if (sectionIndent != null) {
        if (line.trim().isEmpty) {
          output.add(rawLine);
          continue;
        }
        if (indent > sectionIndent) {
          output.add('${line.substring(0, indent)}$masked');
          continue;
        }
        sectionIndent = null;
      }
      final replaced = _redactSectionLine(line);
      if (replaced != null) {
        output.add('$replaced${rawLine.endsWith('\r') ? '\r' : ''}');
        final match = _sectionHeaderPattern.firstMatch(line);
        if (match != null) {
          final rawValue = match.group(3)!.trim();
          if (rawValue.isEmpty ||
              (rawValue.startsWith('{') && rawValue != masked) ||
              (rawValue.startsWith('[') && rawValue != masked)) {
            sectionIndent = indent;
          }
        }
        continue;
      }
      output.add(rawLine);
    }
    return output.join('\n');
  }

  static String? _redactSectionLine(String line) {
    final match = _sectionHeaderPattern.firstMatch(line);
    if (match == null) return null;
    return '${match.group(1)}${match.group(2)}: $masked';
  }

  /// 处理 `headers: { ... }` / `body: [...]` 这类带嵌套括号的值。
  static String _redactBracketBlocks(String input) {
    final keyPattern = RegExp(
      r'''(?:"([^"\r\n]{1,80})"|'([^'\r\n]{1,80})'|([A-Za-z_][A-Za-z0-9_\-]*|[\u4e00-\u9fff]{2,8}))(\s*[:=：]\s*)([{[])''',
    );
    var result = input;
    var searchFrom = 0;
    while (true) {
      final match = keyPattern.firstMatch(result.substring(searchFrom));
      if (match == null) break;
      final start = searchFrom + match.start;
      final open = searchFrom + match.start + match.group(0)!.length - 1;
      final key = match.group(1) ?? match.group(2) ?? match.group(3)!;
      final close = _findClosingBracket(result, open);
      if (close != null && result.substring(open, close + 1) == masked) {
        searchFrom = close + 1;
        continue;
      }
      if (!isRedactedKey(key) || close == null) {
        searchFrom = open + 1;
        continue;
      }
      result = result.replaceRange(
        start,
        close + 1,
        '$key${match.group(4)}$masked',
      );
      searchFrom = start + key.length + match.group(4)!.length + masked.length;
    }
    return result;
  }

  static int? _findClosingBracket(String text, int openIndex) {
    final opening = text[openIndex];
    final closing = opening == '{' ? '}' : ']';
    var depth = 0;
    var quote = '';
    var escaped = false;
    for (var i = openIndex; i < text.length; i++) {
      final char = text[i];
      if (quote.isNotEmpty) {
        if (escaped) {
          escaped = false;
        } else if (char == r'\') {
          escaped = true;
        } else if (char == quote) {
          quote = '';
        }
        continue;
      }
      if (char == '"' || char == "'") {
        quote = char;
      } else if (char == opening) {
        depth++;
      } else if (char == closing) {
        depth--;
        if (depth == 0) return i;
      }
    }
    return null;
  }
}
