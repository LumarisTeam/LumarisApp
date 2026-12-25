import 'dart:convert';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:ios_club_app/core/services/hive_manager.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/error_logger.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_app_info.dart';
import 'package:ios_club_app/features/developer/services/developer_collector.dart';
import 'package:ios_club_app/features/developer/services/developer_export_service.dart';
import 'package:ios_club_app/features/developer/services/developer_redactor.dart';
import 'package:ios_club_app/features/developer/services/developer_state_observer.dart';
import 'package:ios_club_app/features/developer/sources/business_sources.dart';
import 'package:ios_club_app/features/developer/sources/log_sources.dart';
import 'package:ios_club_app/features/developer/sources/overview_sources.dart';
import 'package:ios_club_app/features/developer/sources/storage_sources.dart';
import 'package:ios_club_app/features/developer/sources/system_sources.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/system/notifications/notification_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _appInfo = DeveloperAppInfo(
  appName: '光序',
  version: '1.2.3',
  buildNumber: '45',
  platform: 'test',
);

class _FakeNotificationsPlatform extends FlutterLocalNotificationsPlatform {
  _FakeNotificationsPlatform(this.pending);

  final List<PendingNotificationRequest> pending;

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async {
    return pending;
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

Future<void> _clearHiveBoxes() async {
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
}

void main() {
  late Directory tempRoot;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempRoot = await Directory.systemTemp.createTemp(
      'developer_sources_regression_',
    );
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
    await _clearHiveBoxes();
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
    await _clearHiveBoxes();
    await PrefsService.instance.clear();
    EduHttpClientManager.resetForTest();
    DeveloperProviderObservation.instance.clear();
  });

  Future<Directory> freshDir(String name) async {
    final dir = Directory('${tempRoot.path}/$name');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    await dir.create(recursive: true);
    return dir;
  }

  group('MF-2 storage.prefs business JSON unknown fields', () {
    test(
      'should_hide_unknown_fields_for_all_nested_business_pref_keys',
      () async {
        final keys = <String>[
          PrefsKeys.COURSE_DATA,
          PrefsKeys.ALL_SCORE_DATA,
          PrefsKeys.EXAM_DATA,
          PrefsKeys.CUSTOM_COURSE_DATA,
          PrefsKeys.GUEST_COURSE_DATA,
          PrefsKeys.INFO_DATA,
          PrefsKeys.SCHOOL_DATA,
          PrefsKeys.SEMESTER_DATA,
          PrefsKeys.WAREHOUSE_IMPORT_DATA,
        ];
        final payload = jsonEncode(<String, Object?>{
          'syntheticUnknownField': 'synthetic-unknown-secret',
          'studentId': 'S-PREF2-PRIVATE',
          'room': 'A101',
        });
        for (final key in keys) {
          await PrefsService.instance.setString(key, payload);
        }
        await PrefsService.instance.setString(
          PrefsKeys.COURSE_REMINDER_PLAN,
          jsonEncode(<String, Object?>{
            'mysterySetting': 'synthetic-trusted-value',
          }),
        );

        final source = buildStorageSources().first;
        final raw = await source.collect(_context());
        final rawEntries = <String, DeveloperRawEntry>{
          for (final entry in raw.entries) entry.id: entry,
        };
        for (final key in keys) {
          expect(rawEntries[key]!.allowUnknownFields, isFalse, reason: key);
        }
        expect(
          rawEntries[PrefsKeys.COURSE_REMINDER_PLAN]!.allowUnknownFields,
          isTrue,
        );

        final snapshot = (await DeveloperCollector(
          sources: <DeveloperDataSource>[source],
        ).collect()).snapshot!;
        final entries = <String, DeveloperDataEntry>{
          for (final entry in snapshot.sourceById('storage.prefs')!.entries)
            entry.id: entry,
        };
        for (final key in keys) {
          final entry = entries[key]!;
          final value = entry.value! as String;
          expect(
            value,
            isNot(contains('synthetic-unknown-secret')),
            reason: key,
          );
          expect(value, isNot(contains('S-PREF2-PRIVATE')), reason: key);
          final decoded = jsonDecode(value) as Map<String, Object?>;
          expect(
            decoded['syntheticUnknownField'],
            DeveloperRedactor.hiddenMask,
            reason: key,
          );
          expect(
            decoded['studentId'],
            DeveloperRedactor.personalMask,
            reason: key,
          );
          expect(decoded['room'], 'A101', reason: key);
          expect(entry.revealablePaths, contains('/studentId'), reason: key);
        }

        final trustedValue =
            entries[PrefsKeys.COURSE_REMINDER_PLAN]!.value! as String;
        expect(trustedValue, contains('synthetic-trusted-value'));
      },
    );
  });

