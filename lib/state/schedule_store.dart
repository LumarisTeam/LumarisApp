import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/constants/schedule_constants.dart';
import 'package:ios_club_app/core/services/network_exception.dart'
    show ConnectionException, NetworkException;
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/core/utils/perf_tracer.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/core/utils/stale_request_guard.dart';
import 'package:ios_club_app/core/utils/week_start_utils.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/models/course_round_snapshot.dart';
import 'package:ios_club_app/features/education/models/edu_api_codes.dart';
import 'package:ios_club_app/features/education/models/edu_fetch_models.dart';
import 'package:ios_club_app/features/education/models/time_info.dart';
import 'package:ios_club_app/features/education/models/week_info.dart';
import 'package:ios_club_app/features/education/services/course_service.dart';
import 'package:ios_club_app/features/education/services/edu_time_service.dart';
import 'package:ios_club_app/features/education/services/education_write_guard.dart';
import 'package:ios_club_app/features/education/services/warehouse_course_mapper.dart';
import 'package:ios_club_app/features/education/services/warehouse_import_store.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/platform/android/background_service.dart';
import 'package:ios_club_app/platform/ios/background_service.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/course_store.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/school_store.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/user_store.dart';

final scheduleStoreProvider = NotifierProvider<ScheduleStore, ScheduleState>(
  ScheduleStore.new,
);

class ScheduleStore extends Notifier<ScheduleState> {
  List<CourseModel> _allCoursesRemind = [];
  final _refreshGuard = StaleRequestGuard();

  @override
  ScheduleState build() {
    Future<void>.microtask(() async {
      try {
        await initializeData();
      } catch (error, stackTrace) {
        AppLogger.error(
          'Failed to initialize schedule data',
          error: error,
          stackTrace: stackTrace,
        );
        // Set error state so UI knows initialization failed
        state = state.copyWith(isLoading: false);
      }
    });
    return const ScheduleState();
  }

  List<List<CourseModel>> get allCourses => List.unmodifiable(state.allCourses);
  bool get isLoading => state.isLoading;
  int get maxWeek => state.maxWeek;
  int get currentWeek => state.currentWeek;
  int get currentPage => state.currentPage;
  double get height => state.height;
  bool get isYanTa => state.isYanTa;
  bool get showTomorrow => state.showTomorrow;
  bool get isShowTomorrow => ref.read(settingsStoreProvider).isShowTomorrow;
  int get weekNow => state.weekNow;

  int get _weekStartDay =>
      ref.read(schoolStoreProvider).school?.weekStartDay ??
      School.defaultWeekStartDay;

  Future<void> initializeData() async {
    final sessionCtx = EducationWriteGuard.capture();
    try {
      final isLogin = ref.read(userStoreProvider).isLogin;
      if (isLogin) {
        // 登录态使用学校服务端的作息；导入作息只在游客课表下生效。
        TimeService.clearImportedTable();
        // 并行读取教学周与单轮课表快照，消除本地读取与教学周网络等待的串行叠加。
        final results = await Future.wait<Object>([
          EduTimeService.getWeek(weekStartDay: _weekStartDay),
          CourseService.loadRoundSnapshot(policy: FetchPolicy.localFirst),
        ]);
        if (!EducationWriteGuard.isCurrent(sessionCtx)) return;

        final weekData = results[0] as WeekInfo;
        final snapshot = results[1] as CourseRoundSnapshot;
        PerfTracer.mark(PerfStages.scheduleWeekLoaded);
        _handleWeekData(weekData);
        _allCoursesRemind = List<CourseModel>.of(snapshot.unfilteredCourses);
        _applyCourses(snapshot.visibleCourses);
      } else {
        final imported = WarehouseImportStore.read();
        if (imported != null) {
          if (imported.timeSlots.isNotEmpty) {
            TimeService.installImportedSlots(imported.timeSlots);
          }
          // 游客导入课表已有本地学期配置，直接计算教学周，无需等待远端 /Info/Time。
          applyImportedWeekConfig(
            semesterStartDate: imported.config?.semesterStartDate,
            semesterTotalWeeks: imported.config?.semesterTotalWeeks,
            firstDayOfWeek: imported.config?.firstDayOfWeek,
          );
          PerfTracer.mark(PerfStages.scheduleWeekLoaded);
        } else {
          TimeService.clearImportedTable();
          final weekData = await EduTimeService.getWeek(
            weekStartDay: _weekStartDay,
          );
          if (!EducationWriteGuard.isCurrent(sessionCtx)) return;
          PerfTracer.mark(PerfStages.scheduleWeekLoaded);
          _handleWeekData(weekData);
        }
        final guestCourses = await ref
            .read(courseStoreProvider.notifier)
            .loadGuestAndCustomCourses();
        if (!EducationWriteGuard.isCurrent(sessionCtx)) return;
        _allCoursesRemind = guestCourses;
        if (guestCourses.isNotEmpty) {
          _applyCourses(_filterIgnored(guestCourses));
        } else {
          state = state.copyWith(isLoading: false);
        }
      }
      await _loadPreferences();
    } catch (e) {
      AppLogger.debug('初始化课表数据出错: $e');
    }
  }

