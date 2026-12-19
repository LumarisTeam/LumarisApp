import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/action_channel.dart';
import 'package:ios_club_app/features/actions/action_executor.dart';
import 'package:ios_club_app/features/actions/action_host.dart';
import 'package:ios_club_app/features/actions/action_settings.dart';
import 'package:ios_club_app/features/actions/app_action.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/user_store.dart';

class _SignedIn extends UserStore {
  @override
  UserState build() => UserState(
    isLogin: true,
    userData: UserData(studentId: 'demo', cookie: ''),
  );
}

void main() {
  const channel = ActionChannel.channel;
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  late GoRouter router;
  late ProviderContainer container;
  late int backgrounds;
  late int launches;
  late Map<dynamic, dynamic> synced;

  Future<void> mount(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    await PrefsService.instance.clear();
    backgrounds = 0;
    launches = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'sync') synced = call.arguments as Map;
      if (call.method == 'background') {
        backgrounds++;
        return true;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(launcher, (call) async {
      launches++;
      return (call.arguments as Map)['url'] == 'https://example.org/web';
    });
    router = GoRouter(
      routes: [
        for (final path in [
          AppRoutes.home,
          AppRoutes.schoolBus,
          AppRoutes.payment,
        ])
          GoRoute(
            path: path,
            builder: (_, _) => Scaffold(body: Text(path)),
          ),
      ],
    );
    container = ProviderContainer(
      overrides: [
        appRouterProvider.overrideWithValue(router),
        userStoreProvider.overrideWith(_SignedIn.new),
        actionsProvider.overrideWithValue({
          for (final action in builtInActions) action.id: action,
          for (final id in ['web', 'failed'])
            id: AppAction(
              id,
              (_) => id,
              Icons.link,
              null,
              target: Uri.parse('https://example.org/$id'),
              preferBrowser: true,
            ),
        }),
      ],
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(launcher, null);
      router.dispose();
      container.dispose();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
          builder: (_, child) => ActionHost(child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String id, ActionSource source) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        MethodCall('open', {'id': id, 'source': source.name}),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  Future<void> resume(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  testWidgets('should_stay_in_app_when_closing_an_ios_shortcut', (
    tester,
  ) async {
    await mount(tester);
    await open(tester, 'bus', ActionSource.external);
    expect(router.state.uri.path, AppRoutes.schoolBus);
    router.pop();
    await tester.pumpAndSettle();
    await resume(tester);
    expect(backgrounds, 0);
    expect(router.state.uri.path, AppRoutes.home);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('should_update_ios_catalog_when_icons_or_access_change', (
    tester,
  ) async {
    await mount(tester);
    expect(synced['menuOrder'], ['payment.qrcode', 'schedule', 'bus', 'map']);
    expect(synced['choices'], contains('bus'));
    expect(synced['choices'], isNot(contains('payment.qrcode')));
    final store = container.read(actionSettingsProvider.notifier);
    await store.save(
      container.read(actionSettingsProvider).changed('icon:bus', '🚍'),
    );
    await tester.pumpAndSettle();
    expect(synced['icons']['bus'], '🚍');
    await store.save(
      container.read(actionSettingsProvider).changed('external', false),
    );
    await tester.pumpAndSettle();
    expect(synced['choices'], isEmpty);
    expect(synced['menu'], contains('bus'));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  for (final source in ActionSource.values) {
    testWidgets('should_handle_browser_return_once_when_from_${source.name}', (
      tester,
    ) async {
      await mount(tester);
      if (source == ActionSource.home) {
        final result = await container
            .read(actionExecutorProvider)
            .run('web', source);
        expect(result, ActionResult.browser);
      } else {
        await open(tester, 'web', source);
      }
      expect(launches, 1);
      expect(backgrounds, 0);
      final expected =
          source == ActionSource.external || source == ActionSource.control
          ? 1
          : 0;
      await resume(tester);
      expect(backgrounds, expected);
      await resume(tester);
      expect(backgrounds, expected);
    });
  }

  testWidgets('should_clear_browser_return_when_new_route_takes_over', (
    tester,
  ) async {
    await mount(tester);
    await open(tester, 'web', ActionSource.external);
    await open(tester, 'payment', ActionSource.launcher);
    await resume(tester);
    expect(find.text(AppRoutes.payment), findsOneWidget);
    expect(backgrounds, 0);
  });

  for (final id in ['payment.qrcode', 'unknown', 'failed', 'bus']) {
    testWidgets('should_keep_bus_return_when_next_request_is_$id', (
      tester,
    ) async {
      await mount(tester);
      await open(tester, 'bus', ActionSource.control);
      await open(tester, id, ActionSource.external);
      expect(find.text(AppRoutes.schoolBus), findsOneWidget);
      expect(launches, id == 'failed' ? 1 : 0);
      expect(backgrounds, 0);
      router.pop();
      await tester.pumpAndSettle();
      expect(backgrounds, 1);
    });
  }

  testWidgets('should_replace_bus_return_when_launcher_opens_payment', (
    tester,
  ) async {
    await mount(tester);
    await open(tester, 'bus', ActionSource.control);
    await open(tester, 'payment', ActionSource.launcher);
    expect(find.text(AppRoutes.payment), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(backgrounds, 0);
  });
}
