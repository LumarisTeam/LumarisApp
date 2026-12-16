import 'dart:convert';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/features/mcp/mcp_constants.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

/// 已知凭据键定义（只读检查与按需查看共用）。
class DeveloperCredentialSpec {
  const DeveloperCredentialSpec({
    required this.id,
    required this.label,
    required this.storageKey,
    this.prefKeys = const <String>[],
  });

  final String id;
  final String label;

  /// 安全存储中的键名。
  final String storageKey;

  /// 可能存在于 Prefs 的旧键（只读检查，不迁移）。
  final List<String> prefKeys;
}

/// 凭据注册表：默认只给出存在状态与来源，原文仅按需单项只读读取。
class DeveloperCredentialRegistry {
  DeveloperCredentialRegistry._();

  static const List<DeveloperCredentialSpec> specs = <DeveloperCredentialSpec>[
    DeveloperCredentialSpec(
      id: 'session_cookie',
      label: 'sessionCookie',
      storageKey: 'session_cookie',
    ),
    DeveloperCredentialSpec(
      id: 'username',
      label: 'username',
      storageKey: 'username',
      prefKeys: <String>[PrefsKeys.USERNAME],
    ),
    DeveloperCredentialSpec(
      id: 'password',
      label: 'password',
      storageKey: 'password',
      prefKeys: <String>[PrefsKeys.PASSWORD],
    ),
    DeveloperCredentialSpec(
      id: 'payment_password',
      label: 'paymentPassword',
      storageKey: PrefsKeys.PAYMENT_PASSWORD,
      prefKeys: <String>[PrefsKeys.PAYMENT_PASSWORD],
    ),
    DeveloperCredentialSpec(
      id: 'payment_num',
      label: 'paymentNum',
      storageKey: PrefsKeys.PAYMENT_NUM,
      prefKeys: <String>[PrefsKeys.PAYMENT_NUM],
    ),
    DeveloperCredentialSpec(
      id: 'mcp_token',
      label: 'mcpToken',
      storageKey: McpConstants.tokenStorageKey,
    ),
  ];
}

/// 凭据存在状态（不含原文）。
class DeveloperCredentialStatus {
  const DeveloperCredentialStatus({
    required this.spec,
    required this.configured,
    required this.sources,
    this.exists,
    this.contentStatus = 'unknown',
    this.readFailed = false,
  });

  final DeveloperCredentialSpec spec;
  final bool configured;
  final List<String> sources;

  /// 仅表示存储中存在键，不代表内容非空；`containsKey` 检查不会读取原文。
  final bool? exists;

  /// `valid` / `empty` / `unknown` / `absent`。
  final String contentStatus;
  final bool readFailed;

  bool get hasPresence => exists ?? configured;

  Map<String, Object?> toMetadata() => <String, Object?>{
    'credentialId': spec.id,
    'configured': configured,
    'exists': hasPresence,
    'contentStatus': contentStatus,
    'sources': sources,
    'readFailed': readFailed,
  };
}

/// 凭据只读读取器：检查存在状态与按需单项查看，不触发 macOS 回退迁移。
class DeveloperCredentialReader {
  const DeveloperCredentialReader();

  Future<DeveloperCredentialStatus> inspect(
    DeveloperCredentialSpec spec,
  ) async {
    final sources = <String>[];
    var exists = false;
    var readFailed = false;

    if (spec.id == 'session_cookie') {
      final cookieState = _inspectSessionCookie();
      if (cookieState.exists) {
        sources.add('user_data_prefs');
        exists = true;
      }
      final contentStatus = !cookieState.exists
          ? 'absent'
          : cookieState.nonEmpty
          ? 'valid'
          : 'empty';
      return DeveloperCredentialStatus(
        spec: spec,
        configured: contentStatus == 'valid',
        exists: exists,
        contentStatus: contentStatus,
        sources: List<String>.unmodifiable(sources),
      );
    }

    try {
      final inspection = await SecureStorageService.instance.inspectReadOnly(
        key: spec.storageKey,
      );
      if (inspection.hasError) {
        readFailed = true;
      }
      exists = inspection.exists;
      sources.addAll(inspection.sources);
    } catch (_) {
      readFailed = true;
    }

    if (PrefsService.isInitialized) {
      for (final prefKey in spec.prefKeys) {
        try {
          if (PrefsService.instance.containsKey(prefKey)) {
            exists = true;
            if (!sources.contains('shared_preferences')) {
              sources.add('shared_preferences');
            }
          }
        } catch (_) {
          readFailed = true;
        }
      }
    }

    return DeveloperCredentialStatus(
      spec: spec,
      configured: false,
      exists: exists,
      contentStatus: exists ? 'unknown' : 'absent',
      sources: List<String>.unmodifiable(sources),
      readFailed: readFailed,
    );
  }

  /// 按需只读读取单项凭据原文；失败返回 null。绝不缓存或写入快照。
  Future<String?> readValue(String credentialId) async {
    if (credentialId == 'session_cookie') {
      return _readSessionCookie();
    }
    final spec = DeveloperCredentialRegistry.specs
        .where((item) => item.id == credentialId)
        .firstOrNull;
    if (spec == null) return null;

    final value = await SecureStorageService.instance.readReadOnly(
      key: spec.storageKey,
    );
    if (value != null && value.isNotEmpty) {
      return value;
    }
    if (PrefsService.isInitialized) {
      for (final prefKey in spec.prefKeys) {
        if (!PrefsService.instance.containsKey(prefKey)) continue;
        final prefValue = PrefsService.instance.getString(prefKey);
        if (prefValue != null && prefValue.isNotEmpty) return prefValue;
      }
    }
    return null;
  }

  ({bool exists, bool nonEmpty}) _inspectSessionCookie() {
    if (!PrefsService.isInitialized) {
      return (exists: false, nonEmpty: false);
    }
    final raw = PrefsService.instance.getString(PrefsKeys.USER_DATA);
    if (raw == null) {
      return (exists: false, nonEmpty: false);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded.containsKey('cookie')) {
        final cookie = decoded['cookie'];
        if (cookie is String) {
          return (exists: true, nonEmpty: cookie.isNotEmpty);
        }
        if (cookie == null) {
          return (exists: true, nonEmpty: false);
        }
      }
    } catch (_) {
      // 损坏的用户缓存视为未配置。
    }
    return (exists: false, nonEmpty: false);
  }

  String? _readSessionCookie() {
    if (!PrefsService.isInitialized) return null;
    final raw = PrefsService.instance.getString(PrefsKeys.USER_DATA);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final cookie = decoded['cookie'];
        if (cookie is String && cookie.isNotEmpty) return cookie;
      }
    } catch (_) {
      // 损坏的用户缓存视为未配置。
    }
    return null;
  }
}