  /// 从 CourseStore 加载游客课程并应用到课表
  Future<void> loadGuestCourseData() async {
    final guestCourses = await ref
        .read(courseStoreProvider.notifier)
        .loadGuestAndCustomCourses();
    _allCoursesRemind = guestCourses;
    if (guestCourses.isNotEmpty) {
      _applyCourses(_filterIgnored(guestCourses));
    } else {
      state = state.copyWith(allCourses: const [], isLoading: false);
    }
    TaskExecutor.invalidateCache();
    unawaited(_syncHomeWidget());
    await _syncCourseRemindersIfEnabled();
  }

  void _handleWeekData(WeekInfo weekData) {
    final currentWeek = weekData.week;
    state = state.copyWith(
      currentWeek: currentWeek,
      weekNow: currentWeek,
      maxWeek: weekData.maxWeek,
      currentPage: currentWeek <= 0 ? 0 : currentWeek,
    );
  }

  /// 用适配仓库导入的学期配置计算当前周与总周数。
  ///
  /// 游客导入没有西建大的 `/Week` 接口，若不显式设置，`currentWeek` 会停在 0，
  /// 课表只能显示「全部课程」而无法按周切换。这里用开学日期算周次；日期缺失或
  /// 早于开学时回退到第 1 周，并用学期总周数作为上界。
  void applyImportedWeekConfig({
    String? semesterStartDate,
    int? semesterTotalWeeks,
    int? firstDayOfWeek,
  }) {
    final total = (semesterTotalWeeks ?? WarehouseCourseMapper.defaultWeeks)
        .clamp(1, 60);
    final weekStartDay = firstDayOfWeek ?? _weekStartDay;
    var current = 1;

    final start = semesterStartDate == null
        ? null
        : DateTime.tryParse(semesterStartDate);
    if (start != null) {
      final now = DateTime.now();
      final startWeek = WeekStartUtils.getWeekStart(start, weekStartDay);
      final currentWeekStart = WeekStartUtils.getWeekStart(now, weekStartDay);
      current = WeekStartUtils.weeksBetween(startWeek, currentWeekStart) + 1;
      current = current.clamp(1, total);
    }

    state = state.copyWith(
      currentWeek: current,
      weekNow: current,
      maxWeek: total,
      currentPage: current,
    );

    if (_allCoursesRemind.isNotEmpty) {
      _applyCourses(_filterIgnored(_allCoursesRemind));
    }
  }

  Future<void> getRemindCourses() async {
    _allCoursesRemind = await CourseService.getAllCourse(isNeedIgnore: false);
  }

  /// 按当前忽略名单重新过滤课表。
  ///
  /// 依据是内存里的未过滤快照，不读 prefs——忽略开关刚点下时，落盘可能还没
  /// 完成。
  Future<void> refreshCourseData() async {
    // 快照只有校内账号登录后由 getRemindCourses() 填充。游客、以及初始化还
    // 没跑完时它是空的，不能当成“一门课都没有”，否则会把整张课表清空。
    if (_allCoursesRemind.isEmpty) {
      await refreshLocalCourses();
      return;
    }

    _applyCourses(_filterIgnored(_allCoursesRemind));
    TaskExecutor.invalidateCache();
    unawaited(_syncHomeWidget());
    await _syncCourseRemindersIfEnabled();
  }

