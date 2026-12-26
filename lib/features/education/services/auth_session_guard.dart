import 'package:flutter/foundation.dart';

/// 登录代际守卫
///
/// 登出（或任何清空教务会话的操作）会递增代际号。所有网络登录在写回
/// `USER_DATA` 前必须确认代际未变，避免登出瞬间仍在途的登录请求把
/// 登录态重新写回本地。
class AuthSessionGuard {
  AuthSessionGuard._();

  static int _epoch = 0;
  static final ValueNotifier<int> _revision = ValueNotifier<int>(0);
  static final ValueNotifier<int> _renewal = ValueNotifier<int>(0);

  /// 当前登录代际。
  static int get epoch => _epoch;

  /// 会话上下文变化通知（登出、切换学校、登录身份写入等）。
  ///
  /// 只递增计数，不携带任何身份或凭据数据，供开发者模式等本地诊断清理旧快照。
  static ValueListenable<int> get revision => _revision;

  /// 静默续登成功通知。身份没有变化，因此不影响 [epoch] 和 [revision]。
  static ValueListenable<int> get renewal => _renewal;

  /// 新的登录态写入本地后调用。
  static void notifySessionRenewed() {
    _renewal.value++;
  }

  /// 使所有在途登录结果失效。
  ///
  /// 必须在清空用户数据之前调用，让后续写入无法通过代际校验。
  static void invalidate() {
    _epoch++;
    _revision.value++;
  }

  /// 标记身份或学校上下文发生变化，但不递增登录代际。
  static void notifyIdentityChanged() {
    _revision.value++;
  }

  /// [capturedEpoch] 是否仍对应当前会话。
  static bool isCurrent(int capturedEpoch) => capturedEpoch == _epoch;
}
