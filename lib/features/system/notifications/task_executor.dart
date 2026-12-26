import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:ios_club_app/core/models/schedule_item.dart';
import 'package:ios_club_app/core/services/hive_manager.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/schedule_time_service.dart';
import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/core/utils/perf_tracer.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/features/basic/services/school_config_cache.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/models/time_info.dart';
import 'package:ios_club_app/features/education/services/course_service.dart';
import 'package:ios_club_app/features/education/services/edu_time_service.dart';
import 'package:ios_club_app/features/education/services/warehouse_import_store.dart';
import 'package:ios_club_app/features/system/notifications/course_reminder_helper.dart';
import 'package:ios_club_app/features/system/notifications/notification_service.dart';
import 'package:ios_club_app/features/system/widget_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 任务执行器内存缓存的只读诊断摘要。
class TaskExecutorCacheSummary {
  const TaskExecutorCacheSummary({
    required this.hasCachedCourses,
    required this.cachedCourseCount,
    required this.hasCachedTime,
    required this.cachedWeekStartDay,
    required this.cacheTimestamp,
    required this.cachedSessionEpoch,
    required this.cachedDataVersion,
    required this.cacheValid,
    required this.dataVersion,
    required this.lastSucceededWidgetVersion,
    required this.pendingReminder,
    required this.pendingReminderForce,
    required this.pendingWidgetAll,
    required this.pendingWidgetToday,
    required this.pendingWidgetTodayAndTomorrow,
    required this.isDraining,
  });

  final bool hasCachedCourses;
  final int? cachedCourseCount;
  final bool hasCachedTime;
  final int cachedWeekStartDay;
  final DateTime? cacheTimestamp;
  final int? cachedSessionEpoch;
  final int? cachedDataVersion;
  final bool cacheValid;
  final int dataVersion;
  final int? lastSucceededWidgetVersion;
  final bool pendingReminder;
  final bool pendingReminderForce;
  final bool pendingWidgetAll;
  final bool pendingWidgetToday;
  final bool pendingWidgetTodayAndTomorrow;
  final bool isDraining;

  Map<String, Object?> toJson() => <String, Object?>{
    'hasCachedCourses': hasCachedCourses,
    'cachedCourseCount': cachedCourseCount,
    'hasCachedTime': hasCachedTime,
    'cachedWeekStartDay': cachedWeekStartDay,
    'cacheTimestamp': cacheTimestamp?.toIso8601String(),
    'cachedSessionEpoch': cachedSessionEpoch,
    'cachedDataVersion': cachedDataVersion,
    'cacheValid': cacheValid,
    'dataVersion': dataVersion,
    'lastSucceededWidgetVersion': lastSucceededWidgetVersion,
    'pendingReminder': pendingReminder,
    'pendingReminderForce': pendingReminderForce,
    'pendingWidgetAll': pendingWidgetAll,
    'pendingWidgetToday': pendingWidgetToday,
    'pendingWidgetTodayAndTomorrow': pendingWidgetTodayAndTomorrow,
    'isDraining': isDraining,
  };
}

/// 任务执行器 - 实际的业务逻辑
@pragma('vm:entry-point')
class TaskExecutor {
  /// 串行调度状态：提醒与小组件分别登记待办，避免互相跳过。
  static bool _isDraining = false;
  static bool _pendingReminder = false;
  static bool _pendingReminderForce = false;
  static bool _pendingWidgetAll = false;
  static bool _pendingWidgetToday = false;
  static bool _pendingWidgetTodayAndTomorrow = false;

  static final List<Completer<void>> _reminderWaiters = <Completer<void>>[];
  static final List<Completer<void>> _widgetWaiters = <Completer<void>>[];

  /// 数据版本号：课程、作息、忽略名单、自定义、导入或身份变化时递增。
  static int _dataVersion = 0;

  /// 最近一次成功写入小组件时对应的数据版本（失败不更新，以便补跑）。
  static int? _lastSucceededWidgetVersion;

