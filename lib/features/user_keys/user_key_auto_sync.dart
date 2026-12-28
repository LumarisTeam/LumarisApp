import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/user_store.dart';
import '../education/services/auth_session_guard.dart';
import '../education/services/user_key_sync_service.dart';
import 'shared_data_refresh.dart';

/// 应用级自动同步，由 main 在首帧后启动。
final userKeyAutoSyncProvider = Provider<UserKeyAutoSync>((ref) {
  final autoSync = UserKeyAutoSync(ref);
  ref.onDispose(autoSync.dispose);
  return autoSync;
});

/// 在应用启动、回到前台和静默续登后触发一次受节流的授权数据更新，
/// 并在 App 刷新课表、成绩等数据后更新对应的几项。
class UserKeyAutoSync {
  UserKeyAutoSync(this._ref);

  final Ref _ref;
  AppLifecycleListener? _lifecycle;
  StreamSubscription<Set<String>>? _refreshes;
  Timer? _pending;
  final Set<String> _refreshed = {};

  /// 几项数据常常接连刷新，合并成一次请求。
  static const Duration mergeDelay = Duration(seconds: 5);

  void start() {
    if (_lifecycle != null) return;
    _lifecycle = AppLifecycleListener(onResume: _trigger);
    AuthSessionGuard.renewal.addListener(_trigger);
    _refreshes = SharedDataRefresh.stream.listen(_onRefreshed);
    _trigger();
  }

  void _trigger() {
    final user = _ref.read(userStoreProvider);
    if (!user.isLogin || user.userData == null) return;
    // 不等待：失败由服务内部处理，不影响界面和登录。
    _ref.read(userKeySyncServiceProvider).syncIfAuthorized(user.userData!);
  }

  void _onRefreshed(Set<String> scopes) {
    _refreshed.addAll(scopes);
    _pending ??= Timer(mergeDelay, () {
      _pending = null;
      final merged = {..._refreshed};
      _refreshed.clear();
      final user = _ref.read(userStoreProvider);
      if (!user.isLogin || user.userData == null) return;
      unawaited(
        _ref
            .read(userKeySyncServiceProvider)
            .syncRefreshed(user.userData!, merged),
      );
    });
  }

  void dispose() {
    _pending?.cancel();
    _refreshes?.cancel();
    _lifecycle?.dispose();
    AuthSessionGuard.renewal.removeListener(_trigger);
  }
}
