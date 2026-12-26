import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/services/app_locale_service.dart';
import '../system/notifications/notification_service.dart';

const keyExpiryPayloadPrefix = 'user-key-expiry:';
const keyExpiryChannelId = 'user_key_expiry';

String keyAccountTag(String issuer, String subject) =>
    sha256.convert(utf8.encode(jsonEncode([issuer, subject]))).toString();

class KeyExpiryNotice {
  const KeyExpiryNotice(this.id, this.expiresAt);
  final String id;
  final DateTime expiresAt;

  /// 从服务端密钥列表中取出未撤销的密钥。
  static List<KeyExpiryNotice> fromKeys(List<Map<String, dynamic>> keys) => [
    for (final key in keys)
      if (key['revokedAt'] == null)
        KeyExpiryNotice(
          key['id'] as String,
          DateTime.parse(key['expiresAt'] as String),
        ),
  ];
}

/// 密钥未撤销且未过期。
bool isUserKeyActive(Map<String, dynamic> key, DateTime now) =>
    key['revokedAt'] == null &&
    DateTime.parse(key['expiresAt'] as String).isAfter(now);

abstract class KeyExpiryTransport {
  Future<Map<int, String>> pending();
  Future<void> schedule(int id, DateTime at, String payload);
  Future<void> cancel(int id);
}

class DeviceKeyExpiryTransport implements KeyExpiryTransport {
  final service = NotificationService.instance;
  bool get supported =>
      !kIsWeb &&
      [
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.macOS,
      ].contains(defaultTargetPlatform);
  @override
  Future<Map<int, String>> pending() async {
    if (!supported) return {};
    await service.ensureInitialized(requestPermissions: false);
    return {
      for (final item
          in await service.notifications.pendingNotificationRequests())
        if (item.payload?.startsWith(keyExpiryPayloadPrefix) ?? false)
          item.id: item.payload!,
    };
  }

  @override
  Future<void> cancel(int id) async {
    if (supported) await service.notifications.cancel(id: id);
  }

  @override
  Future<void> schedule(int id, DateTime at, String payload) async {
    if (!supported) return;
    final l = AppLocaleService.currentL10n();
    await service.notifications.zonedSchedule(
      id: id,
      title: l.accessKeysExpiryTitle,
      body: l.accessKeysExpiryBody,
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      payload: payload,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          keyExpiryChannelId,
          'User key expiry',
          importance: Importance.defaultImportance,
        ),
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
      ),
    );
  }
}

/// Seven-day notifications contain no account, secret, or course information.
class KeyExpiryReminderService {
  KeyExpiryReminderService(this.transport, {DateTime Function()? now})
    : now = now ?? DateTime.now;
  final KeyExpiryTransport transport;
  final DateTime Function() now;
  static final device = KeyExpiryReminderService(DeviceKeyExpiryTransport());
  static bool dueSoon(DateTime expiresAt, DateTime now) =>
      expiresAt.isAfter(now) &&
      !expiresAt.isAfter(now.add(const Duration(days: 7)));

  /// 使本机排期与当前账号的密钥一致；其他账号遗留的排期一并取消。
  Future<void> reconcile(
    String issuer,
    String subject,
    List<KeyExpiryNotice> keys, {
    bool Function()? isCurrent,
  }) async {
    final prefix = '$keyExpiryPayloadPrefix${keyAccountTag(issuer, subject)}:';
    final pending = await transport.pending();
    final desired = <int, (DateTime, String)>{};
    for (final key in keys) {
      final at = key.expiresAt.subtract(const Duration(days: 7));
      if (!at.isAfter(now())) {
        continue;
      } // In-app banner covers the final seven days.
      final bytes = sha256.convert(utf8.encode('$prefix${key.id}')).bytes;
      final id =
          0x60000000 |
          ((bytes[0] & 15) << 24) |
          (bytes[1] << 16) |
          (bytes[2] << 8) |
          bytes[3];
      desired[id] = (at, '$prefix${key.id}:${at.toUtc().toIso8601String()}');
    }
    for (final entry in pending.entries) {
      if (isCurrent != null && !isCurrent()) return;
      if (desired[entry.key]?.$2 != entry.value) {
        await transport.cancel(entry.key);
      }
    }
    for (final entry in desired.entries) {
      if (isCurrent != null && !isCurrent()) return;
      if (pending[entry.key] != entry.value.$2) {
        await transport.schedule(entry.key, entry.value.$1, entry.value.$2);
        if (isCurrent != null && !isCurrent()) {
          await transport.cancel(entry.key);
        }
      }
    }
  }

  /// 退出或切换账号时取消全部密钥提醒，不涉及课程通知。
  Future<void> cancelAll() async {
    for (final id in (await transport.pending()).keys) {
      await transport.cancel(id);
    }
  }
}
