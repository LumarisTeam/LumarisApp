import 'dart:convert';

import 'package:ios_club_app/core/models/course_time.dart';
import 'package:ios_club_app/core/repositories/course_repository.dart';
import 'package:ios_club_app/core/services/network_exception.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/core/utils/perf_tracer.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/models/course_round_snapshot.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/models/week_info.dart';
import 'package:ios_club_app/features/system/notifications/course_reminder_helper.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

import 'auth_service.dart';
import '../apis/course_api.dart';
import '../models/edu_fetch_models.dart';
import 'edu_http_client_manager.dart';
import 'edu_time_service.dart';
import 'education_write_guard.dart';
import '../../user_keys/shared_data_refresh.dart';

class CourseService {
  static final Map<String, Future<CourseRoundSnapshot>> _inFlightSnapshots =
      <String, Future<CourseRoundSnapshot>>{};

  static int get _weekStartDay {
    return EduHttpClientManager.currentSchoolOrNull?.weekStartDay ??
        School.defaultWeekStartDay;
  }

  /// 同轮加载完整课表快照，按会话上下文、数据版本与策略合并并发等价读取。
  ///
  /// 强制刷新（[FetchPolicy.refresh]）使用独立策略键，不复用 [FetchPolicy.localFirst] 的在途读取。
  static Future<CourseRoundSnapshot> loadRoundSnapshot({
    FetchPolicy policy = FetchPolicy.localFirst,
    UserData? userData,
  }) {
    final captured = EducationWriteGuard.capture(
      studentIdOverride: userData?.studentId,
    );
    final version = EducationWriteGuard.dataVersion;
    final key = '${captured.cacheKey}|v=$version|p=${policy.name}';

    final existing = _inFlightSnapshots[key];
    if (existing != null) {
      return existing;
    }

    late final Future<CourseRoundSnapshot> future;
    future =
        _loadRoundSnapshotUncached(
          policy: policy,
          userData: userData,
          captured: captured,
          capturedVersion: version,
        ).whenComplete(() {
          if (identical(_inFlightSnapshots[key], future)) {
            _inFlightSnapshots.remove(key);
          }
        });
    _inFlightSnapshots[key] = future;
    return future;
  }

  static Future<CourseRoundSnapshot> _loadRoundSnapshotUncached({
    required FetchPolicy policy,
    required EducationSessionContext captured,
    required int capturedVersion,
    UserData? userData,
  }) async {
    switch (policy) {
      case FetchPolicy.localFirst:
        final local = await _readLocalSnapshot(
          captured: captured,
          capturedVersion: capturedVersion,
        );
        if (local.unfilteredCourses.isNotEmpty) {
          return local;
        }
        return _refreshRoundSnapshot(
          userData: userData,
          captured: captured,
          fallbackSnapshot: local,
        );
      case FetchPolicy.refresh:
      case FetchPolicy.fallbackToLocal:
        return _refreshRoundSnapshot(userData: userData, captured: captured);
    }
  }

  static Future<FetchSnapshot<List<CourseModel>>> getCourses({
    FetchPolicy policy = FetchPolicy.localFirst,
    bool includeIgnored = false,
  }) async {
    final snapshot = await loadRoundSnapshot(policy: policy);
    return FetchSnapshot<List<CourseModel>>(
      data: includeIgnored
          ? List<CourseModel>.of(snapshot.unfilteredCourses)
          : List<CourseModel>.of(snapshot.visibleCourses),
      isFromLocal: snapshot.isFromLocal,
      isStale: snapshot.isStale,
    );
  }

  static Future<List<CourseModel>> getAllCourse({
    bool isNeedIgnore = true,
  }) async {
    final snapshot = await getCourses(includeIgnored: !isNeedIgnore);
    return snapshot.data;
  }

