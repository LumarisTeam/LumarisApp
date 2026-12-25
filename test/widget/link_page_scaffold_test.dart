import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/action_executor.dart';
import 'package:ios_club_app/features/actions/app_action.dart';
import 'package:ios_club_app/features/actions/school_actions.dart';
import 'package:ios_club_app/features/education/models/link_model.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/l10n/app_localizations_zh.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/ui/components/loading_state_view.dart';
import 'package:ios_club_app/ui/pages/link_page/link_page.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 固定登录态，不读取本地用户数据。
class _FakeUserStore extends UserStore {
  _FakeUserStore(this._isLogin);

  final bool _isLogin;

  @override
  UserState build() => UserState(isLogin: _isLogin);
}

List<CategoryModel> _categories(String linkName) => [
  CategoryModel(
    key: 'category',
    name: 'Tools',
    icon: '',
    index: 0,
    links: [
      LinkModel(
        key: 'tool',
        name: linkName,
        url: 'https://example.org/tool',
        index: 0,
      ),
    ],
  ),
];

void main() {
  final AppLocalizations l10n = AppLocalizationsZh();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
  });

  Future<void> pumpFrames(WidgetTester tester) async {
    for (int i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    required Future<List<CategoryModel>> Function() fetchLinks,
    bool isLogin = true,
    Size size = const Size(390, 844),
    EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userStoreProvider.overrideWith(() => _FakeUserStore(isLogin)),
          schoolLinksProvider.overrideWith((ref) => fetchLinks()),
          actionsProvider.overrideWithValue(<String, AppAction>{}),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          theme: McThemeData.materialTheme(McColors.light),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: MediaQueryData(size: size, padding: padding),
            child: const LinkPage(),
          ),
        ),
      ),
    );
    await pumpFrames(tester);
  }

  testWidgets('should_show_guest_message_without_fetching_when_logged_out', (
    tester,
  ) async {
    int fetchCount = 0;
    await pumpPage(
      tester,
      isLogin: false,
      fetchLinks: () async {
        fetchCount++;
        return _categories('Open tool');
      },
    );

    expect(find.byType(McPageScaffold), findsOneWidget);
    expect(find.byType(McFrostedBar), findsOneWidget);
    expect(find.text(l10n.campusNavigation), findsOneWidget);
    expect(find.text(l10n.guestMode), findsOneWidget);
    expect(find.text(l10n.guestModeSubtitle), findsOneWidget);
    expect(find.byTooltip(l10n.refreshData), findsNothing);
    expect(fetchCount, 0);
  });

  testWidgets('should_reload_links_when_refresh_is_tapped', (tester) async {
    final List<Completer<List<CategoryModel>>> requests = [];
    await pumpPage(
      tester,
      fetchLinks: () {
        final request = Completer<List<CategoryModel>>();
        requests.add(request);
        return request.future;
      },
    );

    expect(requests, hasLength(1));
    expect(find.byType(LoadingStateView), findsOneWidget);
    expect(find.text(l10n.linkLoading), findsOneWidget);

    requests.first.complete(_categories('Old tool'));
    await pumpFrames(tester);
    expect(find.byType(LoadingStateView), findsNothing);
    expect(find.text('Old tool'), findsOneWidget);

    await tester.tap(find.byTooltip(l10n.refreshData));
    await pumpFrames(tester);
    expect(requests, hasLength(2));
    expect(find.byType(LoadingStateView), findsOneWidget);

    requests.last.complete(_categories('New tool'));
    await pumpFrames(tester);
    expect(find.byType(LoadingStateView), findsNothing);
    expect(find.text('Old tool'), findsNothing);
    expect(find.text('New tool'), findsOneWidget);
  });

  testWidgets('should_show_empty_message_when_there_are_no_links', (
    tester,
  ) async {
    await pumpPage(tester, fetchLinks: () async => <CategoryModel>[]);

    expect(find.text(l10n.linkNoData), findsOneWidget);
    expect(find.text(l10n.linkNoDataSubtitle), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
  });

  testWidgets('should_show_error_message_when_links_fail_to_load', (
    tester,
  ) async {
    await pumpPage(
      tester,
      fetchLinks: () async => throw Exception('load failed'),
    );

    expect(find.text(l10n.loadFailed), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
    expect(find.byTooltip(l10n.refreshData), findsOneWidget);
  });

  testWidgets('should_apply_safe_padding_once_when_links_are_shown', (
    tester,
  ) async {
    await pumpPage(tester, fetchLinks: () async => _categories('Open tool'));

    final Finder list = find.byType(ListView);
    expect(list, findsOneWidget);
    expect(
      find.ancestor(of: list, matching: find.byType(SingleChildScrollView)),
      findsNothing,
    );
    // 列表从顶栏下方穿过，并一直延伸到屏幕底边。
    expect(tester.getRect(list), const Rect.fromLTWH(0, 0, 390, 844));
    expect(
      tester.widget<ListView>(list).padding,
      const EdgeInsets.fromLTRB(16, 47 + kToolbarHeight + 12, 16, 34 + 32),
    );
    expect(
      tester.getTopLeft(find.byType(ScoreBuilder)),
      const Offset(16, 47 + kToolbarHeight + 12),
    );
  });

  testWidgets('should_center_list_within_max_width_when_screen_is_wide', (
    tester,
  ) async {
    await pumpPage(
      tester,
      size: const Size(1200, 900),
      padding: EdgeInsets.zero,
      fetchLinks: () async => _categories('Open tool'),
    );

    expect(
      tester.getRect(find.byType(ListView)),
      const Rect.fromLTWH(260, 0, 680, 900),
    );
  });

  testWidgets('should_avoid_side_insets_when_screen_is_landscape', (
    tester,
  ) async {
    await pumpPage(
      tester,
      size: const Size(700, 390),
      padding: const EdgeInsets.fromLTRB(47, 0, 47, 21),
      fetchLinks: () async => _categories('Open tool'),
    );

    expect(
      tester.getRect(find.byType(ListView)),
      const Rect.fromLTWH(47, 0, 606, 390),
    );
  });

  testWidgets('should_launch_url_when_link_is_tapped', (tester) async {
    const MethodChannel channel = MethodChannel(
      'plugins.flutter.io/url_launcher',
    );
    final List<MethodCall> calls = [];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await pumpPage(tester, fetchLinks: () async => _categories('Open tool'));
    await tester.tap(find.text('Open tool'));
    await pumpFrames(tester);

    expect(
      calls.where(
        (call) =>
            call.method == 'launch' &&
            (call.arguments as Map)['url'] == 'https://example.org/tool',
      ),
      hasLength(1),
    );
  });
}
