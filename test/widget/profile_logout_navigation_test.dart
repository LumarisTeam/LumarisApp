import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 与真实退出一样先切换登录状态，再慢慢清理本地数据。
class _SlowLogoutStore extends UserStore {
  final cleanup = Completer<void>();

  @override
  UserState build() => const UserState(isLogin: true);

  @override
  Future<void> logout({bool removeKeyCopies = false}) async {
    state = const UserState();
    await cleanup.future;
  }
}

Finder _key(String name) => find.byKey(ValueKey(name));

void main() {
  testWidgets('should_keep_login_page_open_when_logout_cleanup_finishes_late', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 1400);
    addTearDown(tester.view.reset);

    final store = _SlowLogoutStore();
    AppRouter.go(AppRoutes.profile);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userStoreProvider.overrideWith(() => store)],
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

    await tester.tap(_key('profileSignedIn'));
    await tester.pumpAndSettle();
    expect(_key('logoutDialog'), findsOneWidget);
    await tester.tap(find.text('退出登录').last);
    await tester.pumpAndSettle();
    expect(_key('profileGuest'), findsOneWidget);

    await tester.tap(_key('profileGuest'));
    await tester.pumpAndSettle();
    expect(_key('loginSubmit'), findsOneWidget);

    store.cleanup.complete();
    await tester.pumpAndSettle();
    expect(_key('loginSubmit'), findsOneWidget);
  });
}
