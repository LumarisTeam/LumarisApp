import 'dart:async';

import 'user_key_scope.dart';

/// App 刚从服务端刷新过的数据，对应的共享快照可以随之更新。
///
/// 数据服务都是静态方法，也会在后台任务中运行；没有监听者时通知直接忽略。
abstract final class SharedDataRefresh {
  static final StreamController<Set<String>> _refreshed =
      StreamController<Set<String>>.broadcast(sync: true);

  /// 每次给出受影响的权限。
  static Stream<Set<String>> get stream => _refreshed.stream;

  static void courses() =>
      _refreshed.add(const {UserKeyScope.courses, UserKeyScope.calendar});

  static void exams() =>
      _refreshed.add(const {UserKeyScope.exams, UserKeyScope.calendar});

  static void scores() => _refreshed.add(const {UserKeyScope.scores});

  static void progress() => _refreshed.add(const {UserKeyScope.progress});

  static void program() => _refreshed.add(const {UserKeyScope.program});
}
