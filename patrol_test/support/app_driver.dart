import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/app_locale_service.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/main.dart' as app;
import 'package:luamris_ui/luamris_ui.dart';
import 'package:patrol/patrol.dart';

/// 各用例共用的启动、导航和等待步骤。
class AppDriver {
  AppDriver(this.$);

  final PatrolIntegrationTester $;

  static const _pollInterval = Duration(milliseconds: 100);

  AppLocalizations get l10n => AppLocaleService.currentL10n();

  ProviderContainer get container =>
      ProviderScope.containerOf($.tester.element(find.byType(McBottomBar)));

  /// 启动应用并拒绝通知权限，直到首页底栏可操作。
  ///
  /// [requirePrompt] 为 true 时，权限弹窗没有出现即失败；
  /// 否则弹窗出现才处理。
  Future<void> launch({required bool requirePrompt}) async {
    await app.main();
    await $.pump();

    // main() 不等待权限请求，弹窗出现的时间不固定。
    final prompted = await $.platform.mobile.isPermissionDialogVisible(
      timeout: const Duration(seconds: 10),
    );
    if (requirePrompt) {
      expect(prompted, isTrue, reason: '通知权限弹窗没有出现，请检查快照和权限状态');
    }
    if (prompted) await $.platform.mobile.denyPermission();

    await $(McBottomBar).waitUntilVisible();
  }

  Future<void> openTab(String label) =>
      $(McBottomBar).$(label).tap(settlePolicy: SettlePolicy.noSettle);

  Future<void> openProfile() => openTab(l10n.profile);

  Future<void> openLoginAsGuest() async {
    // iOS 液态玻璃底栏的选中层会盖住当前标签的文字，已在个人页时不能再点。
    if (!$(#profileGuest).visible) await openProfile();
    await $(#profileGuest).waitUntilVisible();
    await $(#profileGuest).tap(settlePolicy: SettlePolicy.noSettle);
    await $(#loginSubmit).waitUntilExists();
    await waitForRouteTransition();
  }

  Future<void> submitLogin() =>
      $(#loginSubmit).scrollTo().tap(settlePolicy: SettlePolicy.noSettle);

  /// 等待转场结束。页面上可能有持续转动的指示器，不能依赖动画全部停止。
  Future<void> waitForRouteTransition() =>
      $.pump(const Duration(milliseconds: 600));

  T widget<T extends Widget>(Symbol key) =>
      $.tester.widget<T>($(key).finder.first);

  /// 输入框的当前内容。只能用于比较，不要写入日志或断言信息。
  String inputText(Symbol key) => $.tester
      .widget<EditableText>(
        find.descendant(of: $(key).finder, matching: find.byType(EditableText)),
      )
      .controller
      .text;

  bool exists(Symbol key) => $(key).evaluate().isNotEmpty;

  /// 轮询 [condition]，超时返回 false。[condition] 抛出的错误会立即结束等待。
  Future<bool> poll(
    bool Function() condition, {
    required Duration timeout,
  }) async {
    final watch = Stopwatch()..start();
    while (!condition()) {
      if (watch.elapsed >= timeout) return false;
      await $.pump(_pollInterval);
    }
    return true;
  }
}
