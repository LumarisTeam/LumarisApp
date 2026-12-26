import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/models/login_mode.dart';
import 'package:ios_club_app/state/auth_state_notifier.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/ui/components/school_selector.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:patrol/patrol.dart';

import 'support/app_driver.dart';
import 'support/e2e_config.dart';
import 'support/stage_report.dart';

/// 登录、课表和退出共用一次真实登录，因此只能放在同一个 patrolTest 中：
/// clearPackageData 会在各个 patrolTest 之间清除登录状态。
void main() {
  patrolTest('P0-03 P0-04 should_refresh_and_sign_out_when_logged_in', (
    $,
  ) async {
    expect(E2eConfig.missing, isEmpty, reason: '缺少在线用例参数');

    final app = AppDriver($);
    final report = StageReport($.log);
    await app.launch(requirePrompt: false);
    final container = app.container;
    final relogin = _ReloginMonitor(container, $.log);

    try {
      final loggedIn = await report.run('P0-03 登录', () async {
        await _login(app, container);
        relogin.check();
      });
      if (loggedIn) {
        // 课表失败不影响继续验证退出，最后统一报告。
        await report.run(
          'P0-04 课表读取',
          () => _refreshSchedule(app, container, relogin),
        );
        await report.run('P0-03 退出', () => _logout(app, container));
      }
    } finally {
      relogin.close();
      await _signOutIfNeeded(container, $.log);
    }
    report.throwIfFailed();
  });
}

