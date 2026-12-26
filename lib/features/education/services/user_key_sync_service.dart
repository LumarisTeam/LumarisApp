import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/prefs_service.dart';
import '../../../core/utils/app_logger.dart';
import '../../user_keys/key_expiry_reminders.dart';
import '../../user_keys/user_key_client.dart';
import '../models/user_data.dart';
import 'auth_session_guard.dart';

final userKeySyncServiceProvider = Provider<UserKeySyncService>(
  (ref) => UserKeySyncService(),
);

/// 为已有授权更新共享数据，并核对到期提醒。
///
/// 从不创建密钥，也不保存教务凭据；失败只记录退避时间，不影响登录和界面。
class UserKeySyncService {
  UserKeySyncService({
    this.clientFactory,
    KeyExpiryReminderService? reminders,
    DateTime Function()? now,
  }) : _reminders = reminders ?? KeyExpiryReminderService.device,
       _now = now ?? DateTime.now;

  static const String throttleKey = 'user_key_sync_throttle';
  static const Duration successInterval = Duration(hours: 6);
  static const Duration failureBackoff = Duration(minutes: 5);

  final Dio Function(String origin)? clientFactory;
  final KeyExpiryReminderService _reminders;
  final DateTime Function() _now;
  (int, Future<void>)? _running;

  /// [force] 跳过节流，用于用户刚完成登录时。
  Future<void> syncIfAuthorized(UserData user, {bool force = false}) {
    if (!UserKeyClient.isSupportedAccount) return Future.value();

    final revision = AuthSessionGuard.revision.value;
    final running = _running;
    if (running != null && running.$1 == revision) return running.$2;
    if (!force && _isThrottled(user)) return Future.value();

    late final Future<void> sync;
    sync = _sync(user).whenComplete(() {
      if (identical(_running?.$2, sync)) _running = null;
    });
    _running = (revision, sync);
    return sync;
  }

  /// 用户在页面上手动更新成功后调用，避免紧接着再自动同步一次。
  Future<void> recordSuccess(UserData user) => _record(user, successInterval);

  Future<void> _sync(UserData user) async {
    final client = UserKeyClient.create(dioFactory: clientFactory);
    void cancel() {
      if (!client.isCurrent) client.close();
    }

    AuthSessionGuard.revision.addListener(cancel);
    try {
      final keys = await client.keys();
      try {
        await _reminders.reconcile(
          client.origin,
          client.subject!,
          KeyExpiryNotice.fromKeys(keys),
          isCurrent: () => client.isCurrent,
        );
      } catch (_) {
        // 本机提醒失败不影响共享数据更新。
      }
      if (!client.isCurrent) return;
      final now = _now();
      if (keys.any((key) => isUserKeyActive(key, now))) await client.sync();
      await _record(user, successInterval);
    } on UserKeyAccountChanged {
      // 账号已变化，不为旧账号记录结果。
    } catch (error) {
      // 不输出异常内容，避免把请求中的会话写进日志。
      AppLogger.warning('共享数据自动更新失败: ${error.runtimeType}');
      await _record(user, failureBackoff);
    } finally {
      AuthSessionGuard.revision.removeListener(cancel);
      client.close();
    }
  }

  static String _accountTag(UserData user) =>
      keyAccountTag('sync', UserKeyClient.subjectOf(user.studentId));

  bool _isThrottled(UserData user) {
    try {
      final stored = PrefsService.instance.getString(throttleKey);
      if (stored == null) return false;
      final data = jsonDecode(stored) as Map<String, dynamic>;
      final wait = DateTime.fromMillisecondsSinceEpoch(
        data['next'] as int,
      ).difference(_now());
      // 系统时间被调回过去时，剩余等待会超过最长间隔，此时不再等待。
      return data['account'] == _accountTag(user) &&
          wait > Duration.zero &&
          wait <= successInterval;
    } catch (_) {
      return false;
    }
  }

  Future<void> _record(UserData user, Duration wait) async {
    try {
      await PrefsService.instance.setString(
        throttleKey,
        jsonEncode({
          'account': _accountTag(user),
          'next': _now().add(wait).millisecondsSinceEpoch,
        }),
      );
    } catch (error) {
      AppLogger.warning('记录共享数据更新时间失败', error: error);
    }
  }
}