  List<CourseModel> _filterIgnored(List<CourseModel> courses) {
    final ignoreCourses = ref.read(courseStoreProvider).ignoreCourses;
    if (ignoreCourses.isEmpty) return courses;

    return courses
        .where((course) => !ignoreCourses.contains(course.courseName))
        .toList();
  }

  /// 单遍按周次建桶分组。
  ///
  /// - 第 0 项保留全量课程与原始顺序；
  /// - 1..maxWeek 按课程有效周次填充，去重同一课程中的重复周次并忽略越界周；
  /// - 复杂度由 O(maxWeek × N × W) 降至 O(N × W)。
  static List<List<CourseModel>> groupCoursesByWeek(
    List<CourseModel> courses,
    int maxWeek,
  ) {
    final safeMaxWeek = maxWeek < 0 ? 0 : maxWeek;
    final buckets = List<List<CourseModel>>.generate(
      safeMaxWeek + 1,
      (i) => i == 0 ? List<CourseModel>.of(courses) : <CourseModel>[],
    );
    if (safeMaxWeek == 0 || courses.isEmpty) {
      return buckets;
    }

    for (final course in courses) {
      final weeks = course.weekIndexes;
      if (weeks.isEmpty) continue;
      final seen = <int>{};
      for (final week in weeks) {
        if (week >= 1 && week <= safeMaxWeek && seen.add(week)) {
          buckets[week].add(course);
        }
      }
    }
    return buckets;
  }

  void _applyCourses(List<CourseModel> courses) {
    var isYanTa = state.isYanTa;
    if (courses.isNotEmpty) {
      final firstCourse = courses[0];
      isYanTa =
          !(firstCourse.campus == '草堂校区' ||
              (firstCourse.room.length >= 2 &&
                  firstCourse.room.startsWith('草堂')));
    }

    state = state.copyWith(
      allCourses: groupCoursesByWeek(courses, state.maxWeek),
      isYanTa: isYanTa,
      isLoading: false,
    );
    PerfTracer.mark(PerfStages.scheduleCoursesPublished, overwrite: true);
  }

  Future<void> _loadPreferences() async {
    final courseSize = PrefsService.instance.getDouble(PrefsKeys.COURSE_SIZE);

    if (courseSize != null && courseSize != 0) {
      state = state.copyWith(
        height: courseSize.clamp(
          ScheduleConstants.minGridHeight,
          ScheduleConstants.maxGridHeight,
        ),
      );
    }
  }

