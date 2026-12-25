import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:ios_club_app/core/repositories/course_repository.dart';
import 'package:ios_club_app/core/services/hive_manager.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/perf_tracer.dart';
import 'package:ios_club_app/core/utils/request_cache.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/models/edu_fetch_models.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/course_service.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/edu_time_service.dart';
import 'package:ios_club_app/features/education/services/education_cache_service.dart';
import 'package:ios_club_app/features/education/services/education_write_guard.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

CourseModel _makeCourse(String name, {List<int> weeks = const [1, 2]}) {
  return CourseModel(
    lessonId: 'id_$name',
    courseName: name,
    room: '草堂A101',
    teachers: const ['张老师'],
    weekday: 2,
    startUnit: 1,
    endUnit: 2,
    weekIndexes: weeks,
    campus: '草堂校区',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('schedule_refresh_guard_');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tempDir.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => null,
    );
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(CourseModelAdapter());
    }
    await HiveManager.instance.openBox(HiveManager.courseBoxName);
    await HiveManager.instance.openBox(HiveManager.requestCacheBoxName);
  });

  setUp(() async {
    PerfTracer.reset();
    TaskExecutor.resetForTest();
    AuthSessionGuard.invalidate();
    EducationWriteGuard.bumpDataVersion();
    SharedPreferences.setMockInitialValues(<String, Object>{
      PrefsKeys.USER_DATA: jsonEncode(
        UserData(studentId: '20260001', cookie: 'cookie-1').toJson(),
      ),
      PrefsKeys.LAST_FETCH_TIME: DateTime.now().millisecondsSinceEpoch,
      PrefsKeys.TIME_DATA: jsonEncode(<String, dynamic>{
        'startTime': '2026-09-01',
        'endTime': '2027-01-18',
        'semester': '2026-2027-1',
      }),
    });
    await PrefsService.init();
    await PrefsService.instance.reload();
    await RequestCache.instance.initialize();
    await RequestCache.instance.clear();
    await CourseRepository().clear();

    EduHttpClientManager.resetForTest();
    EduHttpClientManager.initialize();
  });

  tearDown(() {
    EduHttpClientManager.resetForTest();
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Stale write protection (C1 / T07)', () {
    test(
      'should_discard_late_course_response_when_user_logs_out_before_write',
      () async {
        final gate = Completer<void>();
        EduHttpClientManager.instance.dio.interceptors.insert(
          0,
          InterceptorsWrapper(
            onRequest: (options, handler) async {
              if (options.path.toLowerCase().endsWith('/course')) {
                await gate.future;
                handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: <String, dynamic>{
                      'code': 200,
                      'data': [_makeCourse('旧账号课程').toJson()],
                    },
                  ),
                );
                return;
              }
              handler.next(options);
            },
          ),
        );

        final inFlight = CourseService.fetchCoursesFromRemote(
          forceRefresh: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));

        // User logs out while network request is still in-flight.
        await EducationCacheService.clearEduCache(clearSession: true);

        // Now the old network response arrives.
        gate.complete();
        final result = await inFlight;

        expect(result, isEmpty);
        expect(await CourseRepository().getCourses(), isEmpty);
      },
    );

    test(
      'should_discard_late_time_response_when_school_switches_before_write',
      () async {
        final gate = Completer<void>();
        EduHttpClientManager.instance.dio.interceptors.insert(
          0,
          InterceptorsWrapper(
            onRequest: (options, handler) async {
              if (options.path.toLowerCase().endsWith('/info/time')) {
                await gate.future;
                handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: <String, dynamic>{
                      'code': 200,
                      'data': <String, dynamic>{
                        'startTime': '2020-01-01',
                        'endTime': '2020-06-01',
                        'semester': 'OLD-SCHOOL',
                      },
                    },
                  ),
                );
                return;
              }
              handler.next(options);
            },
          ),
        );

        final inFlight = EduTimeService.fetchTimeInfoFromRemote(
          forceRefresh: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));

        // Switch school config while /Info/Time is in-flight.
        final baseSchool = School.fallbackList.first;
        EduHttpClientManager.current.updateSchoolConfig(
          School(
            code: 'OTHER',
            name: '其他高校',
            website: 'https://other.example.edu/v1',
            enabled: true,
            features: baseSchool.features,
            createdAt: baseSchool.createdAt,
            updatedAt: baseSchool.updatedAt,
          ),
        );

        gate.complete();
        final result = await inFlight;

        expect(result, isNull);
        final persisted = EduTimeService.readTimeInfoFromPrefs();
        expect(persisted.semester, '2026-2027-1');
      },
    );

    test(
      'should_not_overwrite_newer_refresh_when_older_refresh_finishes_late',
      () async {
        final slowGate = Completer<void>();
        var courseCallIndex = 0;

        EduHttpClientManager.instance.dio.interceptors.insert(
          0,
          InterceptorsWrapper(
            onRequest: (options, handler) async {
              final path = options.path.toLowerCase();
              if (path.endsWith('/info/time')) {
                handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: <String, dynamic>{
                      'code': 200,
                      'data': <String, dynamic>{
                        'startTime': '2026-09-01',
                        'endTime': '2027-01-18',
                        'semester': '2026-2027-1',
                      },
                    },
                  ),
                );
                return;
              }
              if (path.endsWith('/course')) {
                final callId = ++courseCallIndex;
                if (callId == 1) {
                  await slowGate.future;
                }
                handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: <String, dynamic>{
                      'code': 200,
                      'data': [
                        _makeCourse(callId == 1 ? '旧刷新课程' : '新刷新课程').toJson(),
                      ],
                    },
                  ),
                );
                return;
              }
              handler.next(options);
            },
          ),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        await container
            .read(userStoreProvider.notifier)
            .setUserData(UserData(studentId: '20260001', cookie: 'cookie-1'));
        final store = container.read(scheduleStoreProvider.notifier);

        final firstRefresh = store.refreshCourses();
        await Future<void>.delayed(const Duration(milliseconds: 10));

        // Bump version so second refresh executes independently from first.
        EducationWriteGuard.bumpDataVersion();
        final secondRefresh = store.refreshCourses();
        await secondRefresh;

        // Release slow first refresh AFTER second has completed.
        slowGate.complete();
        await firstRefresh;

        final allCourses = container.read(scheduleStoreProvider).allCourses;
        expect(allCourses, isNotEmpty);
        expect(allCourses[0].map((c) => c.courseName), ['新刷新课程']);
      },
    );
  });

  group('In-flight deduplication & single-round snapshot (C2 & C3 / T03)', () {
    test(
      'should_deduplicate_concurrent_local_first_reads_into_single_repo_read',
      () async {
        await CourseRepository().saveCourses([
          _makeCourse('高等数学'),
          _makeCourse('大学物理'),
        ]);

        PerfTracer.reset();
        final results = await Future.wait([
          CourseService.getCourses(policy: FetchPolicy.localFirst),
          CourseService.getCourses(policy: FetchPolicy.localFirst),
          CourseService.getCourses(
            policy: FetchPolicy.localFirst,
            includeIgnored: true,
          ),
          CourseService.getCourses(policy: FetchPolicy.localFirst),
        ]);

        expect(PerfTracer.countOf(PerfCounters.courseRepoRead), 1);
        for (final snap in results) {
          expect(snap.data, hasLength(2));
        }
      },
    );

    test('should_not_reuse_local_first_cache_when_policy_is_refresh', () async {
      await CourseRepository().saveCourses([_makeCourse('本地旧课')]);

      EduHttpClientManager.instance.dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (options.path.toLowerCase().endsWith('/course')) {
              handler.resolve(
                Response<dynamic>(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, dynamic>{
                    'code': 200,
                    'data': [_makeCourse('远端新课').toJson()],
                  },
                ),
              );
              return;
            }
            handler.next(options);
          },
        ),
      );

      final results = await Future.wait([
        CourseService.loadRoundSnapshot(policy: FetchPolicy.localFirst),
        CourseService.loadRoundSnapshot(policy: FetchPolicy.refresh),
      ]);

      expect(results[0].isFromLocal, isTrue);
      expect(results[1].isFromLocal, isFalse);
      expect(results[1].visibleCourses.single.courseName, '远端新课');
    });

    test(
      'should_distinguish_valid_empty_and_all_hidden_snapshot_states',
      () async {
        await CourseRepository().saveCourses([_makeCourse('线性代数')]);
        await CourseService.setIgnore(['线性代数']);

        final hiddenSnap = await CourseService.loadRoundSnapshot(
          policy: FetchPolicy.localFirst,
        );
        expect(hiddenSnap.isAllHidden, isTrue);
        expect(hiddenSnap.isValidEmpty, isFalse);
        expect(hiddenSnap.unfilteredCourses, hasLength(1));
        expect(hiddenSnap.visibleCourses, isEmpty);
        expect(hiddenSnap.filterWithIgnored(const []), hasLength(1));
      },
    );
  });
}