  static Future<List<String>> getCourseName() async {
    final courseRepo = CourseRepository();
    final courses = await courseRepo.getCourses();
    final list = <String>[];
    for (final c in courses) {
      if (!c.isCustom && !list.any((x) => x == c.courseName)) {
        list.add(c.courseName);
      }
    }
    return list;
  }

  static Future<void> setIgnore(List<String> list) async {
    final prefs = PrefsService.instance;
    await prefs.setString(PrefsKeys.IGNORE_DATA, jsonEncode({'data': list}));
    EducationWriteGuard.bumpDataVersion();
    TaskExecutor.invalidateCache();
  }

  static Future<List<String>> getIgnore() async {
    final prefs = PrefsService.instance;
    final jsonString = prefs.getString(PrefsKeys.IGNORE_DATA);
    final list = <String>[];
    if (jsonString != null) {
      PerfTracer.increment(PerfCounters.courseIgnoreJsonDecode);
      var jsonList = jsonDecode(jsonString);
      jsonList = jsonList['data'];
      for (final json in jsonList) {
        list.add(json);
      }
    }
    return list;
  }

  static Future<void> getCourse({
    UserData? userData,
    bool isRefresh = false,
  }) async {
    await fetchCoursesFromRemote(userData: userData, forceRefresh: isRefresh);
  }

  static Future<List<CourseModel>> fetchCoursesFromRemote({
    UserData? userData,
    bool forceRefresh = false,
  }) async {
    final courseRepo = CourseRepository();
    final cookieData = userData ?? await AuthService.getUserData();
    if (cookieData == null) {
      return courseRepo.getCourses();
    }

    final captured = EducationWriteGuard.capture(
      studentIdOverride: cookieData.studentId,
    );
    if (!EducationWriteGuard.isCurrent(captured)) {
      AppLogger.debug('获取课程前会话已变更，放弃远端请求');
      return const <CourseModel>[];
    }

    try {
      PerfTracer.increment(PerfCounters.courseRemoteRequest);
      final response = await CourseApi.getCourse(
        cookieData.studentId,
        forceRefresh: forceRefresh,
      );
      final courses = response;
      // 临写前在串行锁内再次核对会话、学校与登录模式，防止登出/切账号后旧结果落盘。
      final written = await EducationWriteGuard.runGuardedWrite(
        captured,
        () async {
          await courseRepo.saveCourses(courses);
          await PrefsService.instance.setString(
            PrefsKeys.IGNORE_DATA,
            jsonEncode({'data': const <String>[]}),
          );
          EducationWriteGuard.bumpDataVersion();
          TaskExecutor.invalidateCache();
        },
      );
      if (!written) {
        AppLogger.info('课程远端响应已过期（会话或学校已切换），丢弃写入');
        return const <CourseModel>[];
      }
      SharedDataRefresh.courses();
      return courses;
    } catch (e, stackTrace) {
      AppLogger.error('获取课程信息失败', error: e, stackTrace: stackTrace);
    }

    if (!EducationWriteGuard.isCurrent(captured)) {
      return const <CourseModel>[];
    }
    return courseRepo.getCourses();
  }

  static Future<List<CourseModel>> getCourseByWeek({int week = 0}) async {
    final allCourse = await getAllCourse();
    if (week == 0) {
      final time = await EduTimeService.getTime();
      if (time.startTime == null) {
        return [];
      }
      week = EduTimeService.getWeekIndexByStartTime(
        DateTime.now(),
        DateTime.parse(time.startTime!),
        weekStartDay: _weekStartDay,
      );
    }

    return allCourse
        .where((course) => course.weekIndexes.contains(week))
        .toList();
  }

