import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoButton;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/apis/login_api.dart';
import 'package:ios_club_app/features/education/models/login_response.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/education_refresh_service.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/ui/pages/login_page/login_page.dart';

class _LocalSchools extends SchoolListNotifier {
  @override
  Future<List<School>> build() async => School.fallbackList;
}

/// 跳过真实的缓存清理（Hive 的文件读写无法在 fakeAsync 中完成）。
class _SettingsStore extends SettingsStore {
  @override
  Future<void> prepareSchoolForLogin(School school) async {}
}

final _success = LoginResponse(
  success: true,
  studentId: '2026001',
  cookie: 'test-cookie',
);

Future<ProviderContainer> _submitLogin(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(500, 1400);
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      schoolListProvider.overrideWith(_LocalSchools.new),
      settingsStoreProvider.overrideWith(_SettingsStore.new),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: McThemeData.materialTheme(McColors.light),
        home: const LoginPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();

  final fields = find.byType(EditableText);
  await tester.enterText(fields.at(0), 'student');
  await tester.enterText(fields.at(1), 'secret-password');

  // 勾选协议后登录按钮才可用。
  await tester.tap(find.byType(McCheckbox).first);
  await tester.pump();
  await tester.tap(find.byType(CupertinoButton).last);
  await tester.pump();
  return container;
}

Future<String?> _savedPassword() =>
    SecureStorageService.instance.read(key: PrefsKeys.PASSWORD);

String? get _session => PrefsService.instance.getString(PrefsKeys.USER_DATA);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PrefsService.init();
    await PrefsService.instance.clear();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    EducationRefreshService.resetForTest();
    EduHttpClientManager.resetForTest();
    // 登录后的数据刷新请求一直没有响应。
    EduHttpClientManager.instance.dio.interceptors.insert(
      0,
      InterceptorsWrapper(onRequest: (_, _) {}),
    );
  });

  tearDown(() {
    LoginApi.setLoginOverrideForTest(null);
    EduHttpClientManager.resetForTest();
  });

  testWidgets('should_save_credentials_when_refresh_after_login_hangs', (
    tester,
  ) async {
    LoginApi.setLoginOverrideForTest((_, _) async => _success);

    final container = await _submitLogin(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(_session, contains('2026001'));
    expect(await _savedPassword(), 'secret-password');
    expect(container.read(userStoreProvider).isLogin, isTrue);

    // 刷新超时后结束加载，仍保持登录。
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('student'), findsOneWidget);
    expect(container.read(userStoreProvider).isLogin, isTrue);
    expect(await _savedPassword(), 'secret-password');
  });

  testWidgets('should_discard_late_response_when_login_times_out', (
    tester,
  ) async {
    final response = Completer<LoginResponse>();
    LoginApi.setLoginOverrideForTest((_, _) => response.future);

    final container = await _submitLogin(tester);
    await tester.pump(const Duration(seconds: 21));
    final l10n = await AppLocalizations.delegate.load(const Locale('zh'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(l10n.loginTimeoutEdu), findsOneWidget);

    response.complete(_success);
    await tester.pump(const Duration(seconds: 1));

    expect(_session, isNull);
    expect(PrefsService.instance.getInt(PrefsKeys.LOGIN_MODE), isNull);
    expect(await _savedPassword(), isNull);
    expect(container.read(userStoreProvider).isLogin, isFalse);
    expect(find.text(l10n.loginFailed), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('should_finish_login_when_page_is_closed_midway', (tester) async {
    final response = Completer<LoginResponse>();
    LoginApi.setLoginOverrideForTest((_, _) => response.future);

    final container = await _submitLogin(tester);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SizedBox.shrink(),
      ),
    );
    response.complete(_success);
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(_session, contains('2026001'));
    expect(await _savedPassword(), 'secret-password');
    expect(container.read(userStoreProvider).isLogin, isTrue);
    await tester.pump(const Duration(seconds: 30));
  });
}