  group('MF-1 cache and file entry labels', () {
    test(
      'should_use_safe_names_and_keys_for_storage_request_cache_entries',
      () async {
        final box = await Hive.openBox<dynamic>(
          HiveManager.requestCacheBoxName,
        );
        final longKey =
            'https://edu.example.com/cache?token=synthetic-long-token-${'a' * 90}';
        await box.put('https://edu.example.com/api?token=synthetic-key-token', <
          String,
          Object?
        >{
          'requestUrl':
              'https://user:pass@edu.example.com/api?token=synthetic-url-token',
          'expiryTime': 1000,
          'data': <String, Object?>{'unknownField': 'synthetic-cache-value'},
        });
        await box.put('/Program/list', <String, Object?>{
          'requestUrl': 'https://edu.example.com/Program/list',
          'data': 1,
        });
        await box.put(longKey, <String, Object?>{
          'requestUrl': 'https://edu.example.com/Long',
          'data': 2,
        });

        final source = _source(buildStorageSources(), 'storage.request_cache');
        final raw = await source.collect(_context());
        expect(raw.entries, hasLength(3));
        for (final entry in raw.entries) {
          expect(entry.id, startsWith('request_cache_legacy_'));
          expect(entry.name, startsWith('request_cache_legacy_'));
          expect(entry.key, startsWith('request_cache_legacy_'));
          expect(entry.name, isNot(contains('token=')));
          expect(entry.key, isNot(contains('/Program/list')));
          expect(entry.key, isNot(contains('?token=')));
        }

        final snapshot = (await DeveloperCollector(
          sources: <DeveloperDataSource>[source],
        ).collect()).snapshot!;
        final entries = snapshot.sourceById('storage.request_cache')!.entries;
        final json = jsonEncode(
          entries
              .map(
                (entry) => <String, Object?>{
                  'id': entry.id,
                  'name': entry.name,
                  'key': entry.key,
                  'value': entry.value,
                },
              )
              .toList(),
        );
        expect(json, isNot(contains('synthetic-key-token')));
        expect(json, isNot(contains('synthetic-url-token')));
        expect(json, isNot(contains('synthetic-long-token')));
        expect(json, isNot(contains('synthetic-cache-value')));
        expect(json, isNot(contains('pass@')));
        for (final entry in entries) {
          expect(entry.id, isNot(contains('/Program/list')));
          expect(entry.name, isNot(contains('/Program/list')));
          expect(entry.key, isNot(contains('/Program/list')));
        }
      },
    );

    test(
      'should_use_safe_cache_keys_for_business_program_cache_entries',
      () async {
        final box = await Hive.openBox<dynamic>(
          HiveManager.requestCacheBoxName,
        );
        await box.put(
          'https://edu.example.com/Program/Plan?token=synthetic-program-token',
          <String, Object?>{
            'requestUrl':
                'https://edu.example.com/Program/Plan?token=synthetic-program-token',
            'expiryTime': 1000,
            'data': <String, Object?>{
              'unknownField': 'synthetic-program-secret',
              'room': 'B202',
            },
          },
        );
        await box.put(
          'https://edu.example.com/Program/Long?${'x' * 90}',
          <String, Object?>{
            'requestUrl': 'https://edu.example.com/Program/Long',
            'data': <String, Object?>{'room': 'C303'},
          },
        );

        final source = _source(buildBusinessSources(), 'business.program');
        final raw = await source.collect(_context());
        expect(raw.entries, hasLength(2));
        for (final entry in raw.entries) {
          expect(entry.id, startsWith('request_cache_legacy_'));
          expect(entry.key, startsWith('request_cache_legacy_'));
          expect(entry.key, isNot(contains('?')));
          expect(entry.key, isNot(contains('token=')));
          expect(entry.meta['path'], startsWith('/Program/'));
        }

        final snapshot = (await DeveloperCollector(
          sources: <DeveloperDataSource>[source],
        ).collect()).snapshot!;
        final entries = snapshot.sourceById('business.program')!.entries;
        final json = jsonEncode(
          entries
              .map(
                (entry) => <String, Object?>{
                  'id': entry.id,
                  'key': entry.key,
                  'value': entry.value,
                  'meta': entry.meta,
                },
              )
              .toList(),
        );
        expect(json, isNot(contains('synthetic-program-token')));
        expect(json, isNot(contains('synthetic-program-secret')));
        expect(json, contains('B202'));
        expect(json, contains('/Program/Plan'));
      },
    );

    test('should_use_logical_file_keys_and_redact_background_paths', () async {
      await PrefsService.instance.setString(
        PrefsKeys.CUSTOM_BACKGROUND_IMAGE,
        '/Users/syntheticuser/Documents/synthetic_bg.png',
      );
      await PrefsService.instance.setString(
        PrefsKeys.CUSTOM_BACKGROUND_IMAGE_LIGHT,
        '/Users/syntheticuser/Documents/synthetic_light.png',
      );
      final docs = await freshDir('mf1_docs');
      final support = await freshDir('mf1_support');
      final temp = await freshDir('mf1_temp');
      final source = _source(
        buildSystemSources(
          documentsDirectoryResolver: () async => docs,
          supportDirectoryResolver: () async => support,
          tempDirectoryResolver: () async => temp,
        ),
        'system.files',
      );
      final raw = await source.collect(_context());
      final background = raw.entries.firstWhere(
        (entry) => entry.id == 'custom_background',
      );
      expect(background.key, 'custom_background');
      final rawPath = (background.rawValue! as Map<String, Object?>)['path'];
      expect(rawPath, '/Users/syntheticuser/Documents/synthetic_bg.png');

      final snapshot = (await DeveloperCollector(
        sources: <DeveloperDataSource>[source],
      ).collect()).snapshot!;
      final entry = snapshot
          .sourceById('system.files')!
          .entries
          .firstWhere((item) => item.id == 'custom_background');
      expect(entry.key, 'custom_background');
      final value = entry.value! as Map<String, Object?>;
      expect(value['path'], '/Users/<user>/Documents/synthetic_bg.png');
      final json = jsonEncode(<String, Object?>{
        'id': entry.id,
        'key': entry.key,
        'value': value,
      });
      expect(json, isNot(contains('/Users/syntheticuser/')));
    });
  });

