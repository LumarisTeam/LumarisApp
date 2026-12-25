import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:ios_club_app/core/services/hive_manager.dart';
import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/error_logger.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_app_info.dart';
import 'package:ios_club_app/features/developer/services/developer_collector.dart';
import 'package:ios_club_app/features/developer/services/developer_credentials.dart';
import 'package:ios_club_app/features/developer/services/developer_redactor.dart';
import 'package:ios_club_app/features/developer/services/developer_state_observer.dart';
import 'package:ios_club_app/features/developer/sources/business_sources.dart';
import 'package:ios_club_app/features/developer/sources/developer_source_utils.dart';
import 'package:ios_club_app/features/developer/sources/developer_sources.dart';
import 'package:ios_club_app/features/developer/sources/log_sources.dart';
import 'package:ios_club_app/features/developer/sources/overview_sources.dart';
import 'package:ios_club_app/features/developer/sources/runtime_sources.dart';
import 'package:ios_club_app/features/developer/sources/session_sources.dart';
import 'package:ios_club_app/features/developer/sources/storage_sources.dart';
import 'package:ios_club_app/features/developer/sources/system_sources.dart';
import 'package:ios_club_app/features/education/models/login_mode.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/login_mode_service.dart';
import 'package:ios_club_app/features/system/notifications/notification_service.dart';
import 'package:ios_club_app/features/system/widget_service.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _appInfo = DeveloperAppInfo(
  appName: '光序',
  version: '1.2.3',
  buildNumber: '45',
  platform: 'test',
);

const _expectedSourceIds = <String>{
  'overview.app_info',
  'business.user_profile',
  'business.courses',
  'business.courses_legacy',
  'business.ignore_courses',
  'business.custom_courses',
  'business.guest_courses',
  'business.warehouse_import',
  'business.semester',
  'business.time_info',
  'business.schedule_time',
  'business.scores',
  'business.scores_legacy',
  'business.exams',
  'business.info',
  'business.program',
  'business.bus',
  'business.electricity',
  'business.payment',
  'business.map',
  'business.electricity_prefs',
  'runtime.stores',
  'runtime.static_caches',
  'runtime.warehouse_repo',
  'storage.prefs',
  'storage.hive_boxes',
  'storage.request_cache',
  'session.auth',
  'session.credentials',
  'system.notifications',
  'system.widget',
  'system.school_config',
  'system.warehouse_files',
  'system.files',
  'logs.error_log',
};

class _FakeCredentialReader extends DeveloperCredentialReader {
  _FakeCredentialReader(this.handler);

  final Future<DeveloperCredentialStatus> Function(DeveloperCredentialSpec spec)
  handler;

  @override
  Future<DeveloperCredentialStatus> inspect(DeveloperCredentialSpec spec) {
    return handler(spec);
  }
}

class _ThrowingSource extends DeveloperDataSource {
  _ThrowingSource(this.descriptor);

  @override
  final DeveloperSourceDescriptor descriptor;

  @override
  Future<DeveloperRawSourceResult> collect(DeveloperCollectionContext context) {
    throw StateError('synthetic failure');
  }
}

Future<void> _resetPrefs() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  await PrefsService.init();
  await PrefsService.instance.clear();
  EduHttpClientManager.resetForTest();
  DeveloperProviderObservation.instance.clear();
  NotificationService.instance.isInit = false;
}

DeveloperDataSource _source(List<DeveloperDataSource> sources, String id) {
  return sources.firstWhere((source) => source.descriptor.id == id);
}

DeveloperCollectionContext _context() {
  EduHttpClientManager.initialize(school: School.fallbackList.first);
  return DeveloperCollectionContext.capture();
}

