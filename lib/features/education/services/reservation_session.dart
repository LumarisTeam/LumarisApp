import 'dart:convert';

import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/services/prefs_service.dart';
import '../../../state/prefs_keys.dart';
import 'education_write_guard.dart';

/// Android WebView 的默认存储在应用内共享，首次进入或身份变化时先清理。
class ReservationSession {
  static Future<void> clearStorage(WebViewController controller) async {
    await WebViewCookieManager().clearCookies();
    await controller.clearLocalStorage();
    await controller.clearCache();
  }

  /// 由教务会话清理流程在串行锁内调用。
  static Future<void> logout() async {
    final prefs = PrefsService.instance;
    if (!prefs.containsKey(PrefsKeys.reservationOwner)) return;
    await prefs.remove(PrefsKeys.reservationOwner);
    await clearStorage(WebViewController());
  }

  static Future<void> prepare(
    EducationSessionContext session,
    Future<void> Function() clear,
  ) => EducationWriteGuard.runSerialized(() async {
    if (session.studentId.isEmpty || !EducationWriteGuard.isCurrent(session)) {
      throw StateError('预约登录状态已失效');
    }
    final prefs = PrefsService.instance;
    final owner = jsonEncode([
      session.schoolKey,
      session.loginMode,
      session.studentId,
    ]);
    if (prefs.getString(PrefsKeys.reservationOwner) == owner) return;
    await clear();
    if (!EducationWriteGuard.isCurrent(session) ||
        !await prefs.setString(PrefsKeys.reservationOwner, owner)) {
      throw StateError('无法确认预约登录状态');
    }
  });
}
