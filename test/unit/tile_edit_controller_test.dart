import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/models/tile_configuration.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/school_actions.dart';
import 'package:ios_club_app/features/education/models/link_model.dart';
import 'package:ios_club_app/features/system/tile_service.dart';
import 'package:ios_club_app/state/tile_edit_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    await PrefsService.instance.clear();
    container = ProviderContainer(
      overrides: [
        tileConfigurationReaderProvider.overrideWithValue(
          () async => TileConfigurationList.defaultConfig(),
        ),
        tileConfigurationWriterProvider.overrideWithValue((config) async {}),
        availableTilesReaderProvider.overrideWithValue(
          () => const ['电费', '校车', '饭卡'],
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> waitForLoad() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  TileEditNotifier controller() =>
      container.read(tileEditControllerProvider.notifier);

  group('TileEditController', () {
    test(
      'should_migrate_previous_defaults_once_when_school_tools_arrive',
      () async {
        var links = <CategoryModel>[];
        final seat = schoolActionId('XAUAT', 'library');
        final academic = schoolActionId('XAUAT', 'edu');
        var saved = TileConfigurationList.defaultConfig();
        saved = saved.copyWith(
          configurations: [
            ...saved.configurations,
            TileConfiguration(id: seat, order: 3, isVisible: true),
            TileConfiguration(id: academic, order: 4, isVisible: true),
            const TileConfiguration(
              id: 'payment.qrcode',
              order: 5,
              isVisible: true,
            ),
          ],
        );
        final scope = ProviderContainer(
          overrides: [
            schoolLinksProvider.overrideWith((ref) async => links),
            tileConfigurationReaderProvider.overrideWithValue(
              () async => saved,
            ),
            tileConfigurationWriterProvider.overrideWithValue(
              (value) async => saved = value,
            ),
          ],
        );
        addTearDown(scope.dispose);
        final store = scope.read(tileEditControllerProvider.notifier);
        await waitForLoad();
        expect(store.visibleTiles, hasLength(6));
        links = const [
          CategoryModel(
            key: 'campus',
            name: '校园',
            icon: '',
            index: 0,
            links: [
              LinkModel(
                key: 'library',
                name: '预约',
                url: 'https://libspace.xauat.edu.cn/h5/',
                index: 0,
              ),
              LinkModel(
                key: 'edu',
                name: '教务',
                url: 'https://swjw.xauat.edu.cn/student/login',
                index: 1,
              ),
            ],
          ),
        ];
        await scope.refresh(schoolLinksProvider.future);
        expect(store.visibleTiles.map((tile) => tile.id), [
          '饭卡',
          '校车',
          '电费',
          'tools',
          'map',
          seat,
        ]);
        await store.toggleVisibility(seat);
        await scope.refresh(schoolLinksProvider.future);
        await store.reload();
        expect(store.isTileVisible(seat), isFalse);
        expect(store.visibleTiles, hasLength(5));
      },
    );

    for (final editing in [false, true]) {
      test(
        editing
            ? 'should_apply_late_reservation_only_after_leaving_edit_mode'
            : 'should_append_reservation_when_directory_arrives_after_five_defaults',
        () async {
          var links = <CategoryModel>[];
          final scope = ProviderContainer(
            overrides: [schoolLinksProvider.overrideWith((ref) async => links)],
          );
          addTearDown(scope.dispose);
          final store = scope.read(tileEditControllerProvider.notifier);
          await waitForLoad();
          expect(store.visibleTiles, hasLength(5));
          if (editing) await store.toggleEditMode();
          links = const [
            CategoryModel(
              key: 'campus',
              name: '校园',
              icon: '',
              index: 0,
              links: [
                LinkModel(
                  key: 'seat',
                  name: '图书馆座位预约',
                  url: 'https://libspace.xauat.edu.cn/h5/',
                  index: 0,
                ),
              ],
            ),
          ];
          await scope.refresh(schoolLinksProvider.future);
          await scope.refresh(schoolLinksProvider.future);
          if (editing) {
            expect(store.visibleTiles, hasLength(5));
            await store.toggleEditMode();
          }
          expect(store.visibleTiles.map((tile) => tile.id), [
            '饭卡',
            '校车',
            '电费',
            'tools',
            'map',
            schoolActionId('XAUAT', 'seat'),
          ]);
        },
      );
    }

    test(
      'should_keep_migrated_tiles_when_hiding_payment_from_detail',
      () async {
        final scope = ProviderContainer();
        addTearDown(scope.dispose);
        final store = scope.read(tileEditControllerProvider.notifier);
        await store.reload();
        await TileService.removeTile('饭卡');
        await store.reload();
        expect(store.visibleTiles.map((tile) => tile.id), [
          '校车',
          '电费',
          'tools',
          'map',
        ]);
      },
    );

    test('should_initialize_with_default_configuration', () async {
      final store = controller();
      await waitForLoad();
      final state = container.read(tileEditControllerProvider);

      expect(state.isEditMode, false);
      expect(state.config.configurations.length, 5);
      expect(state.isLoading, false);
      expect(store.visibleTiles.map((tile) => tile.id), [
        '饭卡',
        '校车',
        '电费',
        'tools',
        'map',
      ]);
    });

    test('should_toggle_edit_mode_on_and_off', () async {
      final store = controller();
      await waitForLoad();

      expect(container.read(tileEditControllerProvider).isEditMode, false);

      await store.toggleEditMode();
      expect(container.read(tileEditControllerProvider).isEditMode, true);

      await store.toggleEditMode();
      expect(container.read(tileEditControllerProvider).isEditMode, false);
    });

    test('should_reorder_tiles_correctly', () async {
      final store = controller();
      await waitForLoad();

      final initialOrder = store.visibleTiles.map((t) => t.id).toList();
      expect(initialOrder[0], '饭卡');

      await store.reorderTile('饭卡', 0, 2);

      final newOrder = store.visibleTiles.map((t) => t.id).toList();
      expect(newOrder[0], '校车');
      expect(newOrder[2], '饭卡');
    });

    test('should_toggle_tile_visibility', () async {
      final store = controller();
      await waitForLoad();

      expect(store.visibleTiles.length, 5);
      expect(store.isTileVisible('电费'), true);

      await store.toggleVisibility('电费');

      expect(store.visibleTiles.length, 4);
      expect(store.isTileVisible('电费'), false);
    });

    test('should_force_exit_edit_mode_and_save', () async {
      final store = controller();
      await waitForLoad();

      await store.toggleEditMode();
      expect(container.read(tileEditControllerProvider).isEditMode, true);

      await store.forceExitEditMode();
      expect(container.read(tileEditControllerProvider).isEditMode, false);
    });

    test('should_reload_configuration_from_storage', () async {
      final store = controller();
      await waitForLoad();

      final initialCount = container
          .read(tileEditControllerProvider)
          .config
          .configurations
          .length;

      await store.reload();

      expect(
        container.read(tileEditControllerProvider).config.configurations.length,
        initialCount,
      );
    });

    test('should_get_visible_tiles_list', () async {
      final store = controller();
      await waitForLoad();

      final visible = store.visibleTiles;

      expect(visible.length, 5);
      expect(visible.every((t) => t.isVisible), true);
    });

    test('should_get_all_tiles_list', () async {
      final store = controller();
      await waitForLoad();

      final all = store.allTiles;

      expect(all.length, 5);
    });

    test('should_check_if_tile_is_visible', () async {
      final store = controller();
      await waitForLoad();

      expect(store.isTileVisible('电费'), true);
      expect(store.isTileVisible('不存在'), false);
    });
  });
}
