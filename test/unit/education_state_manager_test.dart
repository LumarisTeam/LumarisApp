import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/basic/services/school_config_cache.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/state/electricity_store.dart';
import 'package:ios_club_app/state/payment_store.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/school_store.dart';
import 'package:ios_club_app/state/tile_edit_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer createContainer({List<Override> overrides = const []}) {
    final container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    return container;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PrefsService.init();
  });

  tearDown(EduHttpClientManager.resetForTest);

  group('EduHttpClientManager', () {
    test(
      'should initialize with default school url when settings is missing',
      () {
        EduHttpClientManager.initialize();
        expect(
          EduHttpClientManager.instance.baseUrl,
          School.fallbackList.first.website,
        );
      },
    );

    test(
      'should update school config and reinitialize back to settings value',
      () async {
        final container = createContainer();
        final settings = container.read(settingsStoreProvider.notifier);
        expect(settings.schoolId, School.defaultCode);

        final manager = EduHttpClientManager.initialize(
          school: settings.currentSchool,
        );
        final custom = School(
          code: 'xauat',
          name: '自定义',
          website: 'https://custom.edu.example',
          features: [Feature.timetable],
          createdAt: DateTime(2024, 1, 1),
          updatedAt: DateTime(2024, 1, 1),
        );

        manager.updateSchoolConfig(custom);
        expect(EduHttpClientManager.instance.baseUrl, custom.website);

        manager.reinitialize(school: settings.currentSchool);
        expect(
          EduHttpClientManager.instance.baseUrl,
          School.fallbackList.first.website,
        );
      },
    );

    test(
      'selectSchool should update persisted school and education client',
      () async {
        final container = createContainer();
        final settings = container.read(settingsStoreProvider.notifier);
        EduHttpClientManager.initialize(school: settings.currentSchool);
        final selectedSchool = School(
          code: School.defaultCode.toLowerCase(),
          name: '自定义学校配置',
          website: 'https://selected.edu.example',
          features: [Feature.login],
          createdAt: DateTime(2024, 1, 1),
          updatedAt: DateTime(2024, 1, 1),
        );

        await settings.selectSchool(selectedSchool);

        expect(settings.schoolId, School.defaultCode);
        expect(
          PrefsService.instance.getString(PrefsKeys.SCHOOL_ID),
          School.defaultCode,
        );
        expect(EduHttpClientManager.instance.baseUrl, selectedSchool.website);
      },
    );

    test('SchoolStore should restore the cached non-default school', () async {
      final cachedSchool = School(
        code: 'SECOND',
        name: 'Second School',
        website: 'https://second.example',
        features: [Feature.login, Feature.timetable],
        createdAt: DateTime(2024, 1, 1),
        updatedAt: DateTime(2024, 1, 1),
      );
      await PrefsService.instance.setString(
        PrefsKeys.SCHOOL_ID,
        cachedSchool.code,
      );
      await SchoolConfigCache.save(cachedSchool);
      final container = createContainer();

      expect(
        container.read(schoolStoreProvider).school?.code,
        cachedSchool.code,
      );
    });
  });

  group('State Stores', () {
    test('ElectricityStore.toggleTile should update local tile list', () async {
      final touchedTiles = <String>[];
      final container = createContainer(
        overrides: [
          electricityTileAdderProvider.overrideWithValue(
            (tileId) async => touchedTiles.add('add:$tileId'),
          ),
          electricityTileRemoverProvider.overrideWithValue(
            (tileId) async => touchedTiles.add('remove:$tileId'),
          ),
          tileConfigurationReaderProvider.overrideWithValue(
            () async => throw StateError('not needed'),
          ),
        ],
      );
      final store = container.read(electricityStoreProvider.notifier);

      await store.toggleTile('电费', false);
      expect(
        container.read(electricityStoreProvider).tiles,
        isNot(contains('电费')),
      );

      await store.toggleTile('电费', true);
      expect(container.read(electricityStoreProvider).tiles, contains('电费'));
      expect(touchedTiles, ['remove:电费', 'add:电费']);
    });

    test('PaymentStore should ignore async load results after dispose', () async {
      final visibility = Completer<bool>();
      final container = ProviderContainer(
        overrides: [
          tileVisibilityReaderProvider.overrideWithValue(
            (_) => visibility.future,
          ),
          tileConfigurationReaderProvider.overrideWithValue(
            () async => throw StateError('not needed'),
          ),
        ],
      );
      container.read(paymentStoreProvider.notifier);
      container.dispose();

      visibility.complete(true);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
    });

    test('PaymentStore.toggleTileShow should switch local state', () async {
      final touchedTiles = <String>[];
      final container = createContainer(
        overrides: [
          tileAdderProvider.overrideWithValue(
            (tileId) async => touchedTiles.add('add:$tileId'),
          ),
          tileRemoverProvider.overrideWithValue(
            (tileId) async => touchedTiles.add('remove:$tileId'),
          ),
          tileConfigurationReaderProvider.overrideWithValue(
            () async => throw StateError('not needed'),
          ),
        ],
      );
      final store = container.read(paymentStoreProvider.notifier);

      await store.toggleTileShow(false);
      expect(container.read(paymentStoreProvider).isShowTile, isFalse);

      await store.toggleTileShow(true);
      expect(container.read(paymentStoreProvider).isShowTile, isTrue);
      expect(touchedTiles, ['remove:饭卡', 'add:饭卡']);
    });
  });
}