  static Future<(bool, List<CourseModel>)> getTodayOrTomorrowCourse({
    bool isTomorrow = false,
  }) async {
    final allCourse = await getAllCourse();
    final time = await EduTimeService.getTime();
    final now = CourseReminderHelper.campusWallClockNow();
    if (time.startTime == null) {
      return (false, <CourseModel>[]);
    }

    final startTime = DateTime.parse(time.startTime!);
    var weekNow = EduTimeService.getWeekIndexByStartTime(
      now,
      startTime,
      weekStartDay: _weekStartDay,
    );

    var filteredCourses = allCourse.where((course) {
      if (!course.weekIndexes.contains(weekNow) ||
          course.weekday != now.weekday) {
        return false;
      }
      final end = TimeService.getStartAndEnd(
        course,
        date: now,
      ).endDateTime(now);
      return end == null || now.isBefore(end);
    }).toList();

    if (filteredCourses.isEmpty) {
      if (!isTomorrow) {
        return (false, filteredCourses);
      }
      final tomorrow = DateTime(now.year, now.month, now.day + 1);
      var weekTomorrow = EduTimeService.getWeekIndexByStartTime(
        tomorrow,
        startTime,
        weekStartDay: _weekStartDay,
      );
      var tomorrowWeekday = tomorrow.weekday;

      filteredCourses = allCourse.where((course) {
        return course.weekIndexes.contains(weekTomorrow) &&
            course.weekday == tomorrowWeekday;
      }).toList();
      if (filteredCourses.isEmpty) {
        return (true, filteredCourses);
      }
      filteredCourses.sort((a, b) => a.startUnit.compareTo(b.startUnit));
      return (true, filteredCourses);
    }

    filteredCourses.sort((a, b) => a.startUnit.compareTo(b.startUnit));
    return (false, filteredCourses);
  }

  static Future<Map<String, List<CourseModel>>>
  getTodayAndTomorrowCourses() async {
    final allCourse = await getAllCourse();
    final time = await EduTimeService.getTime();
    var now = DateTime.now();

    if (time.startTime == null) {
      return {
        'today': List<CourseModel>.unmodifiable([]),
        'tomorrow': List<CourseModel>.unmodifiable([]),
      };
    }

    final startTime = DateTime.parse(time.startTime!);
    var weekNow = EduTimeService.getWeekIndexByStartTime(
      now,
      startTime,
      weekStartDay: _weekStartDay,
    );

    var todayCourses = allCourse.where((course) {
      return course.weekIndexes.contains(weekNow) &&
          course.weekday == now.weekday;
    }).toList();

    todayCourses = todayCourses.where((course) {
      final end = TimeService.getStartAndEnd(
        course,
        date: now,
      ).endDateTime(now);
      return end == null || now.isBefore(end);
    }).toList();

    todayCourses.sort((a, b) => a.startUnit.compareTo(b.startUnit));

    final tomorrow = now.add(const Duration(days: 1));
    var weekTomorrow = EduTimeService.getWeekIndexByStartTime(
      tomorrow,
      startTime,
      weekStartDay: _weekStartDay,
    );
    var tomorrowWeekday = tomorrow.weekday;

    final tomorrowCourses = allCourse.where((course) {
      return course.weekIndexes.contains(weekTomorrow) &&
          course.weekday == tomorrowWeekday;
    }).toList()..sort((a, b) => a.startUnit.compareTo(b.startUnit));

    return {'today': todayCourses, 'tomorrow': tomorrowCourses};
  }

  static Future<List<CourseTime>> getAllTime() async {
    final allCourse = await getAllCourse();
    final weekData = await EduTimeService.getWeek(weekStartDay: _weekStartDay);
    var now = DateTime.now();

    final timeList = <CourseTime>[];
    final weekCourses = allCourse.where((course) {
      return course.weekIndexes.contains(weekData.week);
    }).toList();

    for (var j = now.weekday; j < 7; j++) {
      final dayCourses = weekCourses.where((course) {
        return course.weekday == j;
      }).toList()..sort((a, b) => a.startUnit.compareTo(b.startUnit));

      for (final courseToday in dayCourses) {
        final time = TimeService.getStartAndEnd(courseToday);
        var l = time.start.split(':');
        final start = DateTime(
          now.year,
          now.month,
          now.day,
          int.parse(l[0]),
          int.parse(l[1]),
        );

        if (start.compareTo(now) <= 0) {
          continue;
        }
        if (timeList.isNotEmpty && timeList.last.startTime == start) {
          continue;
        }

        l = time.end.split(':');
        final end = DateTime(
          now.year,
          now.month,
          now.day,
          int.parse(l[0]),
          int.parse(l[1]),
        );

        timeList.add(
          CourseTime(
            startTime: start,
            courseName: courseToday.courseName,
            endTime: end,
          ),
        );
      }
      now = DateTime(now.year, now.month, now.day + 1);
    }

    return timeList;
  }

