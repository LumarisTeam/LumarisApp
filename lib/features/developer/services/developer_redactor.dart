import 'dart:convert';

import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_serializer.dart';

/// 统一脱敏结果。
class DeveloperRedactionResult {
  const DeveloperRedactionResult({
    required this.value,
    this.truncated = false,
    this.originalSize,
    this.originalCount,
    this.revealablePaths = const <String>[],
    this.revealValues = const <String, Object?>{},
  });

  final Object? value;
  final bool truncated;
  final int? originalSize;
  final int? originalCount;

  /// 可临时查看的脱敏字段路径（JSON Pointer）。
  final List<String> revealablePaths;

  /// 路径 -> 原始个人字段值；仅保存在内存 vault，不进入快照/搜索/导出。
  final Map<String, Object?> revealValues;
}

/// 统一脱敏服务：所有来源条目在发布前都必须经过此服务。
///
/// 规则：
/// - 凭据字段（密码、Cookie、Token 等）永久替换为占位符，不提供快照内查看；
/// - 个人字段（学号、姓名、邮箱、教师等）默认脱敏并登记临时查看路径；
/// - 未知字段默认隐藏值（保守回退），除非来源声明为受信任的已知设置结构；
/// - 字符串内的可解析 JSON 递归脱敏；URL 隐藏用户信息、查询值与片段；
/// - 文本/日志隐藏 Authorization/Bearer/Cookie、敏感键值、邮箱、token 串和用户目录名；
/// - 超长字符串在脱敏后截断，并记录原长度。
class DeveloperRedactor {
  DeveloperRedactor({DeveloperSerializer? serializer})
    : _serializer = serializer ?? DeveloperSerializer();

  final DeveloperSerializer _serializer;

  static const String personalMask = '••••••';
  static const String credentialMask = '[credential]';
  static const String hiddenMask = '[hidden]';
  static const String queryValueMask = '••••';
  static const int maxErrorLength = 500;

  static const Set<String> _credentialFields = <String>{
    'password',
    'passwd',
    'pwd',
    'paymentpassword',
    'paymentnum',
    'cookie',
    'setcookie',
    'token',
    'accesstoken',
    'refreshtoken',
    'idtoken',
    'mcptoken',
    'luminousmcptoken',
    'authorization',
    'proxyauthorization',
    'xauthtoken',
    'auth',
    'secret',
    'clientsecret',
    'apikey',
    'session',
    'sessionid',
    'sessiontoken',
    'credentials',
    'credential',
    'username',
  };

  static const Set<String> _personalFields = <String>{
    'studentid',
    'studentname',
    'studentcode',
    'realname',
    'fullname',
    'teachers',
    'teacher',
    'phone',
    'mobile',
    'telephone',
    'tel',
    'phonenumber',
    'idcard',
    'idnumber',
  };