  /// 最近一次完成课程提醒排期时的数据版本、提前量、日期及空课表日期缓存。
  static int? _lastReminderSyncedVersion;
  static int? _lastReminderAdvanceMinutes;
  static String? _lastReminderDateKey;
  static String? _lastEmptyReminderDateKey;

  /// 缓存的课程数据
  static List<CourseModel>? _cachedCourses;
  static TimeInfo? _cachedTime;
  static int _cachedWeekStartDay = DateTime.sunday;
  static DateTime? _cacheTimestamp;
  static int? _cachedSessionEpoch;
  static int? _cachedDataVersion;

  /// 缓存有效期（5分钟）
  static const Duration _cacheValidDuration = Duration(minutes: 5);

  /// 测试钩子（仅用于单元测试确定性验证并发、失败补跑和强制提醒）。
  @visibleForTesting
  static Future<void> Function()? debugBeforeExecuteHook;

  @visibleForTesting
  static Future<void> Function()? debugReminderExecutorOverride;

  @visibleForTesting
  static Future<bool> Function()? debugWidgetExecutorOverride;

  /// 当前数据版本。
  static int get dataVersion => _dataVersion;

  /// 只读诊断摘要：不读取新数据、不改变缓存或调度状态。
  static TaskExecutorCacheSummary get diagnosticCacheSummary {
    return TaskExecutorCacheSummary(
      hasCachedCourses: _cachedCourses != null,
      cachedCourseCount: _cachedCourses?.length,
      hasCachedTime: _cachedTime != null,
      cachedWeekStartDay: _cachedWeekStartDay,
      cacheTimestamp: _cacheTimestamp,
      cachedSessionEpoch: _cachedSessionEpoch,
      cachedDataVersion: _cachedDataVersion,
      cacheValid: _isCacheValid(),
      dataVersion: _dataVersion,
      lastSucceededWidgetVersion: _lastSucceededWidgetVersion,
      pendingReminder: _pendingReminder,
      pendingReminderForce: _pendingReminderForce,
      pendingWidgetAll: _pendingWidgetAll,
      pendingWidgetToday: _pendingWidgetToday,
      pendingWidgetTodayAndTomorrow: _pendingWidgetTodayAndTomorrow,
      isDraining: _isDraining,
    );
  }

  /// 检查缓存是否有效
  static bool _isCacheValid() {
    if (_cachedCourses == null ||
        _cachedTime == null ||
        _cacheTimestamp == null) {
      return false;
    }
    if (_cachedSessionEpoch != AuthSessionGuard.epoch ||
        _cachedDataVersion != _dataVersion) {
      return false;
    }
    return DateTime.now().difference(_cacheTimestamp!) < _cacheValidDuration;
  }

  /// 使任务执行器缓存失效（课程、忽略名单、自定义、作息或身份变化时调用）。
  static void invalidateCache({bool clearSyncedVersion = true}) {
    _dataVersion++;
    _cachedCourses = null;
    _cachedTime = null;
    _cacheTimestamp = null;
    _cachedSessionEpoch = null;
    _cachedDataVersion = null;
    if (clearSyncedVersion) {
      _lastSucceededWidgetVersion = null;
      _lastReminderSyncedVersion = null;
      _lastEmptyReminderDateKey = null;
    }
  }

  /// 清空内存缓存（登出后调用）。
  ///
  /// 否则缓存有效期内的下一次任务会拿旧课程重新排通知、刷新小组件，
  /// 把登出时清掉的数据又写回来。
  static void clearCache() {
    invalidateCache(clearSyncedVersion: true);
  }

  /// 用当轮已读取的课程与学期时间预热缓存，避免刷新后重复读盘。
  static void primeCache({
    required List<CourseModel> courses,
    required TimeInfo time,
    required int weekStartDay,
    int? sessionEpoch,
  }) {
    final epoch = sessionEpoch ?? AuthSessionGuard.epoch;
    if (!AuthSessionGuard.isCurrent(epoch)) return;
    _dataVersion++;
    _cachedCourses = List<CourseModel>.unmodifiable(courses);
    _cachedTime = time;
    _cachedWeekStartDay = weekStartDay;
    _cacheTimestamp = DateTime.now();
    _cachedSessionEpoch = epoch;
    _cachedDataVersion = _dataVersion;
    _lastSucceededWidgetVersion = null;
    _lastReminderSyncedVersion = null;
    _lastEmptyReminderDateKey = null;
  }