  static Future<WeekInfo> getWeek({bool isRefresh = false}) {
    return EduTimeService.getWeek(
      isRefresh: isRefresh,
      weekStartDay: _weekStartDay,
    );
  }

  static List<CourseModel> _readCustomCoursesFromPrefs() {
    final prefs = PrefsService.instance;
    final customJsonString = prefs.getString(PrefsKeys.CUSTOM_COURSE_DATA);
    if (customJsonString == null || customJsonString.isEmpty) {
      return const <CourseModel>[];
    }
    try {
      PerfTracer.increment(PerfCounters.courseCustomJsonDecode);
      final List<dynamic> customJsonList = jsonDecode(customJsonString);
      final result = <CourseModel>[];
      for (final json in customJsonList) {
        final course = CourseModel.fromJson(json);
        if (course.isCustom) {
          result.add(course);
        }
      }
      return result;
    } catch (e) {
      AppLogger.debug('解析自定义课程数据失败: $e');
      return const <CourseModel>[];
    }
  }

  static CourseRoundSnapshot _buildSnapshot({
    required List<CourseModel> rawServerCourses,
    required List<CourseModel> customCourses,
    required List<String> ignoredNames,
    required EducationSessionContext context,
    required int dataVersion,
    required bool isFromLocal,
    required bool isStale,
  }) {
    final ignoreSet = ignoredNames.toSet();
    final unfiltered = <CourseModel>[];
    final visible = <CourseModel>[];

    for (final course in rawServerCourses) {
      if (course.isCustom) {
        continue;
      }
      unfiltered.add(course);
      if (ignoreSet.isEmpty || !ignoreSet.contains(course.courseName)) {
        visible.add(course);
      }
    }

    for (final course in customCourses) {
      unfiltered.add(course);
      visible.add(course);
    }

    return CourseRoundSnapshot(
      rawServerCourses: rawServerCourses,
      customCourses: customCourses,
      unfilteredCourses: unfiltered,
      visibleCourses: visible,
      ignoredNames: ignoredNames,
      context: context,
      dataVersion: dataVersion,
      isFromLocal: isFromLocal,
      isStale: isStale,
    );
  }

  static Future<CourseRoundSnapshot> _readLocalSnapshot({
    required EducationSessionContext captured,
    required int capturedVersion,
  }) async {
    final courseRepo = CourseRepository();
    final rawServerCourses = await courseRepo.getCourses();
    final ignoredNames = await getIgnore();
    final customCourses = _readCustomCoursesFromPrefs();
    return _buildSnapshot(
      rawServerCourses: rawServerCourses,
      customCourses: customCourses,
      ignoredNames: ignoredNames,
      context: captured,
      dataVersion: capturedVersion,
      isFromLocal: true,
      isStale: false,
    );
  }