  Future<void> refreshCourses() async {
    final requestId = _refreshGuard.beginRequest();
    final sessionCtx = EducationWriteGuard.capture();
    PerfTracer.mark(PerfStages.scheduleRefreshStart, overwrite: true);
    AppLogger.debug('[ScheduleStore] 开始刷新课程');
    state = state.copyWith(isLoading: true, lastRefresh: null);
    try {
      AppLogger.debug('[ScheduleStore] 并行请求学期时间与课表快照');

      // /Info/Time 与 /Course 互不依赖且 EduHttpClient 内部已串行化 401 重登录，
      // 本科与研究生模式均支持这两个接口，可安全并行。
      final results = await Future.wait<Object>([
        EduTimeService.getTimeInfo(policy: FetchPolicy.refresh),
        CourseService.loadRoundSnapshot(policy: FetchPolicy.refresh).timeout(
          const Duration(seconds: 20),
          onTimeout: () {
            AppLogger.warning('[ScheduleStore] 刷新课程超时');
            throw TimeoutException('刷新课程超时');
          },
        ),
      ]);

      if (!_refreshGuard.isCurrent(requestId) ||
          !EducationWriteGuard.isCurrent(sessionCtx)) {
        return;
      }

      final timeInfo = results[0] as TimeInfo;
      final snapshot = results[1] as CourseRoundSnapshot;
      AppLogger.debug('[ScheduleStore] 远端学期与课表快照获取完成');

      final weekData = EduTimeService.computeWeekFromTimeInfo(
        timeInfo,
        weekStartDay: _weekStartDay,
      );
      _handleWeekData(weekData);

      // 单轮快照同时供给未过滤提醒列表、CourseStore 与可见课表，消除重复读盘与解析。
      _allCoursesRemind = List<CourseModel>.of(snapshot.unfilteredCourses);
      ref
          .read(courseStoreProvider.notifier)
          .applyLoadedCourses(snapshot.rawServerCourses);
      _applyCourses(snapshot.visibleCourses);
      final refreshError = snapshot.refreshError;
      state = state.copyWith(
        lastRefresh: refreshError == null
            ? ScheduleRefreshResult(
                courseCount: snapshot.rawServerCourses.length,
              )
            : ScheduleRefreshResult(error: _refreshErrorOf(refreshError)),
      );
      PerfTracer.mark(
        PerfStages.scheduleRefreshCoursesPublished,
        overwrite: true,
      );

      // 用当轮快照预热 TaskExecutor 缓存，避免小组件与提醒任务再次读盘。
      TaskExecutor.primeCache(
        courses: snapshot.visibleCourses,
        time: timeInfo,
        weekStartDay: _weekStartDay,
        sessionEpoch: sessionCtx.epoch,
      );

      await _syncHomeWidget();
      await TaskExecutor.checkAndSendCourseReminder(force: true);
      PerfTracer.mark(PerfStages.scheduleRefreshDone, overwrite: true);
      AppLogger.debug('[ScheduleStore] 小组件同步与通知安排完成');

      if (refreshError == null) {
        AppLogger.debug('[ScheduleStore] 刷新课程成功');
      } else {
        AppLogger.warning('[ScheduleStore] 刷新课程失败，已回退本地数据');
      }
    } on TimeoutException catch (e) {
      if (!_refreshGuard.isCurrent(requestId) ||
          !EducationWriteGuard.isCurrent(sessionCtx)) {
        return;
      }
      AppLogger.warning('[ScheduleStore] 刷新课程超时: $e');
      state = state.copyWith(
        lastRefresh: const ScheduleRefreshResult(
          error: ScheduleRefreshError.timeout,
        ),
      );
      rethrow;
    } catch (e, stackTrace) {
      if (!_refreshGuard.isCurrent(requestId) ||
          !EducationWriteGuard.isCurrent(sessionCtx)) {
        return;
      }
      AppLogger.error(
        '[ScheduleStore] 刷新课程失败',
        error: e,
        stackTrace: stackTrace,
      );
      state = state.copyWith(
        lastRefresh: ScheduleRefreshResult(error: _refreshErrorOf(e)),
      );
      rethrow;
    } finally {
      if (_refreshGuard.isCurrent(requestId)) {
        AppLogger.debug('[ScheduleStore] 设置 isLoading = false');
        state = state.copyWith(isLoading: false);
      }
    }
  }

  static ScheduleRefreshError _refreshErrorOf(Object error) {
    if (error is TimeoutException) return ScheduleRefreshError.timeout;
    if (error is ConnectionException) return ScheduleRefreshError.network;
    if (error is! NetworkException) return ScheduleRefreshError.unknown;

    return switch (error.apiCode) {
      EduApiCodes.authFailed => ScheduleRefreshError.auth,
      EduApiCodes.internalError ||
      EduApiCodes.upstreamError ||
      EduApiCodes.dataFetchFailed => ScheduleRefreshError.server,
      _ => switch (error.statusCode) {
        401 || 403 => ScheduleRefreshError.auth,
        408 => ScheduleRefreshError.timeout,
        int() && >= 500 => ScheduleRefreshError.server,
        _ => ScheduleRefreshError.unknown,
      },
    };
  }