  /// 重置测试状态。
  @visibleForTesting
  static void resetForTest() {
    _isDraining = false;
    _pendingReminder = false;
    _pendingReminderForce = false;
    _pendingWidgetAll = false;
    _pendingWidgetToday = false;
    _pendingWidgetTodayAndTomorrow = false;
    _reminderWaiters.clear();
    _widgetWaiters.clear();
    _dataVersion = 0;
    _lastSucceededWidgetVersion = null;
    _lastReminderSyncedVersion = null;
    _lastReminderAdvanceMinutes = null;
    _lastReminderDateKey = null;
    _lastEmptyReminderDateKey = null;
    _cachedCourses = null;
    _cachedTime = null;
    _cacheTimestamp = null;
    _cachedSessionEpoch = null;
    _cachedDataVersion = null;
    _backgroundInitialized = false;
    debugBeforeExecuteHook = null;
    debugReminderExecutorOverride = null;
    debugWidgetExecutorOverride = null;
  }

  /// 判断当前持久化上下文是否仍有有效账号或游客/导入课表（后台 isolate 独立核对）。
  static bool _hasPersistedScheduleContext() {
    final prefs = PrefsService.instance;
    final userData = prefs.getString(PrefsKeys.USER_DATA);
    if (userData != null && userData.isNotEmpty) return true;
    final guestCourses = prefs.getString(PrefsKeys.GUEST_COURSE_DATA);
    if (guestCourses != null && guestCourses.isNotEmpty) return true;
    final customCourses = prefs.getString(PrefsKeys.CUSTOM_COURSE_DATA);
    if (customCourses != null && customCourses.isNotEmpty) return true;
    return WarehouseImportStore.read() != null;
  }

  /// 预加载数据到缓存
  static Future<void> _preloadData() async {
    if (_isCacheValid()) {
      _cachedWeekStartDay = SchoolConfigCache.readWeekStartDay();
      return;
    }

    final capturedEpoch = AuthSessionGuard.epoch;
    final capturedVersion = _dataVersion;

    try {
      // 并行获取课程和时间数据
      final results =
          await Future.wait([
            CourseService.getAllCourse(),
            EduTimeService.getTime(),
          ]).timeout(
            const Duration(seconds: 30),
            onTimeout: () {
              throw TimeoutException('预加载数据超时');
            },
          );

      // 异步返回后核对身份代次与数据版本，防止过期结果回写缓存
      if (!AuthSessionGuard.isCurrent(capturedEpoch) ||
          capturedVersion != _dataVersion) {
        AppLogger.debug('后台任务预加载结果已过期，丢弃');
        return;
      }

      var loadedCourses = results[0] as List<CourseModel>;
      final loadedTime = results[1] as TimeInfo;

      // 游客/导入课表模式下，课程保存在 GUEST_COURSE_DATA 而非 Hive 仓库，需一并载入并按忽略名单过滤
      final prefs = PrefsService.instance;
      final hasLoginUser =
          (prefs.getString(PrefsKeys.USER_DATA) ?? '').isNotEmpty;
      if (!hasLoginUser) {
        final guestCourses = _readGuestCoursesFromPrefs();
        if (guestCourses.isNotEmpty) {
          final ignoreSet = (await CourseService.getIgnore()).toSet();
          final customCourses = loadedCourses
              .where((course) => course.isCustom)
              .toList();
          final visibleGuest = guestCourses
              .where(
                (course) =>
                    !course.isCustom && !ignoreSet.contains(course.courseName),
              )
              .toList();
          loadedCourses = <CourseModel>[...visibleGuest, ...customCourses];
        }
      }

      _cachedCourses = loadedCourses;
      _cachedTime = loadedTime;
      _cachedWeekStartDay = loadedTime.extra?['imported'] == '1'
          ? (WarehouseImportStore.read()?.config?.firstDayOfWeek ??
                SchoolConfigCache.readWeekStartDay())
          : SchoolConfigCache.readWeekStartDay();
      _cacheTimestamp = DateTime.now();
      _cachedSessionEpoch = capturedEpoch;
      _cachedDataVersion = capturedVersion;
      AppLogger.debug('后台任务数据预加载完成');
    } catch (e) {
      AppLogger.debug('预加载数据失败: $e');
      // 不再清空缓存，以便在离线或弱网环境下仍能使用旧缓存更新小组件
    }
  }

