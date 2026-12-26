@Tags(['performance'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:ios_club_app/core/repositories/course_repository.dart';
import 'package:ios_club_app/core/services/hive_manager.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/perf_tracer.dart';
import 'package:ios_club_app/core/utils/request_cache.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/user_key_sync_service.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/ui/pages/schedule_list_page/schedule_list_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'perf_test_helpers.dart';

/// 课表基准不测共享数据同步，避免它发出请求并留下定时器。
class _NoopKeySync extends UserKeySyncService {
  @override
  Future<void> syncIfAuthorized(UserData user, {bool force = false}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('schedule_perf_benchmark_');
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
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(CourseModelAdapter());
    }
    await HiveManager.instance.openBox(HiveManager.courseBoxName);
    await HiveManager.instance.openBox(HiveManager.requestCacheBoxName);
  });

  setUp(() async {
    PerfTracer.reset();
    TaskExecutor.clearCache();
    AuthSessionGuard.invalidate();
    SharedPreferences.setMockInitialValues(<String, Object>{
      PrefsKeys.USER_DATA: jsonEncode(
        UserData(studentId: '20260001', cookie: 'mock-cookie').toJson(),
      ),
      PrefsKeys.LAST_FETCH_TIME: DateTime.now().millisecondsSinceEpoch,
      PrefsKeys.TIME_DATA: jsonEncode(<String, dynamic>{
        'startTime': '2026-09-01',
        'endTime': '2027-01-18',
        'semester': '2026-2027-1',
      }),
      PrefsKeys.CUSTOM_COURSE_DATA: jsonEncode([
        CourseModel(
          lessonId: 'custom_1',
          courseName: '自定义研讨课',
          room: '图书馆301',
          teachers: const ['王老师'],
          weekday: 4,
          startUnit: 5,
          endUnit: 6,
          weekIndexes: const [1, 2, 3, 4],
          campus: '草堂校区',
          isCustom: true,
        ).toJson(),
      ]),
      PrefsKeys.IGNORE_DATA: jsonEncode(<String, dynamic>{
        'data': <String>['测试课程_1'],
      }),
    });
    await PrefsService.init();
    await PrefsService.instance.reload();
    await RequestCache.instance.initialize();
    await RequestCache.instance.clear();
    await CourseRepository().saveCourses(buildSampleCourses(count: 40));

    EduHttpClientManager.resetForTest();
    EduHttpClientManager.initialize();
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    EduHttpClientManager.resetForTest();
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Schedule Startup & Refresh Benchmarks', () {
    test(
      'should_measure_refresh_read_and_decode_counts_when_refreshing',
      () async {
        final courses = buildSampleCourses(count: 40);
        final interceptor = ControlledEduInterceptor(
          coursesPayload: courses.map((c) => c.toJson()).toList(),
        );
        EduHttpClientManager.instance.dio.interceptors.insert(0, interceptor);

        // Mock channels used by notifications & widgets so tests stay isolated.
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const MethodChannel notifChannel = MethodChannel(
          'dexterous.com/flutter/local_notifications',
        );
        messenger.setMockMethodCallHandler(notifChannel, (call) async => null);
        addTearDown(
          () => messenger.setMockMethodCallHandler(notifChannel, null),
        );

        final container = ProviderContainer(
          overrides: [
            userKeySyncServiceProvider.overrideWithValue(_NoopKeySync()),
          ],
        );
        addTearDown(container.dispose);

        // Ensure user is logged in
        await container
            .read(userStoreProvider.notifier)
            .setUserData(
              UserData(studentId: '20260001', cookie: 'mock-cookie'),
            );

        final scheduleNotifier = container.read(scheduleStoreProvider.notifier);
        await scheduleNotifier.initializeData();

        PerfTracer.reset();
        final sw = Stopwatch()..start();
        await scheduleNotifier.refreshCourses();
        sw.stop();

        final snap = PerfTracer.snapshot();
        // ignore: avoid_print
        print(
          '[BENCH:refreshCourses] elapsed=${sw.elapsedMilliseconds}ms '
          'repoRead=${snap.countOf(PerfCounters.courseRepoRead)} '
          'repoWrite=${snap.countOf(PerfCounters.courseRepoWrite)} '
          'customDecode=${snap.countOf(PerfCounters.courseCustomJsonDecode)} '
          'ignoreDecode=${snap.countOf(PerfCounters.courseIgnoreJsonDecode)} '
          'remoteCourse=${snap.countOf(PerfCounters.courseRemoteRequest)} '
          'remoteTime=${snap.countOf(PerfCounters.eduTimeRemoteRequest)}',
        );

        expect(container.read(scheduleStoreProvider).isLoading, isFalse);
        expect(container.read(scheduleStoreProvider).allCourses, isNotEmpty);
        expect(interceptor.courseRequests, 1);
        expect(interceptor.timeRequests, 1);
      },
    );

    test('should_measure_local_load_and_week_grouping_latency', () async {
      final courses = buildSampleCourses(count: 80);
      await CourseRepository().saveCourses(courses);

      final container = ProviderContainer(
        overrides: [
          userKeySyncServiceProvider.overrideWithValue(_NoopKeySync()),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(userStoreProvider.notifier)
          .setUserData(UserData(studentId: '20260001', cookie: 'mock-cookie'));

      final scheduleNotifier = container.read(scheduleStoreProvider.notifier);
      await scheduleNotifier.initializeData();

      // Warmup
      for (var i = 0; i < 3; i++) {
        await scheduleNotifier.refreshLocalCourses();
      }

      final samples = <double>[];
      for (var i = 0; i < 30; i++) {
        PerfTracer.reset();
        final sw = Stopwatch()..start();
        await scheduleNotifier.refreshLocalCourses();
        sw.stop();
        samples.add(sw.elapsedMicroseconds / 1000.0);
      }

      final stats = PerfStats.fromSamples(samples);
      // ignore: avoid_print
      print('[BENCH:localLoad] ${stats.formatSummary('refreshLocalCourses')}');

      expect(stats.p50, lessThan(100));
    });

    test('should_group_80_courses_across_20_weeks_well_within_16ms_p95', () {
      final courses = buildSampleCourses(count: 80);

      // Warmup
      for (var i = 0; i < 3; i++) {
        ScheduleStore.groupCoursesByWeek(courses, 20);
      }

      final samples = <double>[];
      for (var i = 0; i < 50; i++) {
        final sw = Stopwatch()..start();
        final buckets = ScheduleStore.groupCoursesByWeek(courses, 20);
        sw.stop();
        expect(buckets.length, 21);
        expect(buckets[0].length, 80);
        samples.add(sw.elapsedMicroseconds / 1000.0);
      }

      final stats = PerfStats.fromSamples(samples);
      // ignore: avoid_print
      print('[BENCH:weekGroup] ${stats.formatSummary('groupCoursesByWeek')}');

      expect(stats.p95, lessThan(16.0));
    });

    testWidgets(
      'should_switch_weeks_50_times_and_ignore_unrelated_settings_without_jank',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer(
          overrides: [
            userKeySyncServiceProvider.overrideWithValue(_NoopKeySync()),
          ],
        );
        addTearDown(container.dispose);
        await container
            .read(userStoreProvider.notifier)
            .setUserData(
              UserData(studentId: '20260001', cookie: 'mock-cookie'),
            );
        final scheduleNotifier = container.read(scheduleStoreProvider.notifier);
        await scheduleNotifier.initializeData();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              localizationsDelegates: [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('zh'),
              home: ScheduleListPage(),
            ),
          ),
        );
        await tester.pump();

        // Unrelated settings change should not break or stall schedule page.
        await container
            .read(settingsStoreProvider.notifier)
            .setIsShowTomorrow(true);
        await tester.pump();

        final sw = Stopwatch()..start();
        for (var i = 0; i < 50; i++) {
          scheduleNotifier.setCurrentPage((i % 20) + 1);
          await tester.pump();
        }
        sw.stop();

        // ignore: avoid_print
        print(
          '[BENCH:weekSwitch50] total=${sw.elapsedMilliseconds}ms '
          'avg=${(sw.elapsedMilliseconds / 50.0).toStringAsFixed(2)}ms/switch',
        );

        expect(find.byType(ScheduleListPage), findsOneWidget);
        expect(sw.elapsedMilliseconds, lessThan(5000));
      },
    );
  });
}
