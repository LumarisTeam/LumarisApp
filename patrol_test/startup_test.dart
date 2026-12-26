import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:patrol/patrol.dart';

import 'support/app_driver.dart';

void main() {
  patrolTest('P0-01 should_stay_usable_when_notification_is_denied', ($) async {
    final app = AppDriver($);
    await app.launch(requirePrompt: true);

    // 除通知权限外，启动时不应再出现其他权限弹窗。
    expect(
      await $.platform.mobile.isPermissionDialogVisible(
        timeout: const Duration(seconds: 3),
      ),
      isFalse,
      reason: '拒绝通知权限后又出现了其他权限弹窗',
    );

    await app.openProfile();
    await $(#profileGuest).waitUntilVisible();

    // 个人页是底部标签页，系统返回键会退出应用，因此点击“首页”返回。
    await app.openTab(app.l10n.home);
    await app.waitForRouteTransition();
    expect($(#profileGuest).visible, isFalse);
    expect($(McBottomBar).visible, isTrue);
  });
}