  /// 已登记模型与接口响应字段（标准化后不含下划线）。
  static const Set<String> _knownFields = <String>{
    'type',
    'bytelength',
    'keytype',
    'key',
    'value',
    'length',
    'name',
    'id',
    'description',
    'icon',
    'url',
    'links',
    'index',
    'status',
    'message',
    'error',
    'errorcode',
    'errors',
    'success',
    'data',
    'total',
    'mode',
    'version',
    'title',
    'body',
    'channelid',
    'payload',
    'directory',
    'filecount',
    'timerange',
    'arrivaltime',
    'isactive',
    'sortorder',
    'selecteddate',
    'selectedcampus',
    'campusoptions',
    'hash',
    'weekstartday',
    'semesterlabel',
    'snapshotversion',
    'studentid',
    'cookie',
    'weekindexes',
    'weeks',
    'teachers',
    'room',
    'coursename',
    'coursecode',
    'weekday',
    'startunit',
    'endunit',
    'credits',
    'lessonid',
    'campus',
    'iscustom',
    'iscustomtime',
    'customstarttime',
    'customendtime',
    'list',
    'semester',
    'lessoncode',
    'lessonname',
    'grade',
    'gpa',
    'gradedetail',
    'isminor',
    'text',
    'maxweek',
    'week',
    'exams',
    'canclick',
    'time',
    'location',
    'seat',
    'actual',
    'full',
    'other',
    'starttime',
    'endtime',
    'imported',
    'extra',
    'campusname',
    'start',
    'end',
    'schoolid',
    'schoolname',
    'adapterid',
    'adaptername',
    'importedat',
    'timeslots',
    'config',
    'comboschedule',
    'combos',
    'number',
    'alias',
    'semesterstartdate',
    'semestertotalweeks',
    'defaultclassduration',
    'defaultbreakduration',
    'firstdayofweek',
    'publicschedules',
    'startdate',
    'enddate',
    'code',
    'website',
    'edusystemurl',
    'features',
    'enabled',
    'createdat',
    'updatedat',
    'configurations',
    'lastmodified',
    'order',
    'isvisible',
    'themeid',
    'colors',
    'color',
    'fontscale',
    'darkmode',
    'expirytime',
    'requesturl',
    'cachedkey',
    'cachekey',
    'expired',
    'expiresat',
    'records',
    'linename',
    'runtime',
    'departurestation',
    'arrivalstation',
    'departurestationtime',
    'arrivalstationtime',
    'balance',
    'resume',
    'tranamt',
    'turnovertype',
    'datetimestr',
    'electricity',
    'weeklydata',
    'hassubscription',
    'threshold',
    'nextcheckat',
    'lastcheckedat',
    'lastalertedat',
    'lastalertedbalance',
    'lastknownbalance',
    'lasterrormessage',
    'subscriptionid',
    'timestamp',
    'address',
    'category',
    'latitude',
    'longitude',
    'coursetypename',
    'exammode',
    'lessontype',
    'termstr',
    'semesterstart',
    'semesterend',
    'defaultcampus',
    'tables',
    'courses',
    'range',
    'storeid',
    'observed',
    'summary',
    'count',
    'sources',
    'configured',
    'store',
    'entries',
    'section',
    'severity',
    'limit',
    'readbytes',
    'sizebytes',
    'truncated',
    'originalcount',
    'originalsize',
    'path',
    'exists',
    'modifiedat',
    'tablecount',
    'tablesummary',
    'defaultcampussource',
    'usingremotetables',
    'usingimportedtable',
    'epoch',
    'dataversion',
    'loginmode',
    'schoolkey',
    'widgetinitialized',
    'requestcacheinitialized',
    'loaded',
    'adaptercount',
    'schoolcount',
    'repodirectorypresent',
    'indexfilepresent',
    'currentweek',
    'currentpage',
    'height',
    'isyanta',
    'showtomorrow',
    'weeknow',
    'allcoursescount',
    'coursebuckets',
    'ignoredcourses',
    'iscustomcourse',
    'islogin',
    'isloading',
    'hasdata',
    'hasconfiguredsource',
    'sourceerror',
    'tiles',
    'totalrecharge',
    'isshowtile',
    'openqrcodefromtile',
    'buscnt',
    'buscount',
    'iseditmode',
    'authstate',
    'relogmessage',
    'isremind',
    'remindtime',
    'isshowtomorrow',
    'pageindex',
    'enablehapticfeedback',
    'updateignored',
    'fontfamily',
    'showcoursegrid',
    'thememode',
    'themecolor',
    'localecode',
    'schedulebackground',
    'backgroundimage',
    'backgroundisdark',
    'hasacceptedagreement',
    'private',
    'reminderplan',
    'reminderplanids',
    'schemaversion',
    'pendingcount',
    'channels',
    'lastreminddate',
    'notificationtime',
    'schoolconfig',
    'activeclientschool',
    'configuredkey',
    'keychainreadfailed',
    'fallbackreadfailed',
    'available',
    'reason',
    'platform',
    'platformversion',
    'versioncode',
    'buildnumber',
    'appname',
    'loginstate',
    'locale',
    'theme',
    'collectedat',
    'truncationnote',
    'entrycount',
    'sourcecount',
    'failedcount',
    'sections',
    'keys',
    'boxname',
    'open',
    'keycount',
    'boxpath',
    'storage',
    'detail',
    'supported',
    'unavailablereason',
    'credentialid',
    'readfailed',
    'contentstatus',
    'keychainexists',
    'fallbackexists',
    'hasstudentid',
    'sessionepoch',
    'directfilecount',
    'totalbytes',
    'listedfilelimit',
    'countedbyteslimit',
    'errortype',
    'valuehidden',
    'unknownkey',
    'hasuserdata',
    'hassavedschool',
    'hassavedtimetable',
    'withempty',
    'hascourses',
    'hasempty',
    'authsessionepoch',
    'educationdataversion',
    'loginmodeheader',
    'schoolcode',
    'widgetserviceinitialized',
    'observedat',
    'observedstores',
    'visibleschoolcount',
    'currentlocation',
    'currentcourses',
    'failed',
    'files',
    'documents',
    'ids',
    'errormessage',
    'exportedat',
    'note',
  };