Future<void> _login(AppDriver app, ProviderContainer container) async {
  final $ = app.$;
  await app.openLoginAsGuest();

  final school = app.widget<SchoolSelector>(#loginSchool).selectedSchool;
  check(
    school?.code.toUpperCase() == E2eConfig.school.toUpperCase() &&
        school?.code.toUpperCase() == School.defaultCode,
    '学校配置：所选学校不是 XAUAT',
  );
  check(school?.website == E2eConfig.website, '学校配置：服务地址与已核对的地址不一致');
  check(
    app.widget<McSegmentedControl<LoginMode>>(#loginMode).groupValue ==
        LoginMode.undergraduate,
    '学校配置：当前不是本科生模式',
  );

  await $.enterText(
    $(#loginUsername),
    E2eConfig.username,
    settlePolicy: SettlePolicy.noSettle,
    enablePatrolLog: false,
  );
  await $.enterText(
    $(#loginPassword),
    E2eConfig.secret,
    settlePolicy: SettlePolicy.noSettle,
    enablePatrolLog: false,
  );
  // 填写有误时不提交，避免消耗真实账号的登录次数。
  check(
    app.inputText(#loginUsername) == E2eConfig.username &&
        app.inputText(#loginPassword) == E2eConfig.secret,
    '填写表单：输入框内容与参数不一致',
  );
  await $(#loginAgreement).scrollTo().tap(settlePolicy: SettlePolicy.noSettle);
  await app.waitForRouteTransition();

  // 只提交一次。登录上限 20 秒，之后的数据刷新上限 10 秒。
  await app.submitLogin();
  var submitted = false;
  final finished = await app.poll(() {
    final formVisible = app.exists(#loginSubmit);
    submitted |= !formVisible;
    final loggedIn = container.read(userStoreProvider).isLogin;
    // 加载后表单重新出现且仍未登录，说明这次登录已经失败。登录成功时，
    // 表单也会在页面退场动画中短暂重现，不能只看表单。
    if (submitted && formVisible && !loggedIn) {
      throw StageFailure('教务认证：${_loginError(app)}');
    }
    return loggedIn && $(#profileSignedIn).visible;
  }, timeout: const Duration(seconds: 40));
  check(finished, '教务认证：40 秒内没有完成登录');
  await app.waitForRouteTransition();

  final user = container.read(userStoreProvider);
  check(user.isLogin, '会话存储：登录页已关闭，但没有登录状态');
  check(user.userData?.studentId.isNotEmpty ?? false, '会话存储：缺少 studentId');
  // 只比较布尔值，避免账号进入步骤日志或失败信息。
  check(
    app.widget<Text>(#profileAccountTitle).data == E2eConfig.username,
    '会话存储：个人页显示的账号与输入不一致',
  );
  for (final key in _credentialKeys) {
    check(await _credentialExists(key), '会话存储：安全存储中缺少凭据');
  }
}

Future<void> _refreshSchedule(
  AppDriver app,
  ProviderContainer container,
  _ReloginMonitor relogin,
) async {
  await app.openTab(app.l10n.schedule);
  await app.$(#scheduleRefresh).waitUntilVisible();
  await app.$(#scheduleRefresh).tap(settlePolicy: SettlePolicy.noSettle);

  final finished = await app.poll(() {
    relogin.check();
    final state = container.read(scheduleStoreProvider);
    return !state.isLoading && state.lastRefresh != null;
  }, timeout: const Duration(seconds: 40));
  check(finished, '数据刷新：40 秒内没有完成');

  final result = container.read(scheduleStoreProvider).lastRefresh!;
  check(result.error == null, '数据刷新：${result.error?.name}');
  check(result.courseCount > 0, '数据刷新：服务器返回的课程数为 0');
}

Future<void> _logout(AppDriver app, ProviderContainer container) async {
  final $ = app.$;
  await app.openProfile();
  await $(#profileSignedIn).waitUntilVisible();
  await $(#profileSignedIn).tap(settlePolicy: SettlePolicy.noSettle);
  // 内容的中心点可能落在两行之间的空隙，不能用 waitUntilVisible 判断。
  await $(#logoutDialog).waitUntilExists();
  await app.waitForRouteTransition();
  check(
    !$.tester.widget<McCheckbox>(find.byType(McCheckbox)).value,
    '退出：默认勾选了移除密钥副本',
  );
  await $(app.l10n.logout).last.tap(settlePolicy: SettlePolicy.noSettle);

  await $(#profileGuest).waitUntilVisible();
  check(!container.read(userStoreProvider).isLogin, '退出：仍是登录状态');
  for (final key in _credentialKeys) {
    var exists = true;
    for (var attempt = 0; exists && attempt < 100; attempt++) {
      exists = await _credentialExists(key);
      if (exists) await $.pump(const Duration(milliseconds: 100));
    }
    check(!exists, '退出：安全存储中的凭据没有删除');
  }

  await app.openLoginAsGuest();
  // 退出清理可能还在进行，确认登录页不会被迟到的跳转关掉。
  await $.pump(const Duration(seconds: 2));
  check(app.exists(#loginSubmit), '退出：重新打开的登录页被关闭');
}

/// 尽力退出。异常单独记录，不覆盖用例原本的失败原因。
Future<void> _signOutIfNeeded(
  ProviderContainer container,
  void Function(String) log,
) async {
  try {
    if (container.read(userStoreProvider).isLogin) {
      await container.read(userStoreProvider.notifier).logout();
    }
  } catch (error) {
    log('清理：退出失败（${error.runtimeType}）');
  }
}

const _credentialKeys = [PrefsKeys.USERNAME, PrefsKeys.PASSWORD];

Future<bool> _credentialExists(String key) async {
  final result = await SecureStorageService.instance.inspectReadOnly(key: key);
  check(!result.keychainReadFailed, '会话存储：安全存储不可用');
  return result.keychainExists;
}

/// 根据屏幕上的提示识别失败类型。提示约 3 秒后消失，未识别时返回通用说明。
String _loginError(AppDriver app) {
  final l10n = app.l10n;
  final known = {
    l10n.loginFailed: '账号或密码错误',
    l10n.loginPasswordExpired: '密码已过期',
    l10n.apiMfaRequired: '需要二次认证',
    l10n.tooManyRequests: '请求过于频繁',
    l10n.loginTimeoutEdu: '登录超时',
    l10n.networkError: '网络错误',
    l10n.serverError: '服务器错误',
  };
  for (final MapEntry(key: message, value: reason) in known.entries) {
    if (find.text(message).evaluate().isNotEmpty) return reason;
  }
  return '登录失败，未识别的提示';
}

/// 应用会用保存的密码自动重新登录。记录它，失败时立即停止后续操作。
class _ReloginMonitor {
  _ReloginMonitor(ProviderContainer container, void Function(String) log) {
    _subscription = container.listen(authStateNotifierProvider, (_, next) {
      if (next.authState == AuthState.relogging) log('应用正在自动重新登录');
      if (next.authState == AuthState.relogFailed) _failed = true;
    });
  }

  late final ProviderSubscription<AuthStateView> _subscription;
  bool _failed = false;

  void check() {
    if (_failed) throw const StageFailure('教务认证：自动重新登录失败');
  }

  void close() => _subscription.close();
}
