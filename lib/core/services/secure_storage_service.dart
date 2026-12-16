import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';

/// 只读凭据检查结果，不携带任何迁移或写入动作。
class SecureStorageInspection {
  const SecureStorageInspection({
    required this.key,
    this.keychainExists = false,
    this.fallbackExists = false,
    this.keychainValue,
    this.fallbackValue,
    this.contentInspected = false,
    this.keychainReadFailed = false,
    this.fallbackReadFailed = false,
  });

  final String key;

  /// `containsKey` 返回的存在状态（不代表内容非空）。
  final bool keychainExists;
  final bool fallbackExists;

  /// 仅在显式单项读取时填充，普通存在性检查不读取原文。
  final String? keychainValue;
  final String? fallbackValue;
  final bool contentInspected;
  final bool keychainReadFailed;
  final bool fallbackReadFailed;

  bool get exists =>
      keychainExists ||
      fallbackExists ||
      keychainValue != null ||
      fallbackValue != null;

  bool? get contentValid =>
      contentInspected ? (value != null && value!.isNotEmpty) : null;

  String get contentStatus {
    if (!contentInspected) return exists ? 'unknown' : 'absent';
    return contentValid! ? 'valid' : 'empty';
  }

  /// 仅在内容已确认非空时为 true；仅 `containsKey` 检查时内容状态为 unknown。
  bool get configured => contentValid == true;

  bool get hasError => keychainReadFailed || fallbackReadFailed;

  /// 存储来源（`keychain`、`macos_fallback`）。
  List<String> get sources => <String>[
    if (keychainExists || keychainValue != null) 'keychain',
    if (fallbackExists || fallbackValue != null) 'macos_fallback',
  ];

  /// 按真实读取优先级取值：钥匙串优先，其次 macOS 回退。
  String? get value => keychainValue ?? fallbackValue;

  /// 可序列化的存在状态摘要（不含凭据原文）。
  Map<String, Object?> toMetadata() => <String, Object?>{
    'configured': configured,
    'exists': exists,
    'contentStatus': contentStatus,
    'sources': sources,
    'keychainExists': keychainExists,
    'fallbackExists': fallbackExists,
    'keychainReadFailed': keychainReadFailed,
    'fallbackReadFailed': fallbackReadFailed,
  };
}

/// 安全存储服务
///
/// 使用 flutter_secure_storage 存储敏感信息（如密码、Token等）
class SecureStorageService {
  SecureStorageService._();

  /// macOS 回退键前缀，供凭据诊断识别旁路数据。
  static const String macOsFallbackPrefix = 'secure_storage_fallback.';

  static final SecureStorageService _instance = SecureStorageService._();