  static Set<String> get knownFields => _knownFields;

  static String normalizeKey(String key) =>
      key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static bool isCredentialField(String normalized) {
    return _credentialFields.contains(normalized) ||
        normalized.endsWith('password') ||
        normalized.endsWith('passwd') ||
        normalized.endsWith('token') ||
        normalized.endsWith('secret') ||
        normalized.endsWith('cookie') ||
        normalized.endsWith('credential') ||
        normalized.endsWith('credentials') ||
        normalized.endsWith('apikey');
  }

  static bool isPersonalField(String normalized) {
    return _personalFields.contains(normalized) ||
        normalized.contains('studentid') ||
        normalized.contains('studentname') ||
        normalized.contains('teacher') ||
        normalized.endsWith('email') ||
        normalized.endsWith('mail') ||
        normalized.contains('phone') ||
        normalized.contains('mobile');
  }

  static bool isKnownField(String normalized) {
    return _knownFields.contains(normalized);
  }

  static bool isUrlKey(String normalized) => normalized.endsWith('url');

  /// 脱敏一个条目值（内部先做显式类型序列化）。
  DeveloperRedactionResult redactEntry({
    required Object? rawValue,
    DeveloperSensitivity sensitivity = DeveloperSensitivity.public,
    String? rootKey,
    bool allowUnknownFields = false,
    String? credentialKey,
  }) {
    final serialized = _serializer.serialize(rawValue);
    final state = _RedactState(
      allowUnknownFields: allowUnknownFields,
      truncated: serialized.truncated,
      originalCount: serialized.originalCount,
    );

    if (sensitivity == DeveloperSensitivity.credential &&
        credentialKey == null) {
      return const DeveloperRedactionResult(value: credentialMask);
    }

    final normalizedRootKey = rootKey == null ? null : normalizeKey(rootKey);
    if (normalizedRootKey != null && isCredentialField(normalizedRootKey)) {
      return DeveloperRedactionResult(
        value: serialized.value == null ? null : credentialMask,
        truncated: serialized.truncated,
        originalCount: serialized.originalCount,
      );
    }

    Object? redacted;
    if (sensitivity == DeveloperSensitivity.personal &&
        _isScalar(serialized.value) &&
        !(serialized.value is String &&
            _looksLikeJsonContainer(serialized.value as String))) {
      if (serialized.value == null) {
        redacted = null;
      } else {
        redacted = personalMask;
        state.addReveal('', rawValue);
      }
    } else {
      redacted = _redactValue(
        serialized.value,
        pointer: '',
        fieldKey: rootKey,
        state: state,
        depth: 0,
      );
      if (rootKey != null &&
          isPersonalField(normalizeKey(rootKey)) &&
          _isScalar(serialized.value) &&
          serialized.value != null) {
        state.addReveal('', rawValue);
      }
    }

    return DeveloperRedactionResult(
      value: redacted,
      truncated: state.truncated,
      originalSize: state.originalSize,
      originalCount: state.originalCount,
      revealablePaths: state.reveals.keys.toList(growable: false),
      revealValues: Map<String, Object?>.unmodifiable(state.reveals),
    );
  }

  bool _isScalar(Object? value) =>
      value == null || value is String || value is num || value is bool;

  bool _looksLikeJsonContainer(String value) {
    final trimmed = value.trim();
    return (trimmed.startsWith('{') && trimmed.endsWith('}')) ||
        (trimmed.startsWith('[') && trimmed.endsWith(']'));
  }

