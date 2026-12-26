import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import 'key_expiry_reminders.dart';

/// Device-only copies. Never falls back to preferences or a server-side secret.
class UserKeyCopyStore {
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    // Android 插件按命名空间缓存实例。若与登录凭据共用默认空间，先访问的一方
    // 会决定双方的键前缀，因此副本必须使用独立命名空间。
    aOptions: AndroidOptions(storageNamespace: 'user_key_copies'),
  );
  static final _auth = LocalAuthentication();

  /// 只有 iOS 和 Android 会保存本机副本。
  static bool get isPlatformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  static Future<bool> supported() async {
    if (!isPlatformSupported) return false;
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<void> _writes = Future.value();
  static Future<void> _serialize(Future<void> Function() operation) {
    final next = _writes.then((_) => operation());
    _writes = next.catchError((Object _) {});
    return next;
  }

  static String _key(String issuer, String subject, String id) =>
      'user_key_copy_${sha256.convert(utf8.encode('$issuer|$subject|$id'))}';
  static const _indexPrefix = 'user_key_index_';
  static String _index(String issuer, String subject) =>
      '$_indexPrefix${keyAccountTag(issuer, subject)}';

  /// 主体标识中的学籍号，例如 `xauat:undergraduate:1,2` 得到 {1, 2}。
  static Set<String> _studentIds(String subject) =>
      subject.split(':').last.split(',').toSet();

  /// [subject] 以及本机记录过的、属于同一学生的其他主体。
  ///
  /// 服务端会在学籍号增减时把密钥移到新主体，测试账号也使用单独的主体前缀，
  /// 因此不能只按当前主体查找副本。学籍号必须完全相同才算同一学生。
  static Future<Set<String>> _subjects(String issuer, String subject) async {
    final ids = _studentIds(subject);
    final result = {subject};
    for (final entry in (await _storage.readAll()).entries) {
      if (!entry.key.startsWith(_indexPrefix)) continue;
      final index = jsonDecode(entry.value);
      if (index is! Map || index['issuer'] != issuer) continue;
      final recorded = index['subject'] as String;
      if (_studentIds(recorded).any(ids.contains)) result.add(recorded);
    }
    return result;
  }

  static Future<Set<String>> _indexedIds(String issuer, String subject) async {
    final raw = await _storage.read(key: _index(issuer, subject));
    if (raw == null) return {};
    final index = jsonDecode(raw);
    // 早期索引只是 ID 列表，没有记录主体。
    return ((index is Map ? index['ids'] : index) as List)
        .cast<String>()
        .toSet();
  }

  static Future<void> save(
    String issuer,
    String subject,
    String id,
    String token,
  ) => _serialize(() async {
    final ids = (await _indexedIds(issuer, subject))..add(id);
    // Register before writing, so interruption cannot leave an untracked copy.
    await _storage.write(
      key: _index(issuer, subject),
      value: jsonEncode({
        'issuer': issuer,
        'subject': subject,
        'ids': ids.toList(),
      }),
    );
    await _storage.write(key: _key(issuer, subject, id), value: token);
  });

  static Future<void> removeAccount(String issuer, String subject) =>
      _serialize(() async {
        for (final owner in await _subjects(issuer, subject)) {
          final ids = await _indexedIds(issuer, owner);
          // Recognize copies created before the account index was introduced.
          for (final entry in (await _storage.readAll()).entries) {
            if (!entry.key.startsWith('user_key_copy_')) continue;
            final match = RegExp(
              r'^lum_(?:mcp|cal)_([a-f0-9]+)\.',
            ).firstMatch(entry.value);
            if (match != null &&
                entry.key == _key(issuer, owner, match.group(1)!)) {
              ids.add(match.group(1)!);
            }
          }
          for (final id in ids) {
            await _storage.delete(key: _key(issuer, owner, id));
          }
          await _storage.delete(key: _index(issuer, owner));
        }
      });

  /// 副本所在的存储键；没有副本时为 null。
  static Future<String?> _find(String issuer, String subject, String id) async {
    for (final owner in await _subjects(issuer, subject)) {
      final key = _key(issuer, owner, id);
      if (await _storage.containsKey(key: key)) return key;
    }
    return null;
  }

  static Future<bool> hasCopy(String issuer, String subject, String id) async =>
      await _find(issuer, subject, id) != null;

  static Future<String?> read(
    String issuer,
    String subject,
    String id,
    String reason,
  ) async {
    if (!await supported() ||
        !await _auth.authenticate(localizedReason: reason)) {
      return null;
    }
    final key = await _find(issuer, subject, id);
    return key == null ? null : _storage.read(key: key);
  }

  static Future<void> remove(String issuer, String subject, String id) =>
      _serialize(() async {
        for (final owner in await _subjects(issuer, subject)) {
          await _storage.delete(key: _key(issuer, owner, id));
        }
      });
}
