import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/apis/login_api.dart';
import 'package:ios_club_app/features/education/models/login_mode.dart';
import 'package:ios_club_app/features/education/models/login_response.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/ui/components/school_selector.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LocalSchools extends SchoolListNotifier {
  @override
  Future<List<School>> build() async => School.fallbackList;
}

Finder _key(String name) => find.byKey(ValueKey(name));

McButton _submit(WidgetTester tester) =>
    tester.widget<McButton>(_key('loginSubmit'));

void main() {
  var loginRequests = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PrefsService.init();
    await PrefsService.instance.clear();
    loginRequests = 0;
    LoginApi.setLoginOverrideForTest((_, _) async {
      loginRequests++;
      return LoginResponse(success: false);
    });
  });

  tearDown(() => LoginApi.setLoginOverrideForTest(null));

  Future<void> openLogin(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 1400);
    addTearDown(tester.view.reset);
    AppRouter.go(AppRoutes.login);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [schoolListProvider.overrideWith(_LocalSchools.new)],
        child: MaterialApp.router(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: McThemeData.materialTheme(McColors.light),
          routerConfig: AppRouter.router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('should_disable_login_when_agreement_is_unchecked', (
    tester,
  ) async {
    await openLogin(tester);

    expect(_submit(tester).onPressed, isNull);

    await tester.tap(_key('loginAgreement'));
    await tester.pumpAndSettle();
    expect(_submit(tester).onPressed, isNotNull);

    await tester.tap(_key('loginAgreement'));
    await tester.pumpAndSettle();
    expect(_submit(tester).onPressed, isNull);
  });

  testWidgets('should_show_empty_credentials_when_submitting_blank_form', (
    tester,
  ) async {
    await openLogin(tester);
    await tester.tap(_key('loginAgreement'));
    await tester.pumpAndSettle();

    await tester.tap(_key('loginSubmit'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('用户名和密码不能为空'), findsOneWidget);
    expect(loginRequests, 0);
    expect(_key('loginSubmit'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('should_select_xauat_undergraduate_when_opened_by_guest', (
    tester,
  ) async {
    await openLogin(tester);

    expect(
      tester.widget<SchoolSelector>(_key('loginSchool')).selectedSchool?.code,
      School.defaultCode,
    );
    expect(
      tester
          .widget<McSegmentedControl<LoginMode>>(_key('loginMode'))
          .groupValue,
      LoginMode.undergraduate,
    );
  });
}