  static List<CourseModel> _readGuestCoursesFromPrefs() {
    final raw = PrefsService.instance.getString(PrefsKeys.GUEST_COURSE_DATA);
    if (raw == null || raw.isEmpty) {
      return const <CourseModel>[];
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => CourseModel.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      AppLogger.debug('解析游客课程数据失败: $e');
      return const <CourseModel>[];
    }
  }

  /// 从缓存获取今日或明日课程
  static (bool, List<CourseModel>) _getTodayOrTomorrowCourseFromCache({
    bool isTomorrow = false,
  }) {
    if (_cachedCourses == null || _cachedTime == null) {
      return (false, <CourseModel>[]);
    }

    final time = _cachedTime!;
    final now = CourseReminderHelper.campusWallClockNow();
    if (time.startTime == null) {
      return (false, <CourseModel>[]);
    }

    final startTime = DateTime.parse(time.startTime!);
    var weekNow = EduTimeService.getWeekIndexByStartTime(
      now,
      startTime,
      weekStartDay: _cachedWeekStartDay,
    );
    var filteredCourses = _cachedCourses!.where((course) {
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
      if (isTomorrow) {
        final tomorrow = DateTime(now.year, now.month, now.day + 1);
        var weekTomorrow = EduTimeService.getWeekIndexByStartTime(
          tomorrow,
          startTime,
          weekStartDay: _cachedWeekStartDay,
        );
        var tomorrowWeekday = tomorrow.weekday;

        filteredCourses = _cachedCourses!.where((course) {
          return course.weekIndexes.contains(weekTomorrow) &&
              course.weekday == tomorrowWeekday;
        }).toList();
        filteredCourses = _mergeAndSortCourses(filteredCourses);
        return (true, filteredCourses);
      } else {
        return (false, filteredCourses);
      }
    }

    filteredCourses = _mergeAndSortCourses(filteredCourses);
    return (false, filteredCourses);
  }

  /// 从缓存获取今日和明日课程
  static Map<String, List<CourseModel>> _getTodayAndTomorrowCoursesFromCache() {
    if (_cachedCourses == null || _cachedTime == null) {
      return {'today': <CourseModel>[], 'tomorrow': <CourseModel>[]};
    }

    final time = _cachedTime!;
    final now = CourseReminderHelper.campusWallClockNow();

    if (time.startTime == null) {
      return {'today': <CourseModel>[], 'tomorrow': <CourseModel>[]};
    }

    final startTime = DateTime.parse(time.startTime!);
    var weekNow = EduTimeService.getWeekIndexByStartTime(
      now,
      startTime,
      weekStartDay: _cachedWeekStartDay,
    );

    // 获取今天的课程
    var todayCourses = _cachedCourses!.where((course) {
      return course.weekIndexes.contains(weekNow) &&
          course.weekday == now.weekday;
    }).toList();

    // 过滤掉已经结束的课程
    todayCourses = todayCourses.where((course) {
      final end = TimeService.getStartAndEnd(
        course,
        date: now,
      ).endDateTime(now);
      return end == null || now.isBefore(end);
    }).toList();

    todayCourses = _mergeAndSortCourses(todayCourses);

    // 计算明天日期和周数
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    var weekTomorrow = EduTimeService.getWeekIndexByStartTime(
      tomorrow,
      startTime,
      weekStartDay: _cachedWeekStartDay,
    );
    var tomorrowWeekday = tomorrow.weekday;

    // 获取明天的课程
    var tomorrowCourses = _cachedCourses!.where((course) {
      return course.weekIndexes.contains(weekTomorrow) &&
          course.weekday == tomorrowWeekday;
    }).toList();

    tomorrowCourses = _mergeAndSortCourses(tomorrowCourses);

    return {'today': todayCourses, 'tomorrow': tomorrowCourses};
  }

  /// 确保后台环境已初始化（防重复调用）
  static bool _backgroundInitialized = false;

  static Future<void> _ensureInitialized() async {
    if (_backgroundInitialized) return;
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    await HiveManager.init();
    await PrefsService.init();
    // 后台 isolate 不共享内存，课程提醒/小组件要自己装载一次作息表
    await ScheduleTimeService.ensureLoaded();
    _backgroundInitialized = true;
  }

  static Future<void> checkAndSendCourseReminder({bool force = false}) async {
    await _ensureInitialized();

    _pendingReminder = true;
    if (force) {
      _pendingReminderForce = true;
    }

    final waiter = Completer<void>();
    _reminderWaiters.add(waiter);
    _scheduleDrain();
    return waiter.future;
  }

  @pragma('vm:entry-point')
  static Future<void> updateWidget({bool force = false}) async {
    await _ensureInitialized();

    // 仅当同一数据版本已成功同步、且队列中无新版本待办时合并重复触发；
    // 失败或版本变更时必须允许补跑。
    if (!force &&
        !_isDraining &&
        !_pendingWidgetAll &&
        _lastSucceededWidgetVersion == _dataVersion) {
      AppLogger.debug('小组件已同步至当前数据版本($_dataVersion)，跳过重复更新');
      return;
    }

    _pendingWidgetAll = true;
    final waiter = Completer<void>();
    _widgetWaiters.add(waiter);
    _scheduleDrain();
    return waiter.future;
  }

  static void _scheduleDrain() {
    if (_isDraining) return;
    _isDraining = true;
    unawaited(_drainQueue());
  }

  static Future<void> _drainQueue() async {
    try {
      while (_pendingReminder ||
          _pendingWidgetAll ||
          _pendingWidgetToday ||
          _pendingWidgetTodayAndTomorrow) {
        if (_pendingReminder) {
          final force = _pendingReminderForce;
          _pendingReminder = false;
          _pendingReminderForce = false;
          final waiters = List<Completer<void>>.of(_reminderWaiters);
          _reminderWaiters.clear();
          try {
            await _runCourseReminder(force: force);
          } catch (e) {
            AppLogger.debug('课程提醒任务异常: $e');
          } finally {
            for (final w in waiters) {
              if (!w.isCompleted) w.complete();
            }
          }
        }

        if (_pendingWidgetAll ||
            _pendingWidgetToday ||
            _pendingWidgetTodayAndTomorrow) {
          final runAll = _pendingWidgetAll;
          final runToday = _pendingWidgetToday;
          final runTodayAndTomorrow = _pendingWidgetTodayAndTomorrow;
          _pendingWidgetAll = false;
          _pendingWidgetToday = false;
          _pendingWidgetTodayAndTomorrow = false;
          final waiters = List<Completer<void>>.of(_widgetWaiters);
          _widgetWaiters.clear();
          try {
            final runVersion = _dataVersion;
            final succeeded = await _runWidgetUpdate(
              runAll: runAll,
              runToday: runToday,
              runTodayAndTomorrow: runTodayAndTomorrow,
            );
            if (succeeded && runAll && runVersion == _dataVersion) {
              _lastSucceededWidgetVersion = runVersion;
            }
          } catch (e) {
            AppLogger.debug('小组件更新任务异常: $e');
          } finally {
            for (final w in waiters) {
              if (!w.isCompleted) w.complete();
            }
          }
        }
      }
    } finally {
      _isDraining = false;
      // 防止竞态下在退出临界区瞬间有新待办入队
      if (_pendingReminder ||
          _pendingWidgetAll ||
          _pendingWidgetToday ||
          _pendingWidgetTodayAndTomorrow) {
        _scheduleDrain();
      }
    }
  }

  static Future<void> _runCourseReminder({required bool force}) async {
    if (debugBeforeExecuteHook != null) {
      await debugBeforeExecuteHook!();
    }
    if (debugReminderExecutorOverride != null) {
      await debugReminderExecutorOverride!();
      return;
    }

    final capturedEpoch = AuthSessionGuard.epoch;
    final runVersion = _dataVersion;
    final prefs = await PrefsService.getInstanceAsync();

    // 检查是否启用提醒；未启用时若仍有遗留排期记录则顺便彻底清掉
    final isReminderEnabled = prefs.getBool(PrefsKeys.IS_REMIND) ?? false;
    if (!isReminderEnabled) {
      if ((prefs.getString(PrefsKeys.COURSE_REMINDER_PLAN) ?? '').isNotEmpty) {
        await NotificationService.instance.ensureInitialized();
        await NotificationService.instance.cancelAllNotifications();
      }
      AppLogger.debug('课程提醒未启用');
      return;
    }

    // 先撤销过期却仍挂在系统里的旧闹钟
    await NotificationService.purgeStaleReminders();

    final campusNow = CourseReminderHelper.nowInCampus();
    final campusToday = DateTime(
      campusNow.year,
      campusNow.month,
      campusNow.day,
    );
    final todayKey = CourseReminderHelper.formatDateKey(campusToday);
    final advance = CourseReminderHelper.normalizeAdvanceMinutes(
      prefs.getInt(PrefsKeys.NOTIFICATION_TIME),
    );

    // 非强制触发（例如频繁前后台切换）时：
    // 仅当今天已排过、数据版本与提前量均未变化，且仍有尚未到点的提醒（或已确认窗口内无课）时跳过。
    // 每天至少重排一次，让滚动窗口随日期前移。
    if (!force &&
        _lastReminderSyncedVersion == runVersion &&
        _lastReminderAdvanceMinutes == advance &&
        _lastReminderDateKey == todayKey) {
      final hasFuture = await NotificationService.hasFutureScheduledReminders(
        nowMs: campusNow.millisecondsSinceEpoch,
      );
      if (hasFuture || _lastEmptyReminderDateKey == todayKey) {
        AppLogger.debug('当前数据版本($runVersion)课程提醒排期仍有效，跳过重复排期');
        return;
      }
    }

    // 预加载数据
    await _preloadData();

    // 写入系统通知前再次校验身份代次与持久化上下文，防止登出后回写旧提醒
    if (!AuthSessionGuard.isCurrent(capturedEpoch) ||
        !_hasPersistedScheduleContext()) {
      AppLogger.debug('会话已变更或已登出，放弃排期课程提醒');
      return;
    }

    // 加载期间用户可能已关闭提醒
    if (await _cancelIfReminderDisabled(prefs)) {
      return;
    }

    // 获取所有课程和时间信息
    if (_cachedCourses == null ||
        _cachedTime == null ||
        _cachedTime!.startTime == null) {
      AppLogger.debug('没有课程或时间信息，跳过排期');
      return;
    }

    final startTime = DateTime.parse(_cachedTime!.startTime!);
    final selection = CourseReminderHelper.selectUpcomingReminders(
      allCourses: _cachedCourses!,
      semesterStartDate: startTime,
      weekStartDay: _cachedWeekStartDay,
      advanceMinutes: advance,
      campusNow: campusNow,
      maxReminders: NotificationService.maxScheduledReminders,
    );

    if (!AuthSessionGuard.isCurrent(capturedEpoch)) {
      return;
    }

    await NotificationService.reconcileReminders(
      selection.reminders,
      advanceMinutes: advance,
      inGraceSchedule: selection.inGraceSchedule,
    );
    // 写入期间关闭提醒时，关闭操作可能已先完成取消，这里补上清理
    if (await _cancelIfReminderDisabled(prefs)) {
      return;
    }
    PerfTracer.increment(PerfCounters.reminderScheduleRun);
    PerfTracer.mark(PerfStages.taskReminderDone, overwrite: true);

    // 写入期间登出或换账号时，同样要清掉刚排好的旧课程
    if (!AuthSessionGuard.isCurrent(capturedEpoch)) {
      await NotificationService.instance.cancelAllNotifications();
      return;
    }

    if (runVersion == _dataVersion) {
      _lastReminderSyncedVersion = runVersion;
      _lastReminderAdvanceMinutes = advance;
      _lastReminderDateKey = todayKey;
      _lastEmptyReminderDateKey = selection.reminders.isEmpty ? todayKey : null;
    }

    await prefs.setString(
      PrefsKeys.LAST_REMIND_DATE,
      selection.targetDate.toIso8601String(),
    );
    AppLogger.debug(
      '课程提醒排期完成, 最近日期=${selection.targetDate.toIso8601String()}, 数量=${selection.reminders.length}',
    );
  }

  /// 提醒已关闭时取消刚排好的通知，返回是否已关闭。
  static Future<bool> _cancelIfReminderDisabled(SharedPreferences prefs) async {
    if (prefs.getBool(PrefsKeys.IS_REMIND) ?? false) return false;
    await NotificationService.instance.cancelAllNotifications();
    AppLogger.debug('排期期间课程提醒已关闭，已取消');
    return true;
  }

  static Future<bool> _runWidgetUpdate({
    required bool runAll,
    required bool runToday,
    required bool runTodayAndTomorrow,
  }) async {
    if (debugBeforeExecuteHook != null) {
      await debugBeforeExecuteHook!();
    }
    if (debugWidgetExecutorOverride != null) {
      return await debugWidgetExecutorOverride!();
    }

    final capturedEpoch = AuthSessionGuard.epoch;

    // 预加载数据（只请求一次）
    await _preloadData();

    // 写入小组件前校验身份代次与持久化上下文，防止登出后把旧课表写回小组件
    if (!AuthSessionGuard.isCurrent(capturedEpoch) ||
        !_hasPersistedScheduleContext()) {
      AppLogger.debug('会话已变更或已登出，放弃小组件更新');
      return false;
    }

    if (PlatformUtils.isIOS && runAll) {
      // iOS 小组件拿整学期快照自行推算时间线，不需要 App 预先筛好当天课程
      return _updateIOSScheduleSnapshot(capturedEpoch: capturedEpoch);
    }

    final futures = <Future<bool>>[];
    if (runAll || runToday) {
      futures.add(_updateTodayWidgetFromCache());
    }
    if (runAll || runTodayAndTomorrow) {
      futures.add(_updateTodayAndTomorrowWidgetFromCache());
    }
    if (futures.isEmpty) return false;
    final results = await Future.wait(futures);
    return results.every((ok) => ok);
  }

  /// 推送整学期课表快照给 iOS 小组件。
  ///
  /// 课程数据拿不到时直接跳过：宁可让小组件继续用上一份快照，也不要用空数据把它刷白。
  static Future<bool> _updateIOSScheduleSnapshot({
    required int capturedEpoch,
  }) async {
    final courses = _cachedCourses;
    if (courses == null) {
      AppLogger.debug('没有课程缓存，跳过 iOS 小组件快照更新');
      return false;
    }
    if (!AuthSessionGuard.isCurrent(capturedEpoch)) {
      return false;
    }

    try {
      final imported = WarehouseImportStore.read();
      final useImported = TimeService.isUsingImportedTable && imported != null;
      final semesterStart = useImported
          ? imported.config?.semesterStartDate
          : _cachedTime?.startTime;
      final semesterEnd = useImported
          ? _importedSemesterEnd(imported)
          : _cachedTime?.endTime;
      await WidgetService.updateScheduleSnapshot(
        courses: courses,
        tables: TimeService.tables,
        semesterStart: semesterStart,
        semesterEnd: semesterEnd,
        weekStartDay: _cachedWeekStartDay,
      );
      PerfTracer.increment(PerfCounters.widgetSnapshotWrite);
      PerfTracer.mark(PerfStages.taskWidgetDone, overwrite: true);
      AppLogger.debug('iOS 小组件课表快照更新成功');
      return true;
    } catch (e) {
      AppLogger.debug('更新 iOS 小组件课表快照失败: $e');
      return false;
    }
  }

  /// 适配仓库只下发开学日期和总周数，这里补出结束日期给小组件。
  static String? _importedSemesterEnd(WarehouseImportedTimetable imported) {
    final start = imported.config?.semesterStartDate;
    final startDate = start == null ? null : DateTime.tryParse(start);
    if (startDate == null) return null;
    final totalWeeks = imported.config?.semesterTotalWeeks ?? 20;
    final end = startDate.add(Duration(days: totalWeeks * 7 - 1));
    final month = end.month.toString().padLeft(2, '0');
    final day = end.day.toString().padLeft(2, '0');
    return '${end.year.toString().padLeft(4, '0')}-$month-$day';
  }

  /// 从缓存更新今日课程小组件
  static Future<bool> _updateTodayWidgetFromCache() async {
    try {
      final (_, courses) = _getTodayOrTomorrowCourseFromCache(
        isTomorrow: false,
      );

      if (courses.isNotEmpty) {
        final scheduleItems = _convertToScheduleItems(courses);
        await WidgetService.updateTodayCourses(scheduleItems);
        AppLogger.debug('今日课程小组件更新成功');
      } else {
        await WidgetService.updateTodayCourses([]);
        AppLogger.debug('今日无课，小组件已更新');
      }
      PerfTracer.increment(PerfCounters.widgetSnapshotWrite);
      PerfTracer.mark(PerfStages.taskWidgetDone, overwrite: true);
      return true;
    } catch (e) {
      AppLogger.debug('更新今日课程小组件失败: $e');
      return false;
    }
  }

  /// 从缓存更新近日课程小组件
  static Future<bool> _updateTodayAndTomorrowWidgetFromCache() async {
    try {
      final courses = _getTodayAndTomorrowCoursesFromCache();

      Map<String, List<ScheduleItem>> scheduleItems = {};
      scheduleItems['today'] = _convertToScheduleItems(courses['today']!);
      scheduleItems['tomorrow'] = _convertToScheduleItems(courses['tomorrow']!);
      await WidgetService.updateTodayAndTomorrowCourses(scheduleItems);
      PerfTracer.increment(PerfCounters.widgetSnapshotWrite);
      PerfTracer.mark(PerfStages.taskWidgetDone, overwrite: true);
      AppLogger.debug('近日课程小组件更新成功');
      return true;
    } catch (e) {
      AppLogger.debug('更新近日课程小组件失败: $e');
      return false;
    }
  }

  /// 更新今日课程小组件（公开方法，用于外部调用）
  @pragma('vm:entry-point')
  static Future<void> updateTodayWidget() async {
    await _ensureInitialized();
    _pendingWidgetToday = true;
    final waiter = Completer<void>();
    _widgetWaiters.add(waiter);
    _scheduleDrain();
    return waiter.future;
  }

  /// 更新近日课程小组件（公开方法，用于外部调用）
  @pragma('vm:entry-point')
  static Future<void> updateTodayAndTomorrowWidget() async {
    await _ensureInitialized();
    _pendingWidgetTodayAndTomorrow = true;
    final waiter = Completer<void>();
    _widgetWaiters.add(waiter);
    _scheduleDrain();
    return waiter.future;
  }

  /// 转换课程数据为小组件显示格式
  static List<ScheduleItem> _convertToScheduleItems(List<CourseModel> courses) {
    final List<ScheduleItem> items = [];

    for (final course in courses) {
      try {
        final time = TimeService.getStartAndEnd(course);

        items.add(
          ScheduleItem(
            title: course.courseName,
            time:
                '第${course.startUnit}-${course.endUnit}节 ${time.start}-${time.end}',
            location: course.room,
            teacher: course.teachers.join(', '),
          ),
        );
      } catch (e) {
        AppLogger.debug('转换课程 ${course.courseName} 失败: $e');
        // 即使单个课程转换失败，也继续处理其他课程
        continue;
      }
    }

    return items;
  }

  /// 统一小组件课程展示规则：同名且节次相同的课程合并授课教师和教室。
  static List<CourseModel> _mergeAndSortCourses(List<CourseModel> courses) {
    final mergedCourses = CourseModel.mergeSameNameCourses(courses);
    mergedCourses.sort((a, b) => a.startUnit.compareTo(b.startUnit));
    return mergedCourses;
  }
}