  static Future<CourseRoundSnapshot> _refreshRoundSnapshot({
    required EducationSessionContext captured,
    UserData? userData,
    CourseRoundSnapshot? fallbackSnapshot,
  }) async {
    final courseRepo = CourseRepository();
    final cookieData = userData ?? await AuthService.getUserData();
    if (cookieData == null) {
      final fallback =
          fallbackSnapshot ??
          await _readLocalSnapshot(
            captured: captured,
            capturedVersion: EducationWriteGuard.dataVersion,
          );
      return CourseRoundSnapshot(
        rawServerCourses: fallback.rawServerCourses,
        customCourses: fallback.customCourses,
        unfilteredCourses: fallback.unfilteredCourses,
        visibleCourses: fallback.visibleCourses,
        ignoredNames: fallback.ignoredNames,
        context: captured,
        dataVersion: fallback.dataVersion,
        isFromLocal: true,
        isStale: fallback.unfilteredCourses.isNotEmpty,
        refreshError: AuthenticationException('没有可用的教务会话'),
      );
    }

    final effectiveContext = captured.studentId.isEmpty
        ? EducationWriteGuard.capture(studentIdOverride: cookieData.studentId)
        : captured;

    if (!EducationWriteGuard.isCurrent(effectiveContext)) {
      return _buildSnapshot(
        rawServerCourses: const <CourseModel>[],
        customCourses: const <CourseModel>[],
        ignoredNames: const <String>[],
        context: effectiveContext,
        dataVersion: EducationWriteGuard.dataVersion,
        isFromLocal: true,
        isStale: true,
      );
    }

    try {
      PerfTracer.increment(PerfCounters.courseRemoteRequest);
      final remoteCourses = await CourseApi.getCourse(
        cookieData.studentId,
        forceRefresh: true,
      );

      final written = await EducationWriteGuard.runGuardedWrite(
        effectiveContext,
        () async {
          await courseRepo.saveCourses(remoteCourses);
          await PrefsService.instance.setString(
            PrefsKeys.IGNORE_DATA,
            jsonEncode({'data': const <String>[]}),
          );
          EducationWriteGuard.bumpDataVersion();
          TaskExecutor.invalidateCache();
        },
      );

      if (!written) {
        AppLogger.info('刷新课程响应已过期（会话或学校已切换），丢弃写入');
        return _buildSnapshot(
          rawServerCourses: const <CourseModel>[],
          customCourses: const <CourseModel>[],
          ignoredNames: const <String>[],
          context: effectiveContext,
          dataVersion: EducationWriteGuard.dataVersion,
          isFromLocal: true,
          isStale: true,
        );
      }

      SharedDataRefresh.courses();
      // 远端成功后直接基于内存结果构造快照，避免回读 Hive 与重复解析 IGNORE_DATA。
      final customCourses = _readCustomCoursesFromPrefs();
      return _buildSnapshot(
        rawServerCourses: remoteCourses,
        customCourses: customCourses,
        ignoredNames: const <String>[],
        context: effectiveContext,
        dataVersion: EducationWriteGuard.dataVersion,
        isFromLocal: false,
        isStale: false,
      );
    } catch (e, stackTrace) {
      AppLogger.error('刷新课程数据失败', error: e, stackTrace: stackTrace);
      if (!EducationWriteGuard.isCurrent(effectiveContext)) {
        return _buildSnapshot(
          rawServerCourses: const <CourseModel>[],
          customCourses: const <CourseModel>[],
          ignoredNames: const <String>[],
          context: effectiveContext,
          dataVersion: EducationWriteGuard.dataVersion,
          isFromLocal: true,
          isStale: true,
        );
      }
      final fallback =
          fallbackSnapshot ??
          await _readLocalSnapshot(
            captured: effectiveContext,
            capturedVersion: EducationWriteGuard.dataVersion,
          );
      return CourseRoundSnapshot(
        rawServerCourses: fallback.rawServerCourses,
        customCourses: fallback.customCourses,
        unfilteredCourses: fallback.unfilteredCourses,
        visibleCourses: fallback.visibleCourses,
        ignoredNames: fallback.ignoredNames,
        context: effectiveContext,
        dataVersion: fallback.dataVersion,
        isFromLocal: true,
        isStale: fallback.unfilteredCourses.isNotEmpty,
        refreshError: e,
      );
    }
  }
}
