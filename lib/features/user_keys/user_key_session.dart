import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../education/services/auth_session_guard.dart';
import 'user_key_client.dart';
import 'user_key_scope.dart';

final userKeySessionsProvider = Provider<UserKeySessions>((ref) {
  final sessions = UserKeySessions();
  ref.onDispose(sessions.dispose);
  return sessions;
});

/// 同一账号下，密钥管理、MCP、日历订阅及自动同步共用一个客户端。
class UserKeySessions extends ChangeNotifier {
  UserKeySessions() {
    AuthSessionGuard.revision.addListener(_clear);
  }

  UserKeySession? _current;

  UserKeySession? get current =>
      (_current?.client.isCurrent ?? false) ? _current : null;

  /// 调用前应先确认 [UserKeyClient.isSupportedAccount]。
  UserKeySession open({Dio Function(String origin)? dioFactory}) {
    if (current case final session?) return session;
    _clear();
    return _current = UserKeySession._(
      UserKeyClient.create(dioFactory: dioFactory),
      notifyListeners,
    );
  }

  /// 后台同步完成时，仅在密钥面板仍打开的情况下更新显示的快照时间。
  void refreshVisibleStatus(UserKeySession session) {
    if (hasListeners && session == current) unawaited(session.refreshStatus());
  }

  void _clear() {
    _current?.client.close();
    _current = null;
  }

  @override
  void dispose() {
    AuthSessionGuard.revision.removeListener(_clear);
    _clear();
    super.dispose();
  }
}

/// 只在内存中保存列表元数据。未加载成功时为 null，与空列表区分。
class UserKeySession {
  UserKeySession._(this.client, this._notify);

  final UserKeyClient client;
  final VoidCallback _notify;

  List<Map<String, dynamic>>? _keys;
  List<Map<String, dynamic>>? get keys => _keys;
  List<UserKeySyncStatus>? _syncStatus;
  List<UserKeySyncStatus>? get syncStatus => _syncStatus;
  List<UserKeyScope>? scopes;

  Future<void>? _refreshing;
  bool _includeStatus = false;
  int _keysRevision = 0;
  int _statusRevision = 0;

  /// 页面可以加入自动同步正在读取的列表。写请求即使超时也可能已经生效，
  /// 核对结果时必须重新查询，不能复用写请求之前的列表。
  Future<void> refresh({
    bool includeStatus = true,
    bool afterMutation = false,
  }) {
    final pending = _refreshing;
    if (pending != null && !afterMutation) {
      if (includeStatus) _includeStatus = true;
      return pending;
    }
    _includeStatus = includeStatus;
    final revision = ++_keysRevision;
    return _refreshing = _load(revision).whenComplete(() {
      if (revision == _keysRevision) _refreshing = null;
    });
  }

  Future<void> _load(int revision) async {
    final statusRevision = ++_statusRevision;
    void loadStatus() {
      if (_includeStatus && statusRevision == _statusRevision) {
        unawaited(refreshStatus());
      }
    }

    final overview = await client.loadKeys(onLegacy: loadStatus);
    if (!client.isCurrent) throw const UserKeyAccountChanged();
    if (revision != _keysRevision) return;
    _keys = overview.keys;
    scopes = overview.scopes ?? scopes;
    if (overview.syncStatus == null) {
      // 新旧服务器混用时，可能只有列表请求落到了旧版本。
      loadStatus();
    } else if (statusRevision == _statusRevision) {
      _syncStatus = overview.syncStatus;
    }
    _notify();
  }

  /// 快照状态不影响对密钥的操作，单独读取时不阻塞列表。
  Future<void> refreshStatus() async {
    final revision = ++_statusRevision;
    try {
      final latest = await client.syncStatus();
      if (revision != _statusRevision || !client.isCurrent) return;
      _syncStatus = latest;
      _notify();
    } on UserKeyAccountChanged {
      // 旧账号的在途请求作废。
    }
  }

  /// 先显示服务端确认的结果，避免后续刷新失败时仍显示旧授权。
  void patchKey(String id, Map<String, dynamic> changes) {
    if (!client.isCurrent) return;
    _keysRevision++;
    _statusRevision++;
    _refreshing = null;
    final metadata = UserKeyClient.keyMetadata(changes);
    final existing = _keys ?? const <Map<String, dynamic>>[];
    _keys = [
      if (metadata['id'] == id && !existing.any((key) => key['id'] == id))
        metadata,
      for (final key in existing)
        if (key['id'] == id) {...key, ...metadata} else key,
    ];
    _notify();
  }
}