  group('MF-7 explicit truncation metadata', () {
    test('should_mark_truncated_hive_box_keys_with_original_count', () async {
      final box = await Hive.openBox<dynamic>(HiveManager.courseBoxName);
      for (var i = 0; i < 205; i++) {
        await box.put('key_$i', i);
      }
      final source = _source(buildStorageSources(), 'storage.hive_boxes');
      final raw = await source.collect(_context());
      final course = raw.entries.firstWhere(
        (entry) => entry.id == HiveManager.courseBoxName,
      );
      final rawValue = course.rawValue! as Map<String, Object?>;
      expect(rawValue['entryCount'], 205);
      expect((rawValue['keys']! as List).length, 200);
      expect(rawValue['truncated'], isTrue);
      expect(course.truncated, isTrue);
      expect(course.originalCount, 205);

      final snapshot = (await DeveloperCollector(
        sources: <DeveloperDataSource>[source],
      ).collect()).snapshot!;
      final entry = snapshot
          .sourceById('storage.hive_boxes')!
          .entries
          .firstWhere((item) => item.id == HiveManager.courseBoxName);
      expect(entry.truncated, isTrue);
      expect(entry.originalCount, 205);
      expect(snapshot.hasTruncation, isTrue);
    });

    test(
      'should_mark_truncated_pending_notifications_with_original_count',
      () async {
        final pending = List<PendingNotificationRequest>.generate(
          205,
          (index) => PendingNotificationRequest(
            index,
            'Synthetic $index',
            'Body $index',
            'payload_$index',
          ),
        );
        FlutterLocalNotificationsPlatform.instance = _FakeNotificationsPlatform(
          pending,
        );
        NotificationService.instance.isInit = true;
        await PrefsService.instance.setBool(PrefsKeys.IS_REMIND, true);

        final source = _source(buildSystemSources(), 'system.notifications');
        final raw = await source.collect(_context());
        final entry = raw.entries.firstWhere(
          (item) => item.id == 'pending_requests',
        );
        final value = entry.rawValue! as Map<String, Object?>;
        expect(value['count'], 205);
        expect((value['ids']! as List).length, 200);
        expect(value['truncated'], isTrue);
        expect(entry.truncated, isTrue);
        expect(entry.originalCount, 205);

        final snapshot = (await DeveloperCollector(
          sources: <DeveloperDataSource>[source],
        ).collect()).snapshot!;
        final snapshotEntry = snapshot
            .sourceById('system.notifications')!
            .entries
            .firstWhere((item) => item.id == 'pending_requests');
        expect(snapshotEntry.truncated, isTrue);
        expect(snapshotEntry.originalCount, 205);
      },
    );

    test(
      'should_mark_truncated_warehouse_repository_files_and_count_limit',
      () async {
        final support = await freshDir('mf7_support');
        final repo = Directory('${support.path}/warehouse/repo');
        await repo.create(recursive: true);
        for (var i = 0; i < 205; i++) {
          File('${repo.path}/file_$i.bin').writeAsBytesSync(<int>[1]);
        }
        final source = _source(
          buildSystemSources(supportDirectoryResolver: () async => support),
          'system.warehouse_files',
        );
        final raw = await source.collect(_context());
        final entry = raw.entries.firstWhere(
          (item) => item.id == 'repository_dir',
        );
        final value = entry.rawValue! as Map<String, Object?>;
        expect(value['fileCount'], 205);
        expect(value['totalBytes'], 200);
        expect(value['truncated'], isTrue);
        expect(value['countedBytesLimit'], 200);
        expect(entry.truncated, isTrue);
        expect(entry.originalCount, 205);

        final snapshot = (await DeveloperCollector(
          sources: <DeveloperDataSource>[source],
        ).collect()).snapshot!;
        final snapshotEntry = snapshot
            .sourceById('system.warehouse_files')!
            .entries
            .firstWhere((item) => item.id == 'repository_dir');
        expect(snapshotEntry.truncated, isTrue);
        expect(snapshotEntry.originalCount, 205);
      },
    );

    test(
      'should_mark_truncated_directory_files_with_listed_limit_and_totals',
      () async {
        final docs = await freshDir('mf7_docs');
        final support = await freshDir('mf7_files_support');
        final temp = await freshDir('mf7_temp');
        for (var i = 0; i < 55; i++) {
          File('${docs.path}/doc_$i.txt').writeAsStringSync('ab');
        }
        final source = _source(
          buildSystemSources(
            documentsDirectoryResolver: () async => docs,
            supportDirectoryResolver: () async => support,
            tempDirectoryResolver: () async => temp,
          ),
          'system.files',
        );
        final raw = await source.collect(_context());
        final entry = raw.entries.firstWhere((item) => item.id == 'documents');
        final value = entry.rawValue! as Map<String, Object?>;
        expect(value['directFileCount'], 55);
        expect(value['totalBytes'], 110);
        expect((value['files']! as List).length, 50);
        expect(value['truncated'], isTrue);
        expect(value['listedFileLimit'], 50);
        expect(entry.truncated, isTrue);
        expect(entry.originalCount, 55);

        final snapshot = (await DeveloperCollector(
          sources: <DeveloperDataSource>[source],
        ).collect()).snapshot!;
        final snapshotEntry = snapshot
            .sourceById('system.files')!
            .entries
            .firstWhere((item) => item.id == 'documents');
        expect(snapshotEntry.truncated, isTrue);
        expect(snapshotEntry.originalCount, 55);
      },
    );

    test(
      'should_propagate_log_preview_truncation_and_original_size_to_export',
      () async {
        final source = buildLogSources(
          previewLoader: ({int maxBytes = 32768}) async =>
              const ErrorLogPreview(
                path: '/Users/syntheticuser/Documents/app_errors.log',
                exists: true,
                sizeBytes: 100000,
                readBytes: 32768,
                truncated: true,
                content: 'ERROR token=synthetic-log-token\n',
              ),
        ).single;
        final raw = await source.collect(_context());
        final rawEntry = raw.entries.single;
        expect(rawEntry.truncated, isTrue);
        expect(rawEntry.originalSize, 100000);
        final rawValue = rawEntry.rawValue! as Map<String, Object?>;
        expect(rawValue['truncated'], isTrue);
        expect(rawValue['sizeBytes'], 100000);

        final snapshot = (await DeveloperCollector(
          sources: <DeveloperDataSource>[source],
        ).collect()).snapshot!;
        expect(snapshot.hasTruncation, isTrue);
        final entry = snapshot.sourceById('logs.error_log')!.entries.single;
        expect(entry.truncated, isTrue);
        expect(entry.originalSize, 100000);
        final value = entry.value! as Map<String, Object?>;
        expect(value['path'], '/Users/<user>/Documents/app_errors.log');
        expect(value['content'], isNot(contains('synthetic-log-token')));

        final export = DeveloperExportService(
          appInfoLoader: () async => _appInfo,
        ).buildExport(snapshot: snapshot, appInfo: _appInfo);
        expect(
          (export['truncation']! as Map<String, Object?>)['truncated'],
          isTrue,
        );
        final exportedEntry =
            ((export['sources']! as List).single
                    as Map<String, Object?>)['entries']!
                as List;
        final exportedLog = exportedEntry.single as Map<String, Object?>;
        expect(exportedLog['truncated'], isTrue);
        expect(exportedLog['originalSize'], 100000);
      },
    );
  });

  group('OPT-3 runtime summary timestamp', () {
    test('should_not_guess_updated_at_for_runtime_summary', () async {
      final source = buildOverviewSources(
        appInfoLoader: () async => _appInfo,
      ).single;
      final result = await source.collect(_context());
      final runtime = result.entries.firstWhere(
        (entry) => entry.id == 'runtime_summary',
      );
      expect(runtime.updatedAt, isNull);
      final rawValue = runtime.rawValue! as Map<String, Object?>;
      expect(rawValue.containsKey('updatedAt'), isFalse);
      expect(rawValue.containsKey('updatedat'), isFalse);

      final snapshot = (await DeveloperCollector(
        sources: <DeveloperDataSource>[source],
      ).collect()).snapshot!;
      final entry = snapshot
          .sourceById('overview.app_info')!
          .entries
          .firstWhere((item) => item.id == 'runtime_summary');
      expect(entry.updatedAt, isNull);
    });
  });
}