  static SecureStorageService get instance => _instance;

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
    mOptions: MacOsOptions(
      accessibility: KeychainAccessibility.first_unlock,
      // Debug/Profile 在 Xcode 中禁用了签名，无法使用要求 entitlement 的
      // Data Protection Keychain；这两种构建使用 macOS 登录钥匙串。
      usesDataProtectionKeychain: kReleaseMode,
    ),
  );

  bool get _shouldUseMacOsFallback => !kIsWeb && Platform.isMacOS;

  String _fallbackKey(String key) => '$macOsFallbackPrefix$key';

  /// 指定凭据在 SharedPreferences 中的 macOS 回退键名。
  static String fallbackPrefKey(String key) => '$macOsFallbackPrefix$key';

  Future<bool> _writeFallback({
    required String key,
    required String? value,
  }) async {
    try {
      final prefs = PrefsService.instance;
      final fallbackKey = _fallbackKey(key);

      if (value == null) {
        await prefs.remove(fallbackKey);
      } else {
        await prefs.setString(fallbackKey, value);
      }

      return true;
    } catch (e, stackTrace) {
      AppLogger.error(
        'SecureStorage macOS fallback write error',
        error: e,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  Future<String?> _readFallback({required String key}) async {
    try {
      final prefs = PrefsService.instance;
      return prefs.getString(_fallbackKey(key));
    } catch (e, stackTrace) {
      AppLogger.error(
        'SecureStorage macOS fallback read error',
        error: e,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<bool> _deleteFallback({required String key}) async {
    try {
      final prefs = PrefsService.instance;
      await prefs.remove(_fallbackKey(key));
      return true;
    } catch (e, stackTrace) {
      AppLogger.error(
        'SecureStorage macOS fallback delete error',
        error: e,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  Future<bool> _deleteAllFallback() async {
    try {
      final prefs = PrefsService.instance;
      final keys = prefs
          .getKeys()
          .where((key) => key.startsWith(macOsFallbackPrefix))
          .toList();

      for (final key in keys) {
        await prefs.remove(key);
      }

      return true;
    } catch (e, stackTrace) {
      AppLogger.error(
        'SecureStorage macOS fallback deleteAll error',
        error: e,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  /// 保存字符串
  Future<bool> write({required String key, required String? value}) async {
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
      if (_shouldUseMacOsFallback) {
        await _deleteFallback(key: key);
      }
      return true;
    } catch (e, stackTrace) {
      AppLogger.error(
        'SecureStorage write error',
        error: e,
        stackTrace: stackTrace,
      );
      if (_shouldUseMacOsFallback) {
        AppLogger.warning(
          'SecureStorage write fallback to SharedPreferences on macOS',
        );
        return _writeFallback(key: key, value: value);
      }
      return false;
    }
  }

  /// 读取字符串
  Future<String?> read({required String key}) async {
    try {
      final value = await _storage.read(key: key);
      if (value != null || !_shouldUseMacOsFallback) {
        return value;
      }

      // 权限配置修复后，仍需接回旧版本降级保存的凭据。只有写入
      // Keychain 成功后才能移除旧副本，避免迁移失败时丢失数据。
      final fallbackValue = await _readFallback(key: key);
      if (fallbackValue != null) {
        await write(key: key, value: fallbackValue);
      }
      return fallbackValue;
    } catch (e, stackTrace) {
      AppLogger.error(
        'SecureStorage read error',
        error: e,
        stackTrace: stackTrace,
      );
      if (_shouldUseMacOsFallback) {
        AppLogger.warning(
          'SecureStorage read fallback to SharedPreferences on macOS',
        );
        return _readFallback(key: key);
      }
      return null;
    }
  }

  /// 只读检查凭据在钥匙串与 macOS 回退存储中的存在状态。
  ///
  /// 使用 `containsKey` 仅检查存在性，不读取凭据原文、不迁移回退值、不写入、
  /// 不删除任何数据。内容是否为空只有在显式 [readReadOnly] 时才会确认。
  Future<SecureStorageInspection> inspectReadOnly({required String key}) async {
    var keychainReadFailed = false;
    var fallbackReadFailed = false;
    var keychainExists = false;
    var fallbackExists = false;

    try {
      keychainExists = await _storage.containsKey(key: key);
    } catch (e, stackTrace) {
      keychainReadFailed = true;
      AppLogger.error(
        'SecureStorage read-only inspect error',
        error: e,
        stackTrace: stackTrace,
      );
    }

    try {
      if (PrefsService.isInitialized) {
        fallbackExists = PrefsService.instance.containsKey(fallbackPrefKey(key));
      }
    } catch (e, stackTrace) {
      fallbackReadFailed = true;
      AppLogger.error(
        'SecureStorage fallback read-only inspect error',
        error: e,
        stackTrace: stackTrace,
      );
    }

    return SecureStorageInspection(
      key: key,
      keychainExists: keychainExists,
      fallbackExists: fallbackExists,
      keychainReadFailed: keychainReadFailed,
      fallbackReadFailed: fallbackReadFailed,
    );
  }

  /// 只读读取凭据原文（不回退迁移、不写入），供开发者模式单项临时查看。
  Future<String?> readReadOnly({required String key}) async {
    var keychainReadFailed = false;
    var fallbackReadFailed = false;
    String? keychainValue;
    String? fallbackValue;

    try {
      keychainValue = await _storage.read(key: key);
    } catch (e, stackTrace) {
      keychainReadFailed = true;
      AppLogger.error(
        'SecureStorage read-only error',
        error: e,
        stackTrace: stackTrace,
      );
    }

    try {
      if (PrefsService.isInitialized) {
        final fallbackKey = fallbackPrefKey(key);
        if (PrefsService.instance.containsKey(fallbackKey)) {
          fallbackValue = PrefsService.instance.getString(fallbackKey);
        }
      }
    } catch (e, stackTrace) {
      fallbackReadFailed = true;
      AppLogger.error(
        'SecureStorage fallback read-only error',
        error: e,
        stackTrace: stackTrace,
      );
    }

    final inspection = SecureStorageInspection(
      key: key,
      keychainExists: keychainValue != null,
      fallbackExists: fallbackValue != null,
      keychainValue: keychainValue,
      fallbackValue: fallbackValue,
      contentInspected: true,
      keychainReadFailed: keychainReadFailed,
      fallbackReadFailed: fallbackReadFailed,
    );
    if (inspection.contentValid!) return inspection.value;
    return null;
  }

  /// 删除
  Future<bool> delete({required String key}) async {
    try {
      await _storage.delete(key: key);
      if (_shouldUseMacOsFallback) {
        return await _deleteFallback(key: key);
      }
      return true;
    } catch (e, stackTrace) {
      AppLogger.error(
        'SecureStorage delete error',
        error: e,
        stackTrace: stackTrace,
      );
      if (_shouldUseMacOsFallback) {
        AppLogger.warning(
          'SecureStorage delete fallback to SharedPreferences on macOS',
        );
        return _deleteFallback(key: key);
      }
      return false;
    }
  }

  /// 清除所有
  Future<bool> deleteAll() async {
    try {
      await _storage.deleteAll();
      if (_shouldUseMacOsFallback) {
        return await _deleteAllFallback();
      }
      return true;
    } catch (e, stackTrace) {
      AppLogger.error(
        'SecureStorage deleteAll error',
        error: e,
        stackTrace: stackTrace,
      );
      if (_shouldUseMacOsFallback) {
        AppLogger.warning(
          'SecureStorage deleteAll fallback to SharedPreferences on macOS',
        );
        return _deleteAllFallback();
      }
      return false;
    }
  }
}
