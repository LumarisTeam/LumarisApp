import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/app_logger.dart';
import '../../routes/router.dart';
import '../../state/payment_store.dart';
import '../../state/school_store.dart';
import '../../state/user_store.dart';
import 'action_settings.dart';
import 'app_action.dart';
import 'school_actions.dart';

final actionsProvider = Provider<Map<String, AppAction>>((ref) {
  final school = ref.watch(schoolStoreProvider).school;
  final code = school?.code ?? '';
  final links =
      ref.watch(schoolLinksProvider).asData?.value ?? cachedSchoolLinks(code);
  final actions =
      [
        ...builtInActions.where((item) => item.supported(school)),
        ...schoolActions(code, links),
      ].indexed.toList()..sort((first, second) {
        final order = second.$2.weight.compareTo(first.$2.weight);
        return order == 0 ? first.$1.compareTo(second.$1) : order;
      });
  return {for (final (_, action) in actions) action.id: action};
});

enum ActionResult {
  opened,
  cancelled,
  denied,
  unavailable,
  failed,
  active,
  browser,
}

final actionExecutorProvider = Provider(ActionExecutor.new);

class ActionExecutor {
  ActionExecutor(this.ref);
  final Ref ref;
  bool _loggingIn = false;

  Future<ActionResult> run(
    String id,
    ActionSource source, {
    void Function()? onNavigated,
  }) async {
    if (_loggingIn) return ActionResult.active;
    try {
      final router = ref.read(appRouterProvider);
      final external = source == ActionSource.external;
      if (external && !ref.read(actionSettingsProvider).external) {
        return ActionResult.denied;
      }
      // 注册表在刷新期间可用缓存展示工具，执行时要等本次目录确认地址。
      final schoolTool = id.startsWith('tool.');
      if (schoolTool) {
        await ref.read(schoolLinksProvider.future);
        if (_loggingIn) return ActionResult.active;
      }
      final requested = ref.read(actionsProvider)[id];
      if (requested == null) return ActionResult.unavailable;
      final settings = ref.read(actionSettingsProvider);
      final verifyAfterLogin =
          requested.access == ActionAccess.sensitive &&
          settings.account == null;
      if (external &&
          (!settings.external ||
              (!verifyAfterLogin && !settings.granted(requested)))) {
        return ActionResult.denied;
      }
      if (requested.login && !ref.read(userStoreProvider).isLogin) {
        _loggingIn = true;
        try {
          if (await router.push<bool>(AppRoutes.login) != true) {
            return ActionResult.cancelled;
          }
          if (schoolTool) await ref.read(schoolLinksProvider.future);
        } finally {
          _loggingIn = false;
        }
      }
      final action = ref.read(actionsProvider)[id];
      if (action == null ||
          (action.login && !ref.read(userStoreProvider).isLogin)) {
        return ActionResult.unavailable;
      }
      if (external && !ref.read(actionSettingsProvider).allows(action)) {
        return ActionResult.denied;
      }
      if (action.target != null) {
        final embedded =
            supportsEmbeddedBrowser(action) &&
            ref.read(actionSettingsProvider).inBrowser(action);
        if (embedded &&
            action.preferBrowser &&
            isSeatReservation(action.target)) {
          if (router.state.uri.path == AppRoutes.reservation) {
            return ActionResult.active;
          }
          if (source == ActionSource.launcher) router.go(AppRoutes.home);
          final closed = router.push<void>(
            AppRoutes.reservation,
            extra: action,
          );
          onNavigated?.call();
          await closed;
          return ActionResult.opened;
        }
        final launched = await launchUrl(
          action.target!,
          mode: embedded
              ? LaunchMode.inAppBrowserView
              : LaunchMode.externalApplication,
        );
        if (!launched) return ActionResult.failed;
        onNavigated?.call();
        return embedded ? ActionResult.browser : ActionResult.opened;
      }
      final tileQr =
          source == ActionSource.home &&
          id == 'payment' &&
          ref.read(paymentStoreProvider).openQrCodeFromTile;
      final route = tileQr
          ? '${AppRoutes.paymentQrCode}?from=tile'
          : action.route!;
      if (source != ActionSource.home &&
          (router.state.uri.path == route ||
              (id == 'payment.qrcode' &&
                  router.state.uri.path == AppRoutes.quickPayment))) {
        return ActionResult.active;
      }
      final fromDetailToBranch =
          source != ActionSource.home &&
          router.routerDelegate.currentConfiguration.matches.lastOrNull
              is! ShellRouteMatch &&
          router.configuration.findMatch(Uri.parse(route)).matches.lastOrNull
              is ShellRouteMatch;
      if (source == ActionSource.launcher || fromDetailToBranch) {
        router.go(AppRoutes.home);
      }
      final closed = router.push<void>(
        route,
        extra: source != ActionSource.home && id == 'payment.qrcode'
            ? source
            : null,
      );
      onNavigated?.call();
      await closed;
      return ActionResult.opened;
    } catch (error, stack) {
      AppLogger.error('快捷功能执行失败', error: error, stackTrace: stack);
      return ActionResult.failed;
    }
  }
}
