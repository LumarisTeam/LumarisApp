import 'package:luamris_ui/luamris_ui.dart';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, CupertinoSearchTextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/map_notifier.dart';
import 'package:ios_club_app/state/map_state.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/ui/pages/campus_map_page/campus_map_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 已登录用户，避免地图页落到游客占位分支。
class _LoggedInUserStore extends UserStore {
  @override
  UserState build() => const UserState(isLogin: true);
}

/// 地图数据与定位在组件测试里没有真实来源，直接给空状态即可。
class _FakeMapNotifier extends MapNotifier {
  @override
  MapState build() => const MapState();

  void addLocation() {
    state = state.copyWith(
      campusPOIs: const [
        CampusPOI(
          name: '1号公寓',
          description: '',
          position: LatLng(34.240691, 108.966147),
        ),
      ],
    );
  }

  @override
  Future<void> checkLocationPermission({
    bool openSettingsOnFailure = false,
  }) async {}

  @override
  Future<void> refreshLocation() async {}

  @override
  Future<void> fetchCampusPOIs() async {}
}

class _PollingMapNotifier extends _FakeMapNotifier {
  static int refreshCount = 0;

  @override
  Future<void> refreshLocation() async {
    refreshCount++;
    state = state.copyWith(currentLocation: LatLng(34.25, 108.98));
  }
}

Future<void> _pumpApp(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userStoreProvider.overrideWith(_LoggedInUserStore.new),
        mapNotifierProvider.overrideWith(_FakeMapNotifier.new),
      ],
      child: MaterialApp.router(
        routerConfig: AppRouter.router,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _openCampusMap(WidgetTester tester) async {
  AppRouter.push(AppRoutes.campusMap);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('should_update_location_without_moving_map_when_polling', (
    tester,
  ) async {
    _PollingMapNotifier.refreshCount = 0;
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        userStoreProvider.overrideWith(_LoggedInUserStore.new),
        mapNotifierProvider.overrideWith(_PollingMapNotifier.new),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const CampusMapPage(),
        ),
      ),
    );
    await tester.pump();
    final controller = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    final center = controller.camera.center;
    await tester.pump(const Duration(milliseconds: 1499));
    expect(_PollingMapNotifier.refreshCount, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(_PollingMapNotifier.refreshCount, 1);
    expect(
      container.read(mapNotifierProvider).currentLocation,
      const LatLng(34.25, 108.98),
    );
    expect(controller.camera.center, center);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(_PollingMapNotifier.refreshCount, 1);
  });

  late Directory hiveDir;

  setUpAll(() async {
    // 首页会读取课表缓存，测试里用临时目录初始化 Hive 代替 path_provider。
    hiveDir = await Directory.systemTemp.createTemp('campus_map_test_');
    Hive.init(hiveDir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    AppRouter.go(AppRoutes.home);
  });

  testWidgets('should_show_back_button_when_map_opened_in_wide_tablet_layout', (
    tester,
  ) async {
    await _pumpApp(tester, const Size(1200, 800));
    await _openCampusMap(tester);

    expect(find.byType(CampusMapPage), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.arrow_left), findsOneWidget);

    final back = find.byIcon(CupertinoIcons.arrow_left);
    final backPosition = tester.getCenter(back);
    final search = find.byType(McSearchField);
    final sidebarPosition = tester.getTopLeft(search);
    final l10n = AppLocalizations.of(tester.element(back));
    await tester.tap(find.byTooltip(l10n.collapseSidebar));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.getTopLeft(search).dx, lessThan(sidebarPosition.dx));
    expect(tester.getCenter(back), backPosition);
    await tester.tap(find.byTooltip(l10n.expandSidebar));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.getTopLeft(search), sidebarPosition);
    expect(tester.getCenter(back), backPosition);

    await tester.tap(back);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(CampusMapPage), findsNothing);
  });

  testWidgets(
    'should_show_back_button_in_narrow_tablet_layout_inside_top_panel',
    (tester) async {
      // 窗口宽度按平板处理，但扣除 NavigationRail 后地图区不足 700，
      // 会走窄屏布局（顶部搜索面板）。
      await _pumpApp(tester, const Size(700, 900));
      await _openCampusMap(tester);

      expect(find.byType(CampusMapPage), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.arrow_left), findsOneWidget);

      await tester.tap(find.byIcon(CupertinoIcons.arrow_left));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(CampusMapPage), findsNothing);
    },
  );

  Future<void> pumpPhoneMap(WidgetTester tester) async {
    // 直接渲染地图页，避免首页/个人中心在小屏测试尺寸下的既有布局溢出干扰。
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userStoreProvider.overrideWith(_LoggedInUserStore.new),
          mapNotifierProvider.overrideWith(_FakeMapNotifier.new),
        ],
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const CampusMapPage(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('should_keep_search_below_island_when_top_insets_change', (tester) async {
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 20, bottom: 34);
    await pumpPhoneMap(tester);
    final search = find.byType(CupertinoSearchTextField);
    expect(tester.getTopLeft(search).dy, greaterThanOrEqualTo(59));

    tester.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
    await tester.pump();
    expect(tester.getTopLeft(search).dy, closeTo(74, 1));

    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 20);
    await tester.pump();
    expect(tester.getTopLeft(search).dy, closeTo(32, 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('should_update_map_query_when_typing_and_clearing_search', (
    tester,
  ) async {
    await pumpPhoneMap(tester);
    tester.view.physicalSize = const Size(320, 700);
    await tester.pump();
    final search = find.byType(CupertinoSearchTextField);
    expect(
      tester.widget<CupertinoSearchTextField>(search).backgroundColor,
      Colors.transparent,
    );
    expect(tester.getSize(search).width, greaterThan(250));
    expect(tester.takeException(), isNull);
    final container = ProviderScope.containerOf(
      tester.element(search),
      listen: false,
    );
    await tester.enterText(search, '公寓');
    await tester.pump();
    expect(container.read(mapNotifierProvider).searchQuery, '公寓');
    await tester.enterText(search, '');
    await tester.pump();
    expect(container.read(mapNotifierProvider).searchQuery, isEmpty);
  });

  testWidgets('should_expand_luui_bottom_sheet_when_tapping_campus_location', (
    tester,
  ) async {
    await pumpPhoneMap(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CampusMapPage)),
      listen: false,
    );
    (container.read(mapNotifierProvider.notifier) as _FakeMapNotifier)
        .addLocation();
    await tester.pump();
    await tester.tap(find.text('1号公寓').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final coordinates = find.text('34.240691, 108.966147');
    expect(coordinates, findsOneWidget);
    final content = find.ancestor(
      of: coordinates,
      matching: find.byType(SingleChildScrollView),
    );
    final top = tester.getRect(content).topCenter;
    expect(top.dy, greaterThan(450));
    await tester.dragFrom(top - const Offset(0, 10), const Offset(0, -210));
    await tester.pumpAndSettle();
    expect(tester.getRect(content).topCenter.dy, lessThan(top.dy - 100));
    await tester.tapAt(const Offset(20, 40));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(coordinates, findsNothing);
    expect(find.byType(FlutterMap), findsOneWidget);
  });

  testWidgets('should_not_show_back_button_on_phone_layout', (tester) async {
    await pumpPhoneMap(tester);
    expect(find.byType(CampusMapPage), findsOneWidget);
    // 手机端继续依赖系统返回手势，地图内不额外增加返回键。
    expect(find.byIcon(CupertinoIcons.arrow_left), findsNothing);
  });
}