  Object? _redactValue(
    Object? value, {
    required String pointer,
    required String? fieldKey,
    required _RedactState state,
    required int depth,
  }) {
    if (value == null) return null;
    final normalized = fieldKey == null ? null : normalizeKey(fieldKey);

    if (normalized != null) {
      if (isCredentialField(normalized)) {
        return credentialMask;
      }
      if (isPersonalField(normalized)) {
        state.addReveal(pointer, value);
        return personalMask;
      }
    }

    if (depth > DeveloperCollectionLimits.maxDepth) {
      state.truncated = true;
      return DeveloperSerializer.maxDepthMarker;
    }

    if (value is String) {
      return _redactString(
        value,
        pointer: pointer,
        fieldKey: normalized,
        state: state,
        depth: depth,
      );
    }
    if (value is Map) {
      final result = <String, Object?>{};
      for (final entry in value.entries) {
        final key = entry.key.toString();
        final childPointer = _childPointer(pointer, key);
        final childNormalized = normalizeKey(key);
        if (isCredentialField(childNormalized)) {
          result[key] = entry.value == null ? null : credentialMask;
          continue;
        }
        if (isPersonalField(childNormalized)) {
          if (entry.value != null) {
            state.addReveal(childPointer, entry.value);
            result[key] = personalMask;
          } else {
            result[key] = null;
          }
          continue;
        }
        if (!state.allowUnknownFields && !isKnownField(childNormalized)) {
          result[key] = entry.value == null ? null : hiddenMask;
          continue;
        }
        result[key] = _redactValue(
          entry.value,
          pointer: childPointer,
          fieldKey: key,
          state: state,
          depth: depth + 1,
        );
      }
      return result;
    }
    if (value is List) {
      final result = <Object?>[];
      for (var i = 0; i < value.length; i++) {
        result.add(
          _redactValue(
            value[i],
            pointer: _childPointer(pointer, '$i'),
            fieldKey: null,
            state: state,
            depth: depth + 1,
          ),
        );
      }
      return result;
    }
    return value;
  }

