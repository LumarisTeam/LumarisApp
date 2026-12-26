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
import 'package:ios_club_app/core/utils/request_cache.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/education_write_guard.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 对所有请求给出同一种响应，保留真实的重试与错误转换。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._respond);

  final ResponseBody Function(RequestOptions options) _respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => _respond(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

CourseModel _course(String name) => CourseModel(
  lessonId: 'id_$name',
  courseName: name,
  room: '草堂A101',
  teachers: const ['张老师'],
  weekday: 2,
  startUnit: 1,
  endUnit: 2,
  weekIndexes: const [1, 2],
  campus: '草堂校区',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('schedule_refresh_result_');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tempDir.path,
    );
    for (final channel in [
      'plugins.it_nomads.com/flutter_secure_storage',
      'dexterous.com/flutter/local_notifications',
    ]) {
      messenger.setMockMethodCallHandler(
        MethodChannel(channel),
        (call) async => null,
      );
    }
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(CourseModelAdapter());
    }
    await HiveManager.instance.openBox(HiveManager.courseBoxName);
    await HiveManager.instance.openBox(HiveManager.requestCacheBoxName);
  });

  setUp(() async {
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

  tearDown(EduHttpClientManager.resetForTest);

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<ScheduleState> refresh(
    ResponseBody Function(RequestOptions options) respond,
  ) async {
    EduHttpClientManager.instance.dio.httpClientAdapter = _FakeAdapter(respond);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(scheduleStoreProvider.notifier).refreshCourses();
    return container.read(scheduleStoreProvider);
  }

  final failures =
      <
        String,
        (ResponseBody Function(RequestOptions options), ScheduleRefreshError)
      >{
        'offline': (
          (options) => throw DioException.connectionError(
            requestOptions: options,
            reason: 'offline',
          ),
          ScheduleRefreshError.network,
        ),
        'request_times_out': (
          (options) => throw DioException.receiveTimeout(
            timeout: const Duration(seconds: 1),
            requestOptions: options,
          ),
          ScheduleRefreshError.timeout,
        ),
        'server_returns_500': (
          (_) => _json(<String, dynamic>{}, 500),
          ScheduleRefreshError.server,
        ),
        'session_is_rejected': (
          (_) => _json(<String, dynamic>{}, 401),
          ScheduleRefreshError.auth,
        ),
      };

  for (final MapEntry(key: name, value: (respond, error)) in failures.entries) {
    test('should_report_${error.name}_error_when_$name', () async {
      final state = await refresh(respond);

      expect(state.lastRefresh, ScheduleRefreshResult(error: error));
      expect(state.isLoading, isFalse);
    });

    test('should_keep_cached_courses_when_$name', () async {
      await CourseRepository().saveCourses([_course('本地旧课')]);

      final state = await refresh(respond);

      // 课程仍可查看，但不能算作刷新成功。
      expect(state.allCourses.first.single.courseName, '本地旧课');
      expect(state.lastRefresh, ScheduleRefreshResult(error: error));
    });
  }

  test('should_report_server_course_count_when_refresh_succeeds', () async {
    final state = await refresh(
      (options) => options.path.toLowerCase().endsWith('/course')
          ? _json({
              'code': 200,
              'data': [_course('高等数学').toJson(), _course('大学物理').toJson()],
            })
          : _json(<String, dynamic>{}, 404),
    );

    expect(state.lastRefresh, const ScheduleRefreshResult(courseCount: 2));
  });

  test(
    'should_report_success_without_courses_when_server_list_is_empty',
    () async {
      final state = await refresh(
        (options) => options.path.toLowerCase().endsWith('/course')
            ? _json({'code': 200, 'data': <Object>[]})
            : _json(<String, dynamic>{}, 404),
      );

      expect(state.lastRefresh, const ScheduleRefreshResult());
    },
  );
}
