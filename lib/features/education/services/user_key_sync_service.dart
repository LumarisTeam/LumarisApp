import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/prefs_service.dart';
import '../../../core/utils/app_logger.dart';
import '../../user_keys/key_expiry_reminders.dart';
import '../../user_keys/user_key_client.dart';
import '../../user_keys/user_key_scope.dart';
import '../../user_keys/user_key_session.dart';
import '../models/user_data.dart';
import 'auth_session_guard.dart';

final userKeySyncServiceProvider = Provider<UserKeySyncService>(
  (ref) => UserKeySyncService(sessions: ref.watch(userKeySessionsProvider)),
);

/// 为已有授权更新共享数据，并核对到期提醒。
///
/// 从不创建密钥，也不保存教务凭据；失败只记录退避时间，不影响登录和界面。
class UserKeySyncService {
  UserKeySyncService({
    this.clientFactory,
    UserKeySessions? sessions,
    KeyExpiryReminderService? reminders,
    DateTime Function()? now,
  }) : _sessions = sessions,
       _reminders = reminders ?? KeyExpiryReminderService.device,
       _now = now ?? DateTime.now;

  static const String throttleKey = 'user_key_sync_throttle';
  static const Duration successInterval = Duration(hours: 6);
  static const Duration failureBackoff = Duration(minutes: 5);

  /// 有的数据可能长期抓不到，不能为它频繁请求学校系统。
  static const Duration partialInterval = Duration(hours: 1);

  /// 同一项数据被反复刷新时，两次随之更新的最短间隔。
  static const Duration refreshInterval = Duration(minutes: 10);

  final Dio Function(String origin)? clientFactory;
  final UserKeySessions? _sessions;
  final KeyExpiryReminderService _reminders;
  final DateTime Function() _now;
  (int, Future<void>)? _running;

  /// 账号与权限到上次随刷新更新的时间。
  final Map<String, DateTime> _refreshedAt = {};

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
  Future<void> recordSuccess(UserData user, {bool partial = false}) =>
      _record(user, partial ? partialInterval : successInterval);

  /// App 刚刷新过 [refreshed] 中的数据：服务端此时有缓存，只更新其中已授权的几项。
  ///
  /// 是否已授权以本机上次看到的密钥列表为准，没有授权时不发出任何请求。
  Future<void> syncRefreshed(UserData user, Set<String> refreshed) async {
    // 进行中的完整同步已经包含这些数据。
    if (!UserKeyClient.isSupportedAccount || _running != null) return;
    final account = _accountTag(user);
    final authorized =
        _stored(account)?['scopes'] as List<dynamic>? ?? const [];
    final now = _now();
    final due = refreshed.where((scope) {
      final last = _refreshedAt['$account|$scope'];
      return authorized.contains(scope) &&
          (last == null || now.difference(last).abs() >= refreshInterval);
    }).toList();
    if (due.isEmpty) return;
    for (final scope in due) {
      _refreshedAt['$account|$scope'] = now;
    }

    final sessions = _sessions ?? UserKeySessions();
    try {
      final session = sessions.open(dioFactory: clientFactory);
      session.client.allowRenewal();
      await session.client.sync(only: due);
      sessions.refreshVisibleStatus(session);
    } on UserKeyAccountChanged {
      // 账号已变化，结果作废。
    } catch (error) {
      // 定期同步会再次更新，这里不重试。
      AppLogger.warning('共享数据随刷新更新失败: ${error.runtimeType}');
    } finally {
      if (_sessions == null) sessions.dispose();
    }
  }

  /// 记住有效密钥的权限，供 [syncRefreshed] 判断。读到新的密钥列表后调用。
  Future<void> rememberKeys(
    UserData user,
    List<Map<String, dynamic>> keys,
  ) async {
    final account = _accountTag(user);
    final now = _now();
    await _write({
      'account': account,
      // 不影响定期同步的节流。
      'next': _stored(account)?['next'] ?? 0,
      'scopes': {
        for (final key in keys)
          if (isUserKeyActive(key, now)) ...userKeyScopes(key),
      }.toList(),
    });
  }

  Future<void> _sync(UserData user) async {
    final sessions = _sessions ?? UserKeySessions();
    try {
      final session = sessions.open(dioFactory: clientFactory);
      final client = session.client;
      client.allowRenewal();
      await session.refresh(includeStatus: false);
      final keys = session.keys;
      if (!client.isCurrent || keys == null) return;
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
      if (!client.isCurrent || !identical(keys, session.keys)) return;
      await rememberKeys(user, keys);
      if (!client.isCurrent) return;
      final now = _now();
      var failed = const <String>[];
      if (keys.any((key) => isUserKeyActive(key, now))) {
        failed = await client.sync();
        if (!client.isCurrent) return;
        sessions.refreshVisibleStatus(session);
      }
      await recordSuccess(user, partial: failed.isNotEmpty);
    } on UserKeyAccountChanged {
      // 账号已变化，不为旧账号记录结果。
    } catch (error) {
      // 不输出异常内容，避免把请求中的会话写进日志。
      AppLogger.warning('共享数据自动更新失败: ${error.runtimeType}');
      await _record(user, failureBackoff);
    } finally {
      if (_sessions == null) sessions.dispose();
    }
  }

  static String _accountTag(UserData user) =>
      keyAccountTag('sync', UserKeyClient.subjectOf(user.studentId));

  bool _isThrottled(UserData user) {
    final next = _stored(_accountTag(user))?['next'];
    if (next is! int) return false;
    final wait = DateTime.fromMillisecondsSinceEpoch(next).difference(_now());
    // 系统时间被调回过去时，剩余等待会超过最长间隔，此时不再等待。
    return wait > Duration.zero && wait <= successInterval;
  }

  /// 本机为该账号保存的记录；没有、属于其他账号或无法读取时为 null。
  Map<String, dynamic>? _stored(String account) {
    try {
      final stored = PrefsService.instance.getString(throttleKey);
      if (stored == null) return null;
      final data = jsonDecode(stored) as Map<String, dynamic>;
      return data['account'] == account ? data : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _record(UserData user, Duration wait) {
    final account = _accountTag(user);
    return _write({
      'account': account,
      'next': _now().add(wait).millisecondsSinceEpoch,
      'scopes': ?_stored(account)?['scopes'],
    });
  }

  Future<void> _write(Map<String, dynamic> data) async {
    try {
      await PrefsService.instance.setString(throttleKey, jsonEncode(data));
    } catch (error) {
      AppLogger.warning('记录共享数据更新时间失败', error: error);
    }
  }
}