  Object? _redactString(
    String value, {
    required String pointer,
    required String? fieldKey,
    required _RedactState state,
    required int depth,
  }) {
    if (fieldKey != null && isUrlKey(fieldKey)) {
      final urlRedacted = redactUrlString(value);
      return _truncateText(urlRedacted, state);
    }

    if (_looksLikeJsonContainer(value)) {
      if (value.length > DeveloperCollectionLimits.maxJsonParseLength) {
        state.truncated = true;
        final previous = state.originalSize;
        if (previous == null || value.length > previous) {
          state.originalSize = value.length;
        }
        return hiddenMask;
      }
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map || decoded is List) {
          final sanitized = _redactValue(
            decoded,
            pointer: pointer,
            fieldKey: fieldKey,
            state: state,
            depth: depth + 1,
          );
          final encoded = jsonEncode(sanitized);
          return _truncateText(encoded, state);
        }
      } catch (_) {
        // 不可解析时按普通文本脱敏。
      }
    }

    final redacted = redactText(value);
    return _truncateText(redacted, state);
  }

  String _truncateText(String value, _RedactState state) {
    const maxLength = DeveloperCollectionLimits.maxStringLength;
    if (value.length <= maxLength) return value;
    state.truncated = true;
    final previous = state.originalSize;
    final original = value.length;
    if (previous == null || original > previous) {
      state.originalSize = original;
    }
    return '${value.substring(0, maxLength)}\n… [truncated: $maxLength of $original chars]';
  }

  /// 脱敏任意文本（日志、错误消息、URL 内嵌文本）。
  String redactText(String input) {
    final withUrls = input.replaceAllMapped(_urlPattern, (match) {
      return redactUrlString(match.group(0)!);
    });
    return _redactNonUrlText(withUrls);
  }

  String _redactNonUrlText(String input) {
    var output = input;
    output = output.replaceAllMapped(
      _headerPattern,
      (match) => '${match.group(1)}${match.group(2)}$credentialMask',
    );
    output = output.replaceAllMapped(
      _bearerPattern,
      (match) => '${match.group(1)} $credentialMask',
    );
    output = output.replaceAllMapped(
      _keyValuePattern,
      (match) => '${match.group(1)}$credentialMask',
    );
    output = output.replaceAllMapped(_emailPattern, (match) => personalMask);
    output = output.replaceAll(RegExp(r'/Users/[^/\s]+/'), '/Users/<user>/');
    output = output.replaceAllMapped(
      _windowsUserPattern,
      (match) => '${match.group(1)}\\Users\\<user>\\',
    );
    output = output.replaceAllMapped(_longTokenPattern, (match) {
      final token = match.group(0)!;
      final hasLetter = RegExp(r'[A-Za-z]').hasMatch(token);
      final hasDigit = RegExp(r'[0-9]').hasMatch(token);
      if (hasLetter && hasDigit) return credentialMask;
      return token;
    });
    return output;
  }

  String _sanitizeQueryString(String query) {
    if (query.isEmpty) return query;
    return query
        .split('&')
        .map((part) {
          if (part.isEmpty) return part;
          final equals = part.indexOf('=');
          if (equals < 0) return credentialMask;
          final rawKey = part.substring(0, equals);
          String key;
          try {
            key = Uri.decodeQueryComponent(rawKey);
          } catch (_) {
            key = rawKey;
          }
          final mask = isCredentialField(normalizeKey(key))
              ? credentialMask
              : queryValueMask;
          return '$rawKey=$mask';
        })
        .join('&');
  }

  /// 脱敏 URL：保留 scheme/host/path 与参数名，隐藏 userinfo、查询值和片段。
  String redactUrlString(String input) {
    final trimmed = input.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      final queryIndex = trimmed.indexOf('?');
      if (queryIndex >= 0) {
        final fragmentIndex = trimmed.indexOf('#', queryIndex);
        final beforeFragment = fragmentIndex >= 0
            ? trimmed.substring(0, fragmentIndex)
            : trimmed;
        final fragment = fragmentIndex >= 0
            ? trimmed.substring(fragmentIndex + 1)
            : null;
        final prefix = _redactNonUrlText(
          beforeFragment.substring(0, queryIndex),
        );
        final query = _sanitizeQueryString(
          beforeFragment.substring(queryIndex + 1),
        );
        final suffix = fragment == null || fragment.isEmpty
            ? ''
            : '#$credentialMask';
        return '$prefix?$query$suffix';
      }
      final fragmentIndex = trimmed.indexOf('#');
      if (fragmentIndex >= 0) {
        final prefix = _redactNonUrlText(trimmed.substring(0, fragmentIndex));
        final fragment = trimmed.substring(fragmentIndex + 1);
        return fragment.isEmpty ? prefix : '$prefix#$credentialMask';
      }
      return _redactNonUrlText(trimmed);
    }

    final sanitizedQuery = uri.hasQuery ? _sanitizeQueryString(uri.query) : '';
    final sanitizedPath = _redactNonUrlText(uri.path);

    final buffer = StringBuffer('${uri.scheme}://');
    if (uri.userInfo.isNotEmpty) {
      buffer.write('$credentialMask@');
    }
    buffer.write(uri.host);
    if (uri.hasPort) {
      buffer.write(':${uri.port}');
    }
    buffer.write(sanitizedPath);
    if (uri.hasQuery) {
      buffer.write('?$sanitizedQuery');
    }
    if (uri.hasFragment) {
      buffer.write('#$credentialMask');
    }
    return buffer.toString();
  }

  /// 脱敏异常消息，不输出未审查的原始异常内容。
  String redactError(Object error, {StackTrace? stackTrace}) {
    final raw = '${error.runtimeType}: $error';
    final redacted = redactText(raw);
    if (redacted.length <= maxErrorLength) return redacted;
    return '${redacted.substring(0, maxErrorLength)}…';
  }

  static String _childPointer(String parent, String key) {
    final escaped = key.replaceAll('~', '~0').replaceAll('/', '~1');
    return '$parent/$escaped';
  }

  static final RegExp _urlPattern = RegExp(r'''https?://[^\s"'<>）)\]]+''');
  static final RegExp _headerPattern = RegExp(
    r'\b(authorization|proxy-authorization|cookie|set-cookie|x-auth-token)\b(\s*[:=]\s*)([^\r\n]+)',
    caseSensitive: false,
  );
  static final RegExp _bearerPattern = RegExp(
    r'\b(bearer)\s+[A-Za-z0-9._~+/=-]+',
    caseSensitive: false,
  );
  static final RegExp _keyValuePattern = RegExp(
    r'''(["']?[A-Za-z0-9_-]*(?:password|passwd|pwd|token|secret|cookie|credential|credentials|api_key|apikey|payment_num|username)["']?\s*[:=]\s*)(?:"[^"\r\n]*"|'[^'\r\n]*'|[^"'\s,;&}\]\r\n]+)''',
    caseSensitive: false,
  );
  static final RegExp _emailPattern = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');
  static final RegExp _windowsUserPattern = RegExp(
    r'([A-Za-z]):\\Users\\[^\\\s]+\\',
  );
  static final RegExp _longTokenPattern = RegExp(r'[A-Za-z0-9_\-]{32,}');
}

class _RedactState {
  _RedactState({
    required this.allowUnknownFields,
    required this.truncated,
    required this.originalCount,
  });

  final bool allowUnknownFields;
  bool truncated;
  int? originalCount;
  int? originalSize;
  final Map<String, Object?> reveals = <String, Object?>{};

  void addReveal(String pointer, Object? rawValue) {
    reveals[pointer] = rawValue;
  }
}