void main() {
  late Directory tempRoot;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempRoot = await Directory.systemTemp.createTemp('developer_sources_test_');
    Hive.init('${tempRoot.path}/hive');
  });

  tearDownAll(() async {
    await Hive.close();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  setUp(() async {
    await _resetPrefs();
    for (final name in <String>[
      HiveManager.courseBoxName,
      HiveManager.scoreBoxName,
      HiveManager.requestCacheBoxName,
    ]) {
      if (Hive.isBoxOpen(name)) {
        await Hive.box(name).close();
      }
      if (await Hive.boxExists(name)) {
        await Hive.deleteBoxFromDisk(name);
      }
    }
    final hiveRoot = Directory('${tempRoot.path}/hive');
    if (await hiveRoot.exists()) {
      for (final entity in hiveRoot.listSync()) {
        if (entity is File) {
          try {
            entity.deleteSync();
          } catch (_) {}
        }
      }
    }
  });

  tearDown(() async {
    NotificationService.instance.isInit = false;
    for (final name in <String>[
      HiveManager.courseBoxName,
      HiveManager.scoreBoxName,
      HiveManager.requestCacheBoxName,
    ]) {
      if (Hive.isBoxOpen(name)) {
        await Hive.box(name).close();
      }
    }
    await PrefsService.instance.clear();
    EduHttpClientManager.resetForTest();
    DeveloperProviderObservation.instance.clear();
  });

  group('source registry', () {
    test('should_register_all_expected_sources_with_unique_ids', () async {
      final docsDir = Directory('${tempRoot.path}/reg_docs')..createSync();
      final supportDir = Directory('${tempRoot.path}/reg_support')
        ..createSync();
      final tmpDir = Directory('${tempRoot.path}/reg_tmp')..createSync();
      final sources = buildDefaultDeveloperSources(
        appInfoLoader: () async => _appInfo,
        credentialReader: _FakeCredentialReader(
          (spec) async => DeveloperCredentialStatus(
            spec: spec,
            configured: false,
            sources: const <String>[],
          ),
        ),
        documentsDirectoryResolver: () async => docsDir,
        supportDirectoryResolver: () async => supportDir,
        tempDirectoryResolver: () async => tmpDir,
        widgetDataKeysLoader: () async => const <String>[],
        logPreviewLoader: ({int maxBytes = 32768}) async =>
            const ErrorLogPreview(
              path: 'synthetic/app_errors.log',
              exists: false,
              sizeBytes: 0,
              readBytes: 0,
              truncated: false,
              content: null,
            ),
      );
      final ids = sources.map((source) => source.descriptor.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids.toSet(), _expectedSourceIds);
      expect(
        sources.map((source) => source.descriptor.section).toSet(),
        DeveloperSection.values.toSet(),
      );
      for (final source in sources) {
        expect(source.descriptor.titleKey, isNotEmpty);
        expect(source.descriptor.location, isNotEmpty);
        expect(source.descriptor.readApi, isNotEmpty);
        expect(source.descriptor.sideEffectNotes, isNotEmpty);
      }
    });

    test('should_reject_duplicate_source_ids', () {
      expect(
        () => buildDefaultDeveloperSources(
          appInfoLoader: () async => _appInfo,
          credentialReader: _FakeCredentialReader(
            (spec) async => DeveloperCredentialStatus(
              spec: spec,
              configured: false,
              sources: const <String>[],
            ),
          ),
          documentsDirectoryResolver: () async =>
              Directory('${tempRoot.path}/dup_docs'),
          supportDirectoryResolver: () async =>
              Directory('${tempRoot.path}/dup_support'),
          tempDirectoryResolver: () async =>
              Directory('${tempRoot.path}/dup_tmp'),
          widgetDataKeysLoader: () async => const <String>[],
          extraSources: <DeveloperDataSource>[
            _ThrowingSource(
              buildOverviewSources(
                appInfoLoader: () async => _appInfo,
              ).first.descriptor,
            ),
          ],
        ),
        throwsStateError,
      );
    });
  });

  group('overview sources', () {
    test('should_collect_app_info_and_runtime_summary_read_only', () async {
      await PrefsService.instance.setString(PrefsKeys.LOCALE_CODE, 'zh');
      await PrefsService.instance.setString(PrefsKeys.THEME_MODE, 'dark');
      await PrefsService.instance.setString(PrefsKeys.THEME_COLOR, 'purple');
      await PrefsService.instance.setString(PrefsKeys.FONT_FAMILY, 'system');
      await PrefsService.instance.setString(PrefsKeys.USER_DATA, '{}');
      await PrefsService.instance.setString(
        PrefsKeys.SCHOOL_DATA,
        jsonEncode(School.fallbackList.first.toJson()),
      );
      final context = _context();
      final source = buildOverviewSources(
        appInfoLoader: () async => _appInfo,
      ).single;
      final result = await source.collect(context);
      expect(result.status, DeveloperReadStatus.success);
      final app = result.entries.firstWhere((e) => e.id == 'app_info');
      expect(app.rawValue, <String, Object?>{
        'name': '光序',
        'version': '1.2.3',
        'buildNumber': '45',
        'platform': 'test',
      });
      final runtime = result.entries.firstWhere(
        (e) => e.id == 'runtime_summary',
      );
      final summary = runtime.rawValue! as Map<String, Object?>;
      expect(summary['sessionEpoch'], context.epoch);
      expect(summary['loginMode'], context.loginMode);
      expect(summary['schoolName'], School.fallbackList.first.name);
      expect(summary['hasUserData'], isTrue);
      expect(summary['hasSavedSchool'], isTrue);
      expect(summary['hasSavedTimetable'], isFalse);
      expect(summary['localeCode'], 'zh');
      expect(summary['themeMode'], 'dark');
      expect(summary['themeColor'], 'purple');
      expect(summary['fontFamily'], 'system');
    });

    test('should_isolate_app_info_loader_failure', () async {
      final context = _context();
      final result = await buildOverviewSources(
        appInfoLoader: () async => throw StateError('synthetic'),
      ).single.collect(context);
      final app = result.entries.firstWhere((e) => e.id == 'app_info');
      expect(app.status, DeveloperReadStatus.failed);
      expect(app.rawValue, isNull);
      expect(app.errorMessage, contains('StateError'));
      expect(
        result.entries.firstWhere((e) => e.id == 'runtime_summary').status,
        DeveloperReadStatus.success,
      );
      expect(result.status, DeveloperReadStatus.success);
    });

    test('should_mark_app_info_failed_when_loader_reports_error', () async {
      final context = _context();
      final result = await buildOverviewSources(
        appInfoLoader: () async =>
            const DeveloperAppInfo(platform: 'test', error: 'PackageInfoError'),
      ).single.collect(context);
      final app = result.entries.firstWhere((e) => e.id == 'app_info');
      expect(app.status, DeveloperReadStatus.failed);
      expect(app.errorMessage, 'PackageInfoError');
      expect(app.rawValue, isA<Map<String, Object?>>());
    });
  });

  group('storage sources', () {
    test('should_mask_credentials_fallback_and_unknown_prefs', () async {
      await PrefsService.instance.setString(PrefsKeys.THEME_MODE, 'dark');
      await PrefsService.instance.setBool(PrefsKeys.IS_REMIND, true);
      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{
          'studentId': 'S-PREF',
          'cookie': 'synthetic-cookie',
        }),
      );
      await PrefsService.instance.setString(
        PrefsKeys.USERNAME,
        'synthetic-user',
      );
      await PrefsService.instance.setString(
        PrefsKeys.PASSWORD,
        'synthetic-pass',
      );
      await PrefsService.instance.setString(
        PrefsKeys.PAYMENT_PASSWORD,
        'synthetic-pay-pass',
      );
      await PrefsService.instance.setString(PrefsKeys.PAYMENT_NUM, '123456');
      await PrefsService.instance.setString(
        '${SecureStorageService.macOsFallbackPrefix}password',
        'synthetic-fallback',
      );
      await PrefsService.instance.setString(
        'mystery_unknown_key',
        'mystery-value',
      );
      await PrefsService.instance.setString(
        'request_cache_legacy_key',
        jsonEncode(<String, Object?>{
          'studentId': 'S-LEGACY',
          'secretField': 'legacy-secret',
          'data': 1,
        }),
      );
      await PrefsService.instance.setString('external_navigation_map', 'amap');
      await PrefsService.instance.setBool(PrefsKeys.scoreCalendarLabels, true);
      await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, true);

      final rawSource = buildStorageSources().first;
      final rawResult = await rawSource.collect(_context());
      expect(rawResult.status, DeveloperReadStatus.success);
      final rawEntries = <String, DeveloperRawEntry>{
        for (final entry in rawResult.entries) entry.id: entry,
      };
      expect(
        rawEntries[PrefsKeys.USERNAME]!.sensitivity,
        DeveloperSensitivity.credential,
      );
      expect(
        rawEntries[PrefsKeys.USERNAME]!.rawValue,
        DeveloperRedactor.credentialMask,
      );
      expect(rawEntries[PrefsKeys.USERNAME]!.type, 'credential');
      expect(rawEntries[PrefsKeys.USERNAME]!.meta['valueHidden'], isTrue);
      expect(
        rawEntries[PrefsKeys.PASSWORD]!.rawValue,
        DeveloperRedactor.credentialMask,
      );
      expect(
        rawEntries[PrefsKeys.PAYMENT_PASSWORD]!.rawValue,
        DeveloperRedactor.credentialMask,
      );
      expect(
        rawEntries[PrefsKeys.PAYMENT_NUM]!.rawValue,
        DeveloperRedactor.credentialMask,
      );
      expect(
        rawEntries['${SecureStorageService.macOsFallbackPrefix}password']!
            .rawValue,
        DeveloperRedactor.credentialMask,
      );
      expect(
        rawEntries['mystery_unknown_key']!.rawValue,
        DeveloperRedactor.hiddenMask,
      );
      expect(
        rawEntries['mystery_unknown_key']!.sensitivity,
        DeveloperSensitivity.public,
      );
      expect(rawEntries['mystery_unknown_key']!.meta['unknownKey'], isTrue);
      expect(
        rawEntries[PrefsKeys.USER_DATA]!.sensitivity,
        DeveloperSensitivity.personal,
      );
      expect(rawEntries[PrefsKeys.USER_DATA]!.allowUnknownFields, isFalse);
      expect(rawEntries[PrefsKeys.THEME_MODE]!.allowUnknownFields, isTrue);
      expect(rawEntries[PrefsKeys.THEME_MODE]!.rawValue, 'dark');
      expect(rawEntries[PrefsKeys.IS_REMIND]!.rawValue, true);
      expect(rawEntries[PrefsKeys.scoreCalendarLabels]!.rawValue, true);
      expect(
        rawEntries['request_cache_legacy_key']!.allowUnknownFields,
        isFalse,
      );
      final ids = rawResult.entries.map((entry) => entry.id).toList();
      expect(ids, orderedEquals(List<String>.from(ids)..sort()));

      final collector = DeveloperCollector(sources: buildStorageSources());
      final snapshot = (await collector.collect()).snapshot!;
      final source = snapshot.sourceById('storage.prefs')!;
      final serialized = jsonEncode(
        source.entries.map((e) => e.value).toList(),
      );
      expect(serialized, isNot(contains('synthetic-cookie')));
      expect(serialized, isNot(contains('synthetic-user')));
      expect(serialized, isNot(contains('synthetic-pass')));
      expect(serialized, isNot(contains('synthetic-pay-pass')));
      expect(serialized, isNot(contains('123456')));
      expect(serialized, isNot(contains('mystery-value')));
      expect(serialized, isNot(contains('legacy-secret')));
      expect(serialized, isNot(contains('S-PREF')));
      expect(serialized, isNot(contains('S-LEGACY')));
      final userDataEntry = source.entries.firstWhere(
        (entry) => entry.id == PrefsKeys.USER_DATA,
      );
      expect(userDataEntry.value, isA<String>());
      expect(userDataEntry.revealablePaths, contains('/studentId'));
      final legacyEntry = source.entries.firstWhere(
        (entry) => entry.id == 'request_cache_legacy_key',
      );
      expect(
        jsonEncode(legacyEntry.value),
        contains(DeveloperRedactor.hiddenMask),
      );
    });

    test('should_return_empty_when_prefs_has_no_keys', () async {
      final result = await buildStorageSources().first.collect(_context());
      expect(result.status, DeveloperReadStatus.empty);
      expect(result.entries, isEmpty);
    });

    test('should_not_open_hive_boxes_when_reporting_metadata', () async {
      final sources = buildStorageSources();
      final boxSource = _source(sources, 'storage.hive_boxes');
      final result = await boxSource.collect(_context());
      expect(result.status, DeveloperReadStatus.notLoaded);
      expect(result.entries.length, 3);
      for (final entry in result.entries) {
        expect(entry.status, DeveloperReadStatus.notLoaded);
        expect(entry.errorMessage, contains('not open'));
      }
      expect(Hive.isBoxOpen(HiveManager.courseBoxName), isFalse);
      expect(Hive.isBoxOpen(HiveManager.scoreBoxName), isFalse);
      expect(Hive.isBoxOpen(HiveManager.requestCacheBoxName), isFalse);
    });

    test('should_report_open_hive_box_metadata_without_migrating', () async {
      final courses = await Hive.openBox<dynamic>(HiveManager.courseBoxName);
      await courses.put('all', <String, Object?>{'courseName': '合成课程'});
      final requestBox = await Hive.openBox<dynamic>(
        HiveManager.requestCacheBoxName,
      );
      await requestBox.put('short_key', <String, Object?>{
        'requestUrl': 'https://example.com/Program',
        'data': 1,
      });
      await requestBox.put('key_with_%25_query', <String, Object?>{
        'requestUrl': 'https://example.com/Bus',
        'data': 2,
      });
      await requestBox.put('k' * 81, <String, Object?>{'data': 3});

      final sources = buildStorageSources();
      final result = await _source(
        sources,
        'storage.hive_boxes',
      ).collect(_context());
      expect(result.status, DeveloperReadStatus.success);
      final byId = <String, DeveloperRawEntry>{
        for (final entry in result.entries) entry.id: entry,
      };
      final courseEntry = byId[HiveManager.courseBoxName]!;
      expect(courseEntry.status, DeveloperReadStatus.success);
      final courseMeta = courseEntry.rawValue! as Map<String, Object?>;
      expect(courseMeta['open'], isTrue);
      expect(courseMeta['entryCount'], 1);
      expect(courseMeta['keys'], <Object?>['all']);
      expect(
        byId[HiveManager.scoreBoxName]!.status,
        DeveloperReadStatus.notLoaded,
      );
      final requestMeta =
          byId[HiveManager.requestCacheBoxName]!.rawValue!
              as Map<String, Object?>;
      expect(requestMeta['entryCount'], 3);
      final keys = requestMeta['keys']! as List<Object?>;
      expect(keys, contains('short_key'));
      expect(
        keys.whereType<String>().where(
          (key) => key.startsWith('request_cache_legacy_'),
        ),
        hasLength(2),
      );
      expect(await courses.get('all'), isNotNull);
      expect(requestBox.length, 3);
    });

    test('should_read_request_cache_entries_and_isolate_corrupt', () async {
      final box = await Hive.openBox<dynamic>(HiveManager.requestCacheBoxName);
      await box.put('plain_cache', <String, Object?>{
        'requestUrl': 'https://example.com/Program',
        'expiryTime': 1234,
        'data': <String, Object?>{
          'items': <int>[1, 2],
        },
        'extraField': 'ignored',
      });
      await box.put('corrupt_cache', 'not-a-map');
      await box.put('missing_fields', <String, Object?>{});
      await box.put('key_with_?', <String, Object?>{
        'requestUrl': 'https://example.com/Bus',
        'data': 'bus-data',
      });

      final result = await _source(
        buildStorageSources(),
        'storage.request_cache',
      ).collect(_context());
      expect(result.status, DeveloperReadStatus.success);
      expect(result.entries.length, 4);
      final plain = result.entries.firstWhere((e) => e.name == 'plain_cache');
      expect(plain.rawValue, <String, Object?>{
        'requestUrl': 'https://example.com/Program',
        'expiryTime': 1234,
        'data': <String, Object?>{
          'items': <int>[1, 2],
        },
      });
      final corrupt = result.entries.firstWhere(
        (e) => e.name == 'corrupt_cache',
      );
      expect(corrupt.status, DeveloperReadStatus.failed);
      expect(corrupt.errorMessage, contains('not an object'));
      final legacy = result.entries
          .where((e) => e.name.startsWith('request_cache_legacy_'))
          .toList(growable: false);
      expect(legacy, hasLength(1));
      final weird = legacy.single;
      expect(weird.name, isNot(contains('?')));
      expect(weird.id, startsWith('request_cache_legacy_'));
      expect(weird.name, weird.key);
      expect(weird.rawValue, isA<Map<String, Object?>>());
      expect(box.get('corrupt_cache'), 'not-a-map');
    });

    test('should_report_not_loaded_request_cache_when_box_closed', () async {
      final result = await _source(
        buildStorageSources(),
        'storage.request_cache',
      ).collect(_context());
      expect(result.status, DeveloperReadStatus.notLoaded);
      expect(result.entries, isEmpty);
    });
  });

  group('business sources', () {
    test('should_read_all_pref_business_domains', () async {
      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{
          'studentId': 'S-BIZ',
          'cookie': 'synthetic-cookie',
          'ignoredExtra': 'not-included',
        }),
      );
      await PrefsService.instance.setString(
        PrefsKeys.COURSE_DATA,
        jsonEncode(<Object?>[
          <String, Object?>{'courseName': '合成课程'},
        ]),
      );
      await PrefsService.instance.setString(
        PrefsKeys.IGNORE_DATA,
        jsonEncode(<String, Object?>{'合成课程': true}),
      );
      await PrefsService.instance.setString(
        PrefsKeys.CUSTOM_COURSE_DATA,
        jsonEncode(<Object?>[
          <String, Object?>{'courseName': '自定义课程'},
        ]),
      );
      await PrefsService.instance.setString(
        PrefsKeys.GUEST_COURSE_DATA,
        jsonEncode(<Object?>[
          <String, Object?>{'courseName': '导入课程'},
        ]),
      );
      await PrefsService.instance.setString(
        PrefsKeys.WAREHOUSE_IMPORT_DATA,
        jsonEncode(<String, Object?>{'imported': true}),
      );
      await PrefsService.instance.setString(
        PrefsKeys.SEMESTER_DATA,
        jsonEncode(<String, Object?>{'semester': '2024-2025-1'}),
      );
      await PrefsService.instance.setString(
        PrefsKeys.TIME_DATA,
        jsonEncode(<String, Object?>{'startDate': '2025-01-01'}),
      );
      await PrefsService.instance.setString(
        PrefsKeys.SCHEDULE_TIME_DATA,
        jsonEncode(<Object?>[
          <String, Object?>{
            'campusName': '本部',
            'timeRange': <int>[1],
          },
        ]),
      );
      await PrefsService.instance.setString(
        PrefsKeys.ALL_SCORE_DATA,
        jsonEncode(<Object?>[
          <String, Object?>{'lessonName': '高等数学', 'grade': '90'},
        ]),
      );
      await PrefsService.instance.setInt(PrefsKeys.EXAM_TIME, 1700000000000000);
      await PrefsService.instance.setString(
        PrefsKeys.EXAM_DATA,
        jsonEncode(<String, Object?>{
          'exams': <Object?>[
            <String, Object?>{'location': 'A101'},
          ],
        }),
      );
      await PrefsService.instance.setInt(
        PrefsKeys.INFO_DATA_TIME,
        1700000000000,
      );
      await PrefsService.instance.setString(
        PrefsKeys.INFO_DATA,
        jsonEncode(<Object?>[
          <String, Object?>{'name': '必修', 'credits': 10},
        ]),
      );
      await PrefsService.instance.setString(
        PrefsKeys.ELECTRICITY_URL,
        'https://example.com/electricity?token=synthetic-url-token',
      );
      await PrefsService.instance.setString(
        PrefsKeys.ELECTRICITY_SUBSCRIPTION_EMAIL,
        'synthetic@example.com',
      );

      final sources = buildBusinessSources();
      final context = _context();
      Future<DeveloperRawSourceResult> collect(String id) =>
          _source(sources, id).collect(context);

      final profile = await collect('business.user_profile');
      expect(profile.status, DeveloperReadStatus.success);
      expect(profile.entries.single.rawValue, <String, Object?>{
        'studentId': 'S-BIZ',
        'cookie': 'synthetic-cookie',
      });

      expect(
        (await collect('business.courses_legacy')).status,
        DeveloperReadStatus.success,
      );
      expect(
        (await collect('business.ignore_courses')).status,
        DeveloperReadStatus.success,
      );
      expect(
        (await collect('business.custom_courses')).status,
        DeveloperReadStatus.success,
      );
      expect(
        (await collect('business.guest_courses')).status,
        DeveloperReadStatus.success,
      );
      expect(
        (await collect('business.warehouse_import')).status,
        DeveloperReadStatus.success,
      );
      expect(
        (await collect('business.semester')).status,
        DeveloperReadStatus.success,
      );
      expect(
        (await collect('business.time_info')).status,
        DeveloperReadStatus.success,
      );
      expect(
        (await collect('business.schedule_time')).status,
        DeveloperReadStatus.success,
      );
      expect(
        (await collect('business.scores_legacy')).status,
        DeveloperReadStatus.success,
      );

      final exams = await collect('business.exams');
      expect(exams.status, DeveloperReadStatus.success);
      expect(
        exams.updatedAt,
        DateTime.fromMicrosecondsSinceEpoch(1700000000000000),
      );
      final info = await collect('business.info');
      expect(info.status, DeveloperReadStatus.success);
      expect(
        info.updatedAt,
        DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );

      final electricity = await collect('business.electricity_prefs');
      expect(electricity.status, DeveloperReadStatus.success);
      expect(electricity.entries.length, 2);
      final emailEntry = electricity.entries.firstWhere(
        (entry) => entry.id == 'electricity_subscription_email',
      );
      expect(emailEntry.sensitivity, DeveloperSensitivity.personal);
      final urlEntry = electricity.entries.firstWhere(
        (entry) => entry.id == 'electricity_url',
      );
      expect(urlEntry.rawValue, contains('token=synthetic-url-token'));

      final collector = DeveloperCollector(sources: sources);
      final snapshot = (await collector.collect()).snapshot!;
      final allJson = jsonEncode(
        snapshot.allEntries.map((entry) => entry.value).toList(),
      );
      expect(allJson, isNot(contains('synthetic-cookie')));
      expect(allJson, isNot(contains('S-BIZ')));
      expect(allJson, isNot(contains('synthetic-url-token')));
      expect(allJson, isNot(contains('synthetic@example.com')));
    });

    test(
      'should_isolate_pref_parse_failure_and_report_missing_or_empty',
      () async {
        await PrefsService.instance.setString(PrefsKeys.COURSE_DATA, '{broken');
        await PrefsService.instance.setString(PrefsKeys.CUSTOM_COURSE_DATA, '');
        await PrefsService.instance.setString(
          PrefsKeys.IGNORE_DATA,
          jsonEncode(<Object?>[1, 2]),
        );
        final sources = buildBusinessSources();
        final context = _context();

        final legacy = await _source(
          sources,
          'business.courses_legacy',
        ).collect(context);
        expect(legacy.status, DeveloperReadStatus.failed);
        final failed = legacy.entries.single;
        expect(failed.status, DeveloperReadStatus.failed);
        expect(failed.errorMessage, 'Parse failed: FormatException');
        expect(failed.rawValue, isNull);

        final custom = await _source(
          sources,
          'business.custom_courses',
        ).collect(context);
        expect(custom.status, DeveloperReadStatus.empty);
        expect(custom.entries.single.status, DeveloperReadStatus.empty);
        expect(custom.entries.single.rawValue, '');

        final ignore = await _source(
          sources,
          'business.ignore_courses',
        ).collect(context);
        expect(ignore.status, DeveloperReadStatus.failed);
        expect(ignore.entries.single.errorMessage, contains('FormatException'));

        final guest = await _source(
          sources,
          'business.guest_courses',
        ).collect(context);
        expect(guest.status, DeveloperReadStatus.notFound);
        expect(guest.entries.single.status, DeveloperReadStatus.notFound);

        final missingElectricity = await _source(
          sources,
          'business.electricity_prefs',
        ).collect(context);
        expect(missingElectricity.status, DeveloperReadStatus.notFound);
        expect(missingElectricity.entries.length, 2);
        expect(
          missingElectricity.entries.every(
            (entry) => entry.status == DeveloperReadStatus.notFound,
          ),
          isTrue,
        );
      },
    );

    test(
      'should_read_courses_and_scores_boxes_without_repository_init',
      () async {
        final sources = buildBusinessSources();
        final context = _context();
        expect(
          (await _source(sources, 'business.courses').collect(context)).status,
          DeveloperReadStatus.notLoaded,
        );
        expect(
          (await _source(sources, 'business.scores').collect(context)).status,
          DeveloperReadStatus.notLoaded,
        );

        final courseBox = await Hive.openBox<dynamic>(
          HiveManager.courseBoxName,
        );
        await courseBox.put('all', <String, Object?>{
          'courseName': '合成课程',
          'teachers': <String>['合成教师'],
          'studentId': 'S-HIVE',
        });
        await courseBox.put('list', <Object?>[
          <String, Object?>{'courseName': '列表课程'},
        ]);
        final scoreBox = await Hive.openBox<dynamic>(HiveManager.scoreBoxName);
        await scoreBox.put('scores', <Object?>[
          <String, Object?>{'lessonName': '高等数学', 'grade': '90'},
        ]);

        final courses = await _source(
          sources,
          'business.courses',
        ).collect(context);
        expect(courses.status, DeveloperReadStatus.success);
        expect(courses.entries.length, 2);
        final all = courses.entries.firstWhere((entry) => entry.id == 'all');
        expect(all.type, 'object');
        expect(all.rawValue, isA<Map<String, Object?>>());
        final list = courses.entries.firstWhere((entry) => entry.id == 'list');
        expect(list.type, 'array');

        final scores = await _source(
          sources,
          'business.scores',
        ).collect(context);
        expect(scores.status, DeveloperReadStatus.success);
        expect(scores.entries.single.id, 'scores');
        expect(scores.entries.single.type, 'array');

        final emptyCourseBox = await Hive.openBox<dynamic>(
          HiveManager.courseBoxName,
        );
        await emptyCourseBox.clear();
        expect(
          (await _source(sources, 'business.courses').collect(context)).status,
          DeveloperReadStatus.empty,
        );
        expect(emptyCourseBox.length, 0);
      },
    );

    test('should_isolate_corrupt_cached_request_kinds_and_redact', () async {
      final box = await Hive.openBox<dynamic>(HiveManager.requestCacheBoxName);
      await box.put('program_cache', <String, Object?>{
        'requestUrl': 'https://example.com/Program/Plan?token=secret-token',
        'expiryTime': 1000,
        'data': jsonEncode(<String, Object?>{
          'items': <Object?>[
            <String, Object?>{'id': 1, 'teacher': '合成教师'},
          ],
        }),
      });
      await box.put('bus_cache', <String, Object?>{
        'requestUrl': 'https://example.com/Bus/List',
        'data': <String, Object?>{'buses': <Object?>[]},
      });
      await box.put('electricity_cache', <String, Object?>{
        'requestUrl': 'https://example.com/Electricity/Query',
        'data': '{"balance": 12.5}',
      });
      await box.put('payment_cache', <String, Object?>{
        'requestUrl': 'https://example.com/Payment/Info',
        'data': <String, Object?>{
          'records': <Object?>[
            <String, Object?>{'tranAmt': '1.00'},
          ],
          'balance': 9.9,
        },
      });
      await box.put('map_cache', <String, Object?>{
        'requestUrl': 'https://example.com/Map/POI',
        'data': <Object?>[
          <String, Object?>{
            'name': '图书馆',
            'description': '合成地点',
            'latitude': 34.0,
            'longitude': 108.0,
          },
        ],
      });
      await box.put('other_cache', <String, Object?>{
        'requestUrl': 'https://example.com/v1/Other',
        'data': 1,
      });
      await box.put('malformed_cache', <String, Object?>{
        'requestUrl': '::::',
        'data': 2,
      });
      await box.put('%program_legacy', <String, Object?>{
        'requestUrl': 'https://example.com/Program/Legacy',
        'data': <String, Object?>{'legacy': true},
      });
      await box.put('not_a_map_cache', 'skip-me');

      final sources = buildBusinessSources();
      final context = _context();
      Future<DeveloperRawSourceResult> collect(String id) =>
          _source(sources, id).collect(context);

      final program = await collect('business.program');
      expect(program.status, DeveloperReadStatus.success);
      expect(program.entries.length, 2);
      final normalProgram = program.entries.firstWhere(
        (entry) => entry.name == '/Program/Plan',
      );
      final programValue = normalProgram.rawValue! as Map<String, Object?>;
      final programData = programValue['data']! as Map<String, Object?>;
      expect(programData['items'], isNotNull);
      expect(normalProgram.meta['path'], '/Program/Plan');
      final legacyProgram = program.entries.firstWhere(
        (entry) => entry.name == '/Program/Legacy',
      );
      expect(legacyProgram.id, startsWith('request_cache_legacy_'));

      final bus = await collect('business.bus');
      expect(bus.status, DeveloperReadStatus.success);
      expect(bus.entries.single.name, '/Bus/List');

      final electricity = await collect('business.electricity');
      expect(electricity.status, DeveloperReadStatus.success);
      final electricityData =
          (electricity.entries.single.rawValue!
                  as Map<String, Object?>)['data']!
              as Map<String, Object?>;
      expect(electricityData['balance'], 12.5);

      final payment = await collect('business.payment');
      expect(payment.status, DeveloperReadStatus.success);
      expect(payment.entries.single.name, '/Payment/Info');

      final map = await collect('business.map');
      expect(map.status, DeveloperReadStatus.success);
      expect(map.entries.single.name, '/Map/POI');

      final collector = DeveloperCollector(sources: sources);
      final snapshot = (await collector.collect()).snapshot!;
      final json = jsonEncode(
        snapshot.allEntries.map((entry) => entry.value).toList(),
      );
      expect(json, isNot(contains('secret-token')));
      expect(json, isNot(contains('合成教师')));
      expect(snapshot.sourceById('business.program')!.entries.length, 2);
    });

    test(
      'should_report_empty_when_request_cache_box_open_but_unmatched',
      () async {
        await Hive.openBox<dynamic>(HiveManager.requestCacheBoxName);
        final sources = buildBusinessSources();
        final context = _context();
        for (final id in <String>[
          'business.program',
          'business.bus',
          'business.electricity',
          'business.payment',
          'business.map',
        ]) {
          final result = await _source(sources, id).collect(context);
          expect(result.status, DeveloperReadStatus.empty, reason: id);
          expect(result.entries, isEmpty, reason: id);
        }
      },
    );
  });

  group('runtime sources', () {
    test(
      'should_report_not_loaded_runtime_stores_and_warehouse_registry',
      () async {
        final sources = buildRuntimeSources();
        final context = _context();
        final stores = await _source(
          sources,
          'runtime.stores',
        ).collect(context);
        expect(stores.status, DeveloperReadStatus.notLoaded);
        expect(stores.entries, isEmpty);

        final repo = await _source(
          sources,
          'runtime.warehouse_repo',
        ).collect(context);
        expect(repo.status, DeveloperReadStatus.notLoaded);
        expect(repo.entries, isEmpty);
      },
    );

    test(
      'should_read_observed_stores_without_reading_provider_state',
      () async {
        DeveloperProviderObservation.instance.onProvider(
          userStoreProvider,
          UserState(
            isLogin: true,
            userData: UserData(
              studentId: 'S-OBSERVED',
              cookie: 'synthetic-observed-cookie',
            ),
          ),
        );
        final context = _context();
        final result = await buildRuntimeSources().first.collect(context);
        expect(result.status, DeveloperReadStatus.success);
        final entry = result.entries.single;
        expect(entry.id, 'user');
        expect(entry.updatedAt, isNotNull);
        final raw = entry.rawValue! as Map<String, Object?>;
        expect(raw['store'], 'user');

        final collector = DeveloperCollector(sources: buildRuntimeSources());
        final snapshot = (await collector.collect()).snapshot!;
        final json = jsonEncode(
          snapshot.allEntries.map((e) => e.value).toList(),
        );
        expect(json, isNot(contains('S-OBSERVED')));
        expect(json, isNot(contains('synthetic-observed-cookie')));
      },
    );

    test(
      'should_read_runtime_static_cache_summary_without_side_effects',
      () async {
        final context = _context();
        expect(WidgetService.isInitialized, isFalse);
        final result = await _source(
          buildRuntimeSources(),
          'runtime.static_caches',
        ).collect(context);
        expect(result.status, DeveloperReadStatus.success);
        final byId = <String, DeveloperRawEntry>{
          for (final entry in result.entries) entry.id: entry,
        };
        final timeService =
            byId['time_service']!.rawValue! as Map<String, Object?>;
        expect(timeService.containsKey('tableCount'), isTrue);
        expect(timeService.containsKey('tables'), isTrue);
        final executor =
            byId['task_executor']!.rawValue! as Map<String, Object?>;
        expect(executor.containsKey('dataVersion'), isTrue);
        expect(executor.containsKey('pendingReminder'), isTrue);
        final guards = byId['guards']!.rawValue! as Map<String, Object?>;
        expect(guards['authSessionEpoch'], AuthSessionGuard.epoch);
        expect(guards['loginMode'], LoginMode.undergraduate.name);
        expect(guards['schoolCode'], School.fallbackList.first.code);
        expect(guards['widgetServiceInitialized'], isFalse);
        expect(guards['requestCacheInitialized'], isFalse);
        expect(guards['observedStores'], isEmpty);
        expect(WidgetService.isInitialized, isFalse);
      },
    );
  });

  group('developer source utils', () {
    test('should_read_typed_pref_helpers_without_mutating_prefs', () async {
      await PrefsService.instance.setString('synthetic_string', 'synthetic');
      await PrefsService.instance.setInt('synthetic_int', 7);
      await PrefsService.instance.setBool('synthetic_bool', true);

      expect(prefsReady, isTrue);
      expect(hasPref('synthetic_string'), isTrue);
      expect(hasPref('synthetic_missing'), isFalse);
      expect(rawPref('synthetic_string'), 'synthetic');
      expect(rawPref('synthetic_missing'), isNull);
      expect(prefString('synthetic_string'), 'synthetic');
      expect(prefString('synthetic_missing'), isNull);
      expect(prefInt('synthetic_int'), 7);
      expect(prefInt('synthetic_missing'), isNull);
      expect(prefBool('synthetic_bool'), isTrue);
      expect(prefBool('synthetic_missing'), isNull);

      final nonString = prefJsonEntry(
        id: 'int_pref',
        name: 'Synthetic Int Pref',
        prefKey: 'synthetic_int',
      );
      expect(nonString.rawValue, 7);
      expect(nonString.status, DeveloperReadStatus.success);
    });

    test('should_decode_collections_and_choose_latest_date', () {
      expect(decodeJsonMap(<String, Object?>{'a': 1}), <String, dynamic>{
        'a': 1,
      });
      expect(decodeJsonList(<Object?>[1, 'a']), <dynamic>[1, 'a']);
      expect(() => decodeJsonMap(<Object?>[]), throwsFormatException);
      expect(() => decodeJsonList(<String, Object?>{}), throwsFormatException);

      final earlier = DateTime.utc(2024, 1, 1);
      final later = DateTime.utc(2026, 1, 1);
      expect(maxDate(<DateTime?>[null, later, earlier, null]), later);
      expect(maxDate(<DateTime?>[null, null]), isNull);
      expect(maxDate(const <DateTime?>[]), isNull);
    });
  });

  group('session sources', () {
    test('should_collect_auth_context_and_mask_student_id', () async {
      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{'studentId': 'S-SESSION'}),
      );
      await LoginModeService.save(LoginMode.graduate);
      final context = _context();
      final sources = buildSessionSources(
        credentialReader: _FakeCredentialReader(
          (spec) async => DeveloperCredentialStatus(
            spec: spec,
            configured: false,
            sources: const <String>[],
          ),
        ),
      );
      final auth = await _source(sources, 'session.auth').collect(context);
      expect(auth.status, DeveloperReadStatus.success);
      final raw = auth.entries.single.rawValue! as Map<String, Object?>;
      expect(raw['studentId'], 'S-SESSION');
      expect(raw['hasStudentId'], isTrue);
      expect(raw['schoolKey'], context.schoolKey);
      expect(raw['loginMode'], LoginMode.graduate.name);

      final emptyContext = const DeveloperCollectionContext(
        epoch: 1,
        studentId: '',
        persistedStudentId: '',
        schoolKey: '',
        loginMode: 'undergraduate',
      );
      final emptyAuth = await _source(
        sources,
        'session.auth',
      ).collect(emptyContext);
      final emptyRaw =
          emptyAuth.entries.single.rawValue! as Map<String, Object?>;
      expect(emptyRaw['hasStudentId'], isFalse);
      expect(emptyRaw.containsKey('studentId'), isFalse);

      final collector = DeveloperCollector(sources: sources);
      final snapshot = (await collector.collect()).snapshot!;
      final authEntry = snapshot.sourceById('session.auth')!.entries.single;
      expect(authEntry.value, isA<Map<String, Object?>>());
      final value = authEntry.value! as Map<String, Object?>;
      expect(value['studentId'], DeveloperRedactor.personalMask);
      expect(authEntry.revealablePaths, contains('/studentId'));
      expect(jsonEncode(value), isNot(contains('S-SESSION')));
    });

    test('should_collect_credential_status_without_raw_values', () async {
      final reader = _FakeCredentialReader((spec) async {
        if (spec.id == 'username') {
          throw StateError('synthetic inspect failure');
        }
        return DeveloperCredentialStatus(
          spec: spec,
          configured: spec.id == 'password',
          sources: spec.id == 'password'
              ? const <String>['keychain']
              : const <String>[],
          readFailed: spec.id == 'payment_num',
        );
      });
      final context = _context();
      final sources = buildSessionSources(credentialReader: reader);
      final result = await _source(
        sources,
        'session.credentials',
      ).collect(context);
      expect(result.status, DeveloperReadStatus.success);
      expect(result.entries.length, DeveloperCredentialRegistry.specs.length);
      final byId = <String, DeveloperRawEntry>{
        for (final entry in result.entries) entry.id: entry,
      };
      expect(byId['password']!.status, DeveloperReadStatus.success);
      expect(byId['password']!.credentialKey, 'password');
      expect(byId['password']!.sensitivity, DeveloperSensitivity.credential);
      expect(
        (byId['password']!.rawValue! as Map<String, Object?>)['configured'],
        isTrue,
      );
      expect(byId['session_cookie']!.status, DeveloperReadStatus.notFound);
      expect(byId['payment_num']!.status, DeveloperReadStatus.failed);
      expect(byId['username']!.status, DeveloperReadStatus.failed);
      expect(byId['username']!.errorMessage, contains('StateError'));

      final collector = DeveloperCollector(sources: sources);
      final snapshot = (await collector.collect()).snapshot!;
      final source = snapshot.sourceById('session.credentials')!;
      final json = jsonEncode(source.entries.map((e) => e.value).toList());
      expect(json, contains('"configured":true'));
      expect(json, isNot(contains(DeveloperRedactor.credentialMask)));
    });

    test('should_inspect_and_read_session_cookie_only_from_prefs', () async {
      const reader = DeveloperCredentialReader();
      final spec = DeveloperCredentialRegistry.specs.firstWhere(
        (item) => item.id == 'session_cookie',
      );
      expect((await reader.inspect(spec)).configured, isFalse);
      expect(await reader.readValue('session_cookie'), isNull);
      expect(await reader.readValue('unknown_credential'), isNull);

      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{
          'studentId': 'S1',
          'cookie': 'synthetic-session-cookie',
        }),
      );
      final status = await reader.inspect(spec);
      expect(status.configured, isTrue);
      expect(status.sources, <String>['user_data_prefs']);
      expect(status.toMetadata()['configured'], isTrue);
      expect(
        await reader.readValue('session_cookie'),
        'synthetic-session-cookie',
      );

      await PrefsService.instance.setString(PrefsKeys.USER_DATA, '{bad');
      expect((await reader.inspect(spec)).configured, isFalse);
      expect(await reader.readValue('session_cookie'), isNull);
    });
  });

  group('system sources', () {
    test(
      'should_read_notifications_prefs_and_mark_pending_not_loaded',
      () async {
        await PrefsService.instance.setString(
          PrefsKeys.COURSE_REMINDER_PLAN,
          jsonEncode(<String, Object?>{'enabled': true}),
        );
        await PrefsService.instance.setInt(PrefsKeys.COURSE_REMINDER_SCHEMA, 2);
        await PrefsService.instance.setBool(PrefsKeys.IS_REMIND, true);
        await PrefsService.instance.setString(
          PrefsKeys.NOTIFICATION_TIME,
          '08:00',
        );
        await PrefsService.instance.setBool(PrefsKeys.IS_SHOW_TOMORROW, true);
        await PrefsService.instance.setString(
          PrefsKeys.LAST_REMIND_DATE,
          '2025-01-01',
        );
        final context = _context();
        final sources = buildSystemSources();
        final result = await _source(
          sources,
          'system.notifications',
        ).collect(context);
        expect(result.status, DeveloperReadStatus.success);
        final pending = result.entries.firstWhere(
          (entry) => entry.id == 'pending_requests',
        );
        expect(pending.status, DeveloperReadStatus.notLoaded);
        expect(NotificationService.instance.isInit, isFalse);
        expect(
          result.entries
              .where((entry) => entry.id != 'pending_requests')
              .every((entry) => entry.status == DeveloperReadStatus.success),
          isTrue,
        );
      },
    );

    test(
      'should_report_not_found_notifications_and_isolate_pending_failure',
      () async {
        final context = _context();
        final sources = buildSystemSources();
        final empty = await _source(
          sources,
          'system.notifications',
        ).collect(context);
        expect(empty.status, DeveloperReadStatus.notFound);
        expect(empty.entries.first.status, DeveloperReadStatus.notFound);

        await PrefsService.instance.setBool(PrefsKeys.IS_REMIND, true);
        NotificationService.instance.isInit = true;
        try {
          final attempted = await _source(
            sources,
            'system.notifications',
          ).collect(context);
          final pending = attempted.entries.firstWhere(
            (entry) => entry.id == 'pending_requests',
          );
          expect(
            pending.status,
            anyOf(DeveloperReadStatus.success, DeveloperReadStatus.failed),
          );
          expect(attempted.status, DeveloperReadStatus.success);
        } finally {
          NotificationService.instance.isInit = false;
        }
      },
    );

    test(
      'should_read_widget_keys_with_injected_loader_and_unsupported_platform',
      () async {
        final context = _context();
        final loaderSources = buildSystemSources(
          widgetDataKeysLoader: () async => const <String>['flutter.schedule'],
        );
        final loaded = await _source(
          loaderSources,
          'system.widget',
        ).collect(context);
        expect(loaded.status, DeveloperReadStatus.success);
        expect(loaded.entries.length, WidgetService.knownWidgetKeys.length);
        final schedule = loaded.entries.firstWhere(
          (entry) => entry.id == 'flutter.schedule',
        );
        expect(schedule.rawValue, '<present>');
        expect(
          loaded.entries
              .where((entry) => entry.id != 'flutter.schedule')
              .every((entry) => entry.status == DeveloperReadStatus.notFound),
          isTrue,
        );

        final emptySources = buildSystemSources(
          widgetDataKeysLoader: () async => const <String>[],
        );
        final empty = await _source(
          emptySources,
          'system.widget',
        ).collect(context);
        expect(empty.status, DeveloperReadStatus.empty);

        final failingSources = buildSystemSources(
          widgetDataKeysLoader: () async => throw StateError('widget failure'),
        );
        final failing = await _source(
          failingSources,
          'system.widget',
        ).collect(context);
        expect(failing.status, DeveloperReadStatus.failed);
        expect(
          failing.entries.every(
            (entry) => entry.status == DeveloperReadStatus.failed,
          ),
          isTrue,
        );

        if (!Platform.isIOS && !Platform.isAndroid) {
          final unsupported = await _source(
            buildSystemSources(),
            'system.widget',
          ).collect(context);
          expect(unsupported.status, DeveloperReadStatus.unsupported);
          expect(unsupported.entries, isEmpty);
          expect(unsupported.message, contains('iOS/Android'));
        }
      },
    );

    test(
      'should_read_school_config_and_active_client_without_mutation',
      () async {
        await PrefsService.instance.setString(PrefsKeys.SCHOOL_ID, 'XAUAT');
        await PrefsService.instance.setString(
          PrefsKeys.SCHOOL_DATA,
          jsonEncode(School.fallbackList.first.toJson()),
        );
        final context = _context();
        final result = await _source(
          buildSystemSources(),
          'system.school_config',
        ).collect(context);
        expect(result.status, DeveloperReadStatus.success);
        final byId = <String, DeveloperRawEntry>{
          for (final entry in result.entries) entry.id: entry,
        };
        expect(byId['school_id']!.rawValue, 'XAUAT');
        expect(byId['school_data']!.status, DeveloperReadStatus.success);
        expect(byId['active_school']!.status, DeveloperReadStatus.success);
        final active = byId['active_school']!.rawValue! as Map<String, Object?>;
        expect(active['code'], School.fallbackList.first.code);
        expect(
          byId['resolved_week_start_day']!.rawValue,
          School.fallbackList.first.weekStartDay,
        );
        expect(
          EduHttpClientManager.currentSchoolOrNull?.code,
          School.fallbackList.first.code,
        );

        await PrefsService.instance.clear();
        EduHttpClientManager.resetForTest();
        final empty = await _source(
          buildSystemSources(),
          'system.school_config',
        ).collect(context);
        final emptyById = <String, DeveloperRawEntry>{
          for (final entry in empty.entries) entry.id: entry,
        };
        expect(emptyById['school_id']!.status, DeveloperReadStatus.notFound);
        expect(emptyById['school_data']!.status, DeveloperReadStatus.notFound);
        expect(
          emptyById['active_school']!.status,
          DeveloperReadStatus.notLoaded,
        );
        expect(
          emptyById['resolved_week_start_day']!.rawValue,
          School.defaultWeekStartDay,
        );
      },
    );

    test('should_report_warehouse_files_metadata_and_errors', () async {
      final supportDir = Directory('${tempRoot.path}/warehouse_support');
      if (supportDir.existsSync()) supportDir.deleteSync(recursive: true);
      final indexFile = File(
        '${supportDir.path}/warehouse/index/school_index.pb',
      );
      indexFile.parent.createSync(recursive: true);
      indexFile.writeAsBytesSync(<int>[1, 2, 3, 4]);
      final repoDir = Directory('${supportDir.path}/warehouse/repo');
      repoDir.createSync(recursive: true);
      File('${repoDir.path}/a.txt').writeAsStringSync('secret file content');
      File('${repoDir.path}/b.txt').writeAsStringSync('two');
      final context = _context();
      final sources = buildSystemSources(
        supportDirectoryResolver: () async => supportDir,
      );
      final result = await _source(
        sources,
        'system.warehouse_files',
      ).collect(context);
      expect(result.status, DeveloperReadStatus.success);
      final byId = <String, DeveloperRawEntry>{
        for (final entry in result.entries) entry.id: entry,
      };
      final indexValue =
          byId['school_index']!.rawValue! as Map<String, Object?>;
      expect(indexValue['exists'], isTrue);
      expect(indexValue['sizeBytes'], 4);
      final repoValue =
          byId['repository_dir']!.rawValue! as Map<String, Object?>;
      expect(repoValue['exists'], isTrue);
      expect(repoValue['fileCount'], 2);
      expect(repoValue['totalBytes'], 22);
      expect(
        jsonEncode(byId.values.map((e) => e.rawValue).toList()),
        isNot(contains('secret file content')),
      );

      final missingDir = Directory('${tempRoot.path}/warehouse_missing');
      final missing = await _source(
        buildSystemSources(supportDirectoryResolver: () async => missingDir),
        'system.warehouse_files',
      ).collect(context);
      expect(missing.status, DeveloperReadStatus.notFound);
      expect(
        missing.entries.every(
          (entry) => entry.status == DeveloperReadStatus.notFound,
        ),
        isTrue,
      );

      final failing = await _source(
        buildSystemSources(
          supportDirectoryResolver: () async =>
              throw StateError('support unavailable'),
        ),
        'system.warehouse_files',
      ).collect(context);
      expect(failing.status, DeveloperReadStatus.failed);
      expect(failing.message, contains('Read failed: StateError'));
    });

    test(
      'should_report_app_directory_and_background_metadata_read_only',
      () async {
        final docs = Directory('${tempRoot.path}/files_docs');
        final support = Directory('${tempRoot.path}/files_support');
        final tmp = Directory('${tempRoot.path}/files_tmp');
        for (final dir in <Directory>[docs, support, tmp]) {
          if (dir.existsSync()) dir.deleteSync(recursive: true);
          dir.createSync(recursive: true);
        }
        File('${docs.path}/doc.txt').writeAsStringSync('synthetic doc content');
        File('${support.path}/support.dat').writeAsStringSync('12345');
        File('${tmp.path}/temp.bin').writeAsStringSync('abc');
        final background = File('${docs.path}/bg_light.png')
          ..writeAsStringSync('bg bytes');
        final missingBackground = '${docs.path}/missing_bg.png';
        await PrefsService.instance.setString(
          PrefsKeys.CUSTOM_BACKGROUND_IMAGE_LIGHT,
          background.path,
        );
        await PrefsService.instance.setString(
          PrefsKeys.CUSTOM_BACKGROUND_IMAGE_DARK,
          missingBackground,
        );
        await PrefsService.instance.setString(
          PrefsKeys.CUSTOM_BACKGROUND_IMAGE,
          background.path,
        );
        final context = _context();
        final sources = buildSystemSources(
          documentsDirectoryResolver: () async => docs,
          supportDirectoryResolver: () async => support,
          tempDirectoryResolver: () async => tmp,
        );
        final result = await _source(sources, 'system.files').collect(context);
        expect(result.status, DeveloperReadStatus.success);
        final byId = <String, DeveloperRawEntry>{
          for (final entry in result.entries) entry.id: entry,
        };
        final documents = byId['documents']!.rawValue! as Map<String, Object?>;
        expect(documents['exists'], isTrue);
        expect(documents['directFileCount'], 2);
        expect(
          documents['totalBytes'],
          'synthetic doc content'.length + 'bg bytes'.length,
        );
        final supportMeta = byId['support']!.rawValue! as Map<String, Object?>;
        expect(supportMeta['totalBytes'], 5);
        final tempMeta = byId['temp']!.rawValue! as Map<String, Object?>;
        expect(tempMeta['totalBytes'], 3);
        expect(
          byId['custom_background_light']!.status,
          DeveloperReadStatus.success,
        );
        expect(
          byId['custom_background_dark']!.status,
          DeveloperReadStatus.notFound,
        );
        expect(byId['custom_background']!.status, DeveloperReadStatus.success);
        final rawJson = jsonEncode(
          result.entries.map((e) => e.rawValue).toList(),
        );
        expect(rawJson, isNot(contains('synthetic doc content')));
        expect(rawJson, isNot(contains('bg bytes')));

        await PrefsService.instance.clear();
        final missingResult = await _source(
          buildSystemSources(
            documentsDirectoryResolver: () async => docs,
            supportDirectoryResolver: () async =>
                Directory('${tempRoot.path}/support_missing'),
            tempDirectoryResolver: () async => throw StateError('temp failed'),
          ),
          'system.files',
        ).collect(context);
        final missingById = <String, DeveloperRawEntry>{
          for (final entry in missingResult.entries) entry.id: entry,
        };
        expect(missingById['support']!.status, DeveloperReadStatus.notFound);
        expect(missingById['temp']!.status, DeveloperReadStatus.failed);
        expect(
          missingById['custom_background']!.status,
          DeveloperReadStatus.notFound,
        );
        expect(missingResult.status, DeveloperReadStatus.success);
      },
    );
  });

  group('log sources', () {
    test('should_preview_and_redact_existing_error_log_with_limit', () async {
      int? requestedMaxBytes;
      const preview = ErrorLogPreview(
        path: '/Users/syntheticuser/Documents/app_errors.log',
        exists: true,
        sizeBytes: 900,
        readBytes: 400,
        truncated: true,
        content:
            'ERROR: password=synthetic-log-pass\n'
            'Authorization: Bearer syntheticLogToken\n'
            'contact synthetic.log@example.com',
      );
      final sources = buildLogSources(
        previewLoader: ({int maxBytes = 32768}) async {
          requestedMaxBytes = maxBytes;
          return preview;
        },
      );
      final context = _context();
      final raw = await sources.single.collect(context);
      expect(requestedMaxBytes, DeveloperCollectionLimits.maxLogBytes);
      expect(raw.status, DeveloperReadStatus.success);
      final rawEntry = raw.entries.single;
      expect(rawEntry.status, DeveloperReadStatus.success);
      expect(rawEntry.type, 'text');
      expect(rawEntry.allowUnknownFields, isTrue);
      final rawValue = rawEntry.rawValue! as Map<String, Object?>;
      expect(rawValue['path'], preview.path);
      expect(rawValue['exists'], isTrue);
      expect(rawValue['sizeBytes'], 900);
      expect(rawValue['readBytes'], 400);
      expect(rawValue['truncated'], isTrue);
      expect(rawValue['content'], preview.content);

      final collector = DeveloperCollector(sources: sources);
      final snapshot = (await collector.collect()).snapshot!;
      final entry = snapshot.sourceById('logs.error_log')!.entries.single;
      final value = entry.value! as Map<String, Object?>;
      final content = value['content']! as String;
      expect(content, isNot(contains('synthetic-log-pass')));
      expect(content, isNot(contains('syntheticLogToken')));
      expect(content, isNot(contains('synthetic.log@example.com')));
      expect(value['path'], '/Users/<user>/Documents/app_errors.log');
      expect(content, contains(DeveloperRedactor.credentialMask));
      expect(content, contains(DeveloperRedactor.personalMask));
    });

    test('should_report_missing_log_and_loader_failure', () async {
      final context = _context();
      final missing = await buildLogSources(
        previewLoader: ({int maxBytes = 32768}) async => const ErrorLogPreview(
          path: 'synthetic/app_errors.log',
          exists: false,
          sizeBytes: 0,
          readBytes: 0,
          truncated: false,
          content: null,
        ),
      ).single.collect(context);
      expect(missing.status, DeveloperReadStatus.notFound);
      expect(missing.entries.single.status, DeveloperReadStatus.notFound);

      final failing = await buildLogSources(
        previewLoader: ({int maxBytes = 32768}) async =>
            throw StateError('log unavailable'),
      ).single.collect(context);
      expect(failing.status, DeveloperReadStatus.failed);
      expect(failing.entries, isEmpty);
      expect(failing.message, contains('Read failed: StateError'));
    });
  });
}