  Future<void> refreshLocalCourses() async {
    final sessionCtx = EducationWriteGuard.capture();
    state = state.copyWith(isLoading: true);
    try {
      if (ref.read(userStoreProvider).isLogin) {
        final snapshot = await CourseService.loadRoundSnapshot(
          policy: FetchPolicy.localFirst,
        );
        if (!EducationWriteGuard.isCurrent(sessionCtx)) return;
        _allCoursesRemind = List<CourseModel>.of(snapshot.unfilteredCourses);
        _applyCourses(snapshot.visibleCourses);
        TaskExecutor.invalidateCache();
        unawaited(_syncHomeWidget());
        await _syncCourseRemindersIfEnabled();
      } else {
        await loadGuestCourseData();
      }
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> _syncCourseRemindersIfEnabled() async {
    if (!ref.read(settingsStoreProvider).isRemind) {
      return;
    }
    try {
      await TaskExecutor.checkAndSendCourseReminder(force: true);
    } catch (e) {
      AppLogger.warning('[ScheduleStore] 同步课程提醒排期失败', error: e);
    }
  }

  Future<void> _syncHomeWidget() async {
    try {
      if (PlatformUtils.isAndroid) {
        await BackgroundService.updateWidget();
      } else if (PlatformUtils.isIOS) {
        await IOSBackgroundService.updateWidget();
      }
    } catch (e) {
      AppLogger.warning('[ScheduleStore] 同步小组件失败', error: e);
    }
  }

  void jumpToPage(int page) {
    var nextPage = page;
    if (nextPage < 0) {
      nextPage = state.maxWeek;
    } else if (nextPage > state.maxWeek) {
      nextPage = 0;
    }
    state = state.copyWith(currentPage: nextPage);
  }

  /// 只更新内存中的格子高度，用于个性化页滑杆拖动时的实时预览。
  void previewCourseHeight(double value) {
    state = state.copyWith(
      height: value.clamp(
        ScheduleConstants.minGridHeight,
        ScheduleConstants.maxGridHeight,
      ),
    );
  }

  /// 更新并持久化格子高度。
  Future<void> commitCourseHeight(double value) async {
    previewCourseHeight(value);
    await PrefsService.instance.setDouble(PrefsKeys.COURSE_SIZE, state.height);
  }

  Future<void> setCourseHeight(double value) => commitCourseHeight(value);

  void setCurrentPage(int page) {
    state = state.copyWith(currentPage: page);
  }

  ({bool showTomorrow, List<CourseModel> courses}) getHomeCourses({
    required bool showTomorrow,
  }) {
    final now = DateTime.now();
    final weekDay = now.weekday;
    var isShowingTomorrow = false;

    final weekIndex = state.currentWeek;

    if (weekIndex < 0 || weekIndex >= state.allCourses.length) {
      return (showTomorrow: false, courses: <CourseModel>[]);
    }

    // Index 0 is the unfiltered "all schedules" bucket, not a real semester
    // week. Never use it for today's courses, otherwise pre-semester dates can
    // leak courses from the all-schedules view into the home page.
    var filteredCourses = weekIndex == 0
        ? <CourseModel>[]
        : state.allCourses[weekIndex]
              .where(
                (course) =>
                    course.weekIndexes.contains(weekIndex) &&
                    course.weekday == weekDay,
              )
              .toList();

    filteredCourses = filteredCourses.where((course) {
      // 雁塔 5、6 节等节次在作息表里没有时间，无法判断是否结束时保留课程。
      final end = TimeService.getStartAndEnd(
        course,
        date: now,
      ).endDateTime(now);
      return end == null || now.isBefore(end);
    }).toList();

    filteredCourses = CourseModel.mergeSameNameCourses(filteredCourses)
      ..sort((a, b) => a.startUnit.compareTo(b.startUnit));

    if (showTomorrow && filteredCourses.isEmpty) {
      final tomorrow = now.add(const Duration(days: 1));
      var tomorrowWeekDay = tomorrow.weekday;
      if (tomorrowWeekDay > 7) {
        tomorrowWeekDay = 1;
      }

      final todayWeekStart = WeekStartUtils.getWeekStart(now, _weekStartDay);
      final tomorrowWeekStart = WeekStartUtils.getWeekStart(
        tomorrow,
        _weekStartDay,
      );
      final targetWeek = tomorrowWeekStart == todayWeekStart
          ? weekIndex
          : weekIndex + 1;

      if (targetWeek > 0 && targetWeek < state.allCourses.length) {
        final courses = state.allCourses[targetWeek];
        isShowingTomorrow = true;
        filteredCourses = courses
            .where((course) => course.weekday == tomorrowWeekDay)
            .toList();
        filteredCourses = CourseModel.mergeSameNameCourses(filteredCourses)
          ..sort((a, b) => a.startUnit.compareTo(b.startUnit));
      }
    }

    return (showTomorrow: isShowingTomorrow, courses: filteredCourses);
  }

  void clean() {
    _refreshGuard.beginRequest();
    _allCoursesRemind = [];
    state = state.copyWith(allCourses: const []);
  }
}
