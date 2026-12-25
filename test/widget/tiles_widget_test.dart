import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoContextMenuAction;
import 'package:flutter/foundation.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/models/tile_configuration.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/action_settings.dart';
import 'package:ios_club_app/features/actions/app_action.dart';
import 'package:ios_club_app/features/education/models/bus_model.dart';
import 'package:ios_club_app/state/bus_tile_store.dart';
import 'package:ios_club_app/ui/components/tiles/editable_tile_wrapper.dart';
import 'package:ios_club_app/ui/components/tiles/campus_service_tile.dart';
import 'package:ios_club_app/features/education/models/payment_model.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/electricity_store.dart';
import 'package:ios_club_app/state/payment_store.dart';
import 'package:ios_club_app/state/tile_edit_notifier.dart';
import 'package:ios_club_app/ui/pages/home_page/tiles_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<Override> _overrides({TileConfigurationList? layout}) => [
  tileConfigurationReaderProvider.overrideWithValue(
    () async => layout ?? TileConfigurationList.defaultConfig(),
  ),
  tileConfigurationWriterProvider.overrideWithValue((config) async {}),
  availableTilesReaderProvider.overrideWithValue(
    () => const ['电费', '校车', '饭卡'],
  ),
  electricityReaderProvider.overrideWithValue(() async => 23.5),
  electricityWeeklyReaderProvider.overrideWithValue(() async => []),
  electricityTileVisibilityReaderProvider.overrideWithValue((_) async => true),
  studentIsLoginReaderProvider.overrideWithValue(() => true),
  busFetcherProvider.overrideWithValue(
    () async => BusModel(records: [], total: 0),
  ),
  paymentStudentIdReaderProvider.overrideWithValue(() async => 'student-1'),
  paymentPasswordReaderProvider.overrideWithValue(() async => null),
  paymentDataFetcherProvider.overrideWithValue(
    (_, _) async => const PaymentData([], 20),
  ),
  tileVisibilityReaderProvider.overrideWithValue((_) async => true),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'username': 'student-1'});
    await PrefsService.init();
    await PrefsService.instance.clear();
  });

  Future<ProviderContainer> showGrid(
    WidgetTester tester,
    Map<String, ActionSize> sizes, {
    Locale locale = const Locale('zh'),
  }) async {
    final tiles = <TileConfiguration>[];
    final container = ProviderContainer(
      overrides: _overrides(
        layout: TileConfigurationList(
          configurations: tiles,
          lastModified: DateTime.now(),
        ),
      ),
    );
    addTearDown(container.dispose);
    var settings = container.read(actionSettingsProvider);
    for (final entry in sizes.entries) {
      final action = builtInActions.firstWhere(
        (action) => action.id == entry.key,
      );
      tiles.add(
        TileConfiguration(
          id: action.tileId,
          order: tiles.length,
          isVisible: true,
        ),
      );
      settings = settings.changed('size:${entry.key}', entry.value.name);
    }
    await container.read(actionSettingsProvider.notifier).save(settings);
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: SizedBox(
              width: 392,
              child: SingleChildScrollView(child: TilesWidget()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    return container;
  }

  testWidgets('should_render_empty_classroom_when_added_to_home_shortcuts', (
    tester,
  ) async {
    final container = await showGrid(tester, {
      'emptyClassroom': ActionSize.small,
    });
    expect(find.text('空教室查询'), findsOneWidget);
    expect(find.byType(McContextMenu), findsOneWidget);
    expect(
      container
          .read(tileEditControllerProvider.notifier)
          .isTileVisible('emptyClassroom'),
      isTrue,
    );
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'should_show_context_actions_when_home_tile_is_held_on_${platform.name}',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final container = await showGrid(tester, {'map': ActionSize.small});

        final gesture = await tester.startGesture(
          tester.getCenter(find.text('校园地图')),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await gesture.up();
        await tester.pumpAndSettle();

        final actions = tester
            .widgetList<CupertinoContextMenuAction>(
              find.byType(CupertinoContextMenuAction),
            )
            .map((action) => (action.child as Text).data)
            .toList();
        expect(actions, contains('快捷功能'));
        expect(actions.contains('添加到桌面'), platform == TargetPlatform.android);
        expect(tester.takeException(), isNull);

        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.byType(CupertinoContextMenuAction), findsNothing);

        container.read(tileEditControllerProvider.notifier).toggleEditMode();
        await tester.pump();
        expect(find.byType(McContextMenu), findsNothing);
        expect(find.byType(LongPressDraggable<String>), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  for (final cancel in [false, true]) {
    testWidgets(
      'should_pause_timeout_when_resizing_and_resume_after_${cancel ? "cancel" : "release"}',
      (tester) async {
        final container = await showGrid(tester, {'bus': ActionSize.row});
        final controller = container.read(tileEditControllerProvider.notifier);
        controller.toggleEditMode();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(seconds: 29));
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('resize:bus'))),
        );
        await gesture.moveBy(const Offset(-94, 0));
        await tester.pump(const Duration(seconds: 35));
        expect(container.read(tileEditControllerProvider).isEditMode, isTrue);
        if (cancel) {
          await gesture.cancel();
        } else {
          await gesture.up();
        }
        await tester.pump();
        final bus = builtInActions.firstWhere((action) => action.id == 'bus');
        expect(
          container.read(actionSettingsProvider).size(bus),
          cancel ? ActionSize.row : ActionSize.small,
        );
        await tester.pump(const Duration(seconds: 29));
        expect(container.read(tileEditControllerProvider).isEditMode, isTrue);
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        expect(container.read(tileEditControllerProvider).isEditMode, isFalse);
      },
    );
  }

  testWidgets('should_fit_data_card_when_width_is_narrow_during_resize', (
    tester,
  ) async {
    for (final width in [60.0, 80.0, 100.0, 136.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                height: 60,
                child: CampusServiceTile(
                  title: '余额',
                  icon: Icons.credit_card,
                  accentColor: Colors.blue,
                  content: '20.00',
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('should_keep_medium_card_height_when_entering_edit_mode', (
    tester,
  ) async {
    await showGrid(tester, {'bus': ActionSize.row});
    final card = find.byType(CampusServiceTile);
    final normal = tester.getSize(card);
    await tester.tap(find.bySemanticsLabel('编辑'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.getSize(card), normal);
  });

  testWidgets('should_show_custom_icons_on_data_cards_and_restore_defaults', (
    tester,
  ) async {
    final container = await showGrid(tester, {
      'payment': ActionSize.square,
      'bus': ActionSize.row,
      'electricity': ActionSize.row,
    });
    final initial = container.read(actionSettingsProvider);
    final settings = container.read(actionSettingsProvider.notifier);
    await settings.save(
      initial
          .changed('icon:payment', '💰')
          .changed('icon:bus', '🚍')
          .changed('icon:electricity', '⚡'),
    );
    await tester.pump();
    for (final icon in ['💰', '🚍', '⚡']) {
      expect(find.text(icon), findsOneWidget);
    }
    await settings.save(initial);
    await tester.pump();
    expect(find.text('🚍'), findsNothing);
    expect(find.byType(CampusServiceTile), findsNWidgets(3));
  });

  testWidgets('should_show_map_without_truncation_on_english_small_cards', (
    tester,
  ) async {
    await showGrid(tester, {
      'map': ActionSize.small,
    }, locale: const Locale('en'));
    expect(find.text('Map'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Map')).semanticsLabel, 'Campus Map');
  });

  testWidgets('should_show_short_names_only_on_compact_cards_or_overflow', (
    tester,
  ) async {
    final container = await showGrid(tester, {
      'tools': ActionSize.small,
      'map': ActionSize.small,
    });
    expect(find.text('工具箱'), findsOneWidget);
    expect(find.text('校园地图'), findsOneWidget);
    await container
        .read(actionSettingsProvider.notifier)
        .save(
          container.read(actionSettingsProvider).changed('size:tools', 'row'),
        );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('校园工具箱'), findsOneWidget);
  });

  testWidgets(
    'should_fill_empty_top_right_when_dragging_square_past_wide_card',
    (tester) async {
      final container = await showGrid(tester, {
        'payment': ActionSize.square,
        'electricity': ActionSize.wide,
        'bus': ActionSize.square,
      });
      await tester.tap(find.bySemanticsLabel('编辑'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final first = tester.getRect(find.byKey(const ValueKey('payment')));
      final target = first.center + Offset(first.width + 16, 0);
      final bus = find.byKey(const ValueKey('bus'));
      final drag = await tester.startGesture(
        tester.getTopLeft(bus) + const Offset(70, 50),
      );
      await tester.pump(const Duration(milliseconds: 650));
      await drag.moveTo(target);
      await tester.pump();
      await drag.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.getCenter(bus), target);
      expect(
        container
            .read(tileEditControllerProvider.notifier)
            .visibleTiles
            .map((tile) => tile.id),
        ['饭卡', '校车', '电费'],
      );
    },
  );

  for (final cancel in [false, true]) {
    testWidgets(
      'should_keep_bus_resize_when_payment_pointer_${cancel ? 'cancels' : 'lifts'}_first',
      (tester) async {
        final container = await showGrid(tester, {
          'payment': ActionSize.square,
          'bus': ActionSize.row,
        });
        await tester.tap(find.bySemanticsLabel('编辑'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        Future<TestGesture> hold(String id) => tester.startGesture(
          tester.getCenter(find.byKey(ValueKey('resize:$id'))),
        );
        ActionSize savedSize(String id) => container
            .read(actionSettingsProvider)
            .size(builtInActions.firstWhere((action) => action.id == id));

        final payment = await hold('payment');
        final bus = await hold('bus');
        await bus.moveBy(const Offset(-94, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        if (cancel) {
          await payment.moveBy(const Offset(-94, -94));
          await payment.cancel();
        } else {
          await payment.up();
        }
        await tester.pump();
        expect(savedSize('payment'), ActionSize.square);
        expect(savedSize('bus'), ActionSize.row);

        await bus.up();
        await tester.pump();
        expect(savedSize('payment'), ActionSize.square);
        expect(savedSize('bus'), ActionSize.small);
      },
    );
  }

  testWidgets('should_save_supported_size_when_dragging_a_tile_handle', (
    tester,
  ) async {
    final container = ProviderContainer(overrides: _overrides());
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: SingleChildScrollView(child: TilesWidget()),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    container.read(tileEditControllerProvider.notifier).toggleEditMode();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final wrapper = find.byType(EditableTileWrapper).first;
    final action = tester.widget<EditableTileWrapper>(wrapper).action!;
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.square,
    );
    final handle = find.byKey(ValueKey('resize:${action.id}'));
    await tester.tap(handle);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text(ActionSize.square.label), findsNothing);
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.square,
    );
    final cancelled = await tester.startGesture(tester.getCenter(handle));
    await cancelled.moveBy(const Offset(-132, -132));
    await tester.pump(const Duration(milliseconds: 200));
    await cancelled.cancel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.square,
    );
    final drag = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 800));
    for (var step = 0; step < 12; step++) {
      await drag.moveBy(const Offset(-11, -11));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.square,
    );
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.small,
    );
    await tester.drag(handle, const Offset(132, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(actionSettingsProvider).size(action), ActionSize.row);
    await tester.drag(handle, const Offset(0, 132));
    await tester.pump();
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.square,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('should_render_tiles_widget_and_enter_edit_mode', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(),
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: TilesWidget()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('快捷功能'), findsOneWidget);
    expect(find.bySemanticsLabel('编辑'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('编辑'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('完成'), findsOneWidget);
  });
}
