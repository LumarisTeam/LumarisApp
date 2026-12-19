import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/action_executor.dart';
import 'package:ios_club_app/features/actions/action_host.dart';
import 'package:ios_club_app/features/actions/action_settings.dart';
import 'package:ios_club_app/features/actions/app_action.dart';
import 'package:ios_club_app/features/actions/school_actions.dart';
import 'package:ios_club_app/features/education/models/link_model.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/ui/pages/setting_page/action_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends UserStore {
  @override
  UserState build() => const UserState();
  void login(String account) {
    state = UserState(
      isLogin: true,
      userData: UserData(studentId: account, cookie: ''),
    );
  }
}

void main() {
  for (final afterLogin in [false, true]) {
    testWidgets(
      'should_wait_for_tool_refresh_when_${afterLogin ? 'login_completes' : 'cache_matches'}',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await PrefsService.init();
        const link = LinkModel(
          key: 'library',
          name: 'Library',
          url: 'https://example.org/old',
          index: 0,
        );
        const category = CategoryModel(
          key: 'tools',
          name: 'Tools',
          icon: '',
          index: 0,
          links: [link],
        );
        await PrefsService.instance.setString(
          PrefsKeys.actionTools('XAUAT'),
          jsonEncode([category]),
        );
        final refreshed = Completer<List<CategoryModel>>();
        final user = _User();
        final router = GoRouter(
          routes: [
            for (final path in [AppRoutes.home, AppRoutes.login])
              GoRoute(path: path, builder: (_, _) => Text(path)),
          ],
        );
        final container = ProviderContainer(
          overrides: [
            appRouterProvider.overrideWithValue(router),
            userStoreProvider.overrideWith(() => user),
            schoolLinksProvider.overrideWith((ref) async {
              if (!ref.watch(userStoreProvider).isLogin) return [category];
              return refreshed.future;
            }),
          ],
        );
        addTearDown(container.dispose);
        addTearDown(router.dispose);
        container.read(userStoreProvider);
        if (!afterLogin) user.login('demo');
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        final id = schoolActionId('XAUAT', link.key);
        final cached = container.read(actionsProvider)[id]!;
        await container
            .read(actionSettingsProvider.notifier)
            .save(
              container.read(actionSettingsProvider).authorize(cached, true),
            );
        const launcher = MethodChannel('plugins.flutter.io/url_launcher');
        final messenger = tester.binding.defaultBinaryMessenger;
        final calls = <MethodCall>[];
        messenger.setMockMethodCallHandler(launcher, (call) async {
          calls.add(call);
          return true;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
        final result = container
            .read(actionExecutorProvider)
            .run(id, ActionSource.external);
        await tester.pumpAndSettle();
        if (afterLogin) {
          expect(find.text(AppRoutes.login), findsOneWidget);
          user.login('demo');
          router.pop(true);
          await tester.pumpAndSettle();
        }
        expect(calls, isEmpty);
        refreshed.complete(
          afterLogin
              ? []
              : [
                  category.copyWith(
                    links: [link.copyWith(url: 'https://example.org/new')],
                  ),
                ],
        );
        await tester.pumpAndSettle();
        expect(
          await result,
          afterLogin ? ActionResult.unavailable : ActionResult.denied,
        );
        expect(calls, isEmpty);
      },
    );
  }

  testWidgets(
    'should_open_a_branch_from_a_detail_without_duplicating_the_shell',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await PrefsService.init();
      final root = GlobalKey<NavigatorState>();
      final router = GoRouter(
        navigatorKey: root,
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => shell,
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.home,
                    builder: (_, _) => const Text('首页'),
                    routes: [
                      GoRoute(
                        parentNavigatorKey: root,
                        path: 'detail',
                        builder: (_, _) => const Text('快捷设置'),
                      ),
                    ],
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.schoolBus,
                    builder: (_, _) => const Text('校车'),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      final user = _User();
      final container = ProviderContainer(
        overrides: [
          userStoreProvider.overrideWith(() => user),
          appRouterProvider.overrideWithValue(router),
          actionsProvider.overrideWithValue({
            for (final action in builtInActions) action.id: action,
          }),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(router.dispose);
      container.read(userStoreProvider);
      user.login('demo');
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      final executor = container.read(actionExecutorProvider);
      for (final source in [
        ActionSource.control,
        ActionSource.external,
        ActionSource.launcher,
      ]) {
        router.push<void>('/detail');
        await tester.pumpAndSettle();
        expect(find.text('快捷设置'), findsOneWidget);
        final request = executor.run('bus', source);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('校车'), findsOneWidget);
        expect(await executor.run('bus', source), ActionResult.active);
        router.pop();
        await tester.pumpAndSettle();
        expect(await request, ActionResult.opened);
        expect(find.text('首页'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'should_keep_home_controls_when_android_entries_are_unavailable',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await PrefsService.init();
      Future<void> display(ActionSection section) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              actionsProvider.overrideWithValue({
                for (final action in builtInActions.where(
                  (item) => item.id == 'payment',
                ))
                  action.id: action,
              }),
            ],
            child: MaterialApp(
              locale: const Locale('zh'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: ActionPage(section: section, id: 'payment'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final ios = defaultTargetPlatform == TargetPlatform.iOS;
        expect(find.text('应用长按菜单'), ios ? findsOneWidget : findsNothing);
        expect(find.text('控制中心磁贴'), findsNothing);
        expect(find.text('允许外部应用调用'), ios ? findsOneWidget : findsNothing);
        expect(find.text('复制 Android Intent 动作'), findsNothing);
        if (ios && section == ActionSection.detail) {
          expect(find.text('lumaris://action/payment'), findsOneWidget);
        }
      }

      await display(ActionSection.slots);
      expect(find.text('全部功能'), findsOneWidget);
      await display(ActionSection.detail);
      expect(find.text('添加到首页'), findsOneWidget);
    },
    variant: TargetPlatformVariant(const {
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );

  testWidgets('should_recheck_authorization_when_resuming_after_login', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    final user = _User();
    final router = GoRouter(
      routes: [
        for (final route in [
          AppRoutes.home,
          AppRoutes.login,
          AppRoutes.paymentQrCode,
        ])
          GoRoute(path: route, builder: (context, state) => Text(route)),
      ],
    );
    final container = ProviderContainer(
      overrides: [
        userStoreProvider.overrideWith(() => user),
        appRouterProvider.overrideWithValue(router),
        actionsProvider.overrideWithValue({
          for (final action in builtInActions) action.id: action,
        }),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      WidgetsApp.router(color: const Color(0xffeeeeee), routerConfig: router),
    );
    final executor = container.read(actionExecutorProvider);
    const id = 'payment.qrcode';
    final qr = container.read(actionsProvider)[id]!;
    final store = container.read(actionSettingsProvider.notifier);
    const requestData = {'request': 'cold', 'id': id, 'source': 'external'};
    expect(ActionHost.startPayment(container, requestData), isNull);
    Future<ActionResult> request() => executor.run(id, ActionSource.external);
    final cancelled = request();
    await tester.pumpAndSettle();
    expect(find.text(AppRoutes.login), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(await cancelled, ActionResult.cancelled);
    final pending = request();
    await tester.pumpAndSettle();
    user.login('first');
    await store.save(
      container.read(actionSettingsProvider).authorize(qr, true),
    );
    router.pop(true);
    await tester.pumpAndSettle();
    expect(find.text(AppRoutes.paymentQrCode), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(await pending, ActionResult.opened);
    user.login('second');
    expect(ActionHost.startPayment(container, requestData), isNull);
    expect(await request(), ActionResult.denied);
    user.login('first');
    expect(container.read(actionSettingsProvider).allows(qr), isTrue);
    await store.save(
      container.read(actionSettingsProvider).authorize(qr, false),
    );
    expect(await request(), ActionResult.denied);
    expect(
      await executor.run('/Profile/About/Developer', ActionSource.external),
      ActionResult.unavailable,
    );
    await tester.pumpAndSettle();
  });
}
