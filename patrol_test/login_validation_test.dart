import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:patrol/patrol.dart';

import 'support/app_driver.dart';

void main() {
  patrolTest('P0-02 should_reject_blank_login_when_guest_submits', ($) async {
    final app = AppDriver($);
    await app.launch(requirePrompt: false);
    final container = app.container;
    await app.openLoginAsGuest();

    expect(app.widget<McButton>(#loginSubmit).onPressed, isNull);

    await $(
      #loginAgreement,
    ).scrollTo().tap(settlePolicy: SettlePolicy.noSettle);
    await app.waitForRouteTransition();
    expect(app.widget<McButton>(#loginSubmit).onPressed, isNotNull);

    await app.submitLogin();
    // 提示不响应点击且约 3 秒后消失，只能检查是否存在。
    await $(app.l10n.emptyCredentials).waitUntilExists();

    expect($(#loginSubmit).exists, isTrue);
    expect(container.read(userStoreProvider).isLogin, isFalse);
  });
}
