import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/services/edu_time_service.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// 课表时间所属的时区。
///
/// 课表里的 “8:00” 是校区所在时区的墙上时间，排通知时必须按这个时区换算成
/// 绝对时刻。如果改用设备当前的时区/时钟去换算（例如 `DateTime(y, m, d, h, min)`
/// 再 `TZDateTime.from`），一旦设备时区被改过、系统时间还没校准，或者在后台
/// isolate 里时区数据不一致，算出来的时刻就会整体偏移（常见是偏 8 小时），
/// 8:00 的课就会变成前一天半夜响。
const String kCampusTimeZoneName = 'Asia/Shanghai';

/// 默认提前 15 分钟提醒。
const int kDefaultReminderAdvanceMinutes = 15;

/// 提前量的合法范围。上限 2 小时：再大就可能把提醒推到课程前一天，
/// 用户会在半夜收到“课程即将开始”。
const int kMinReminderAdvanceMinutes = 1;
const int kMaxReminderAdvanceMinutes = 120;

/// Doze 延迟送达宽限窗口（15 分钟）。
const Duration kReminderStaleGrace = Duration(minutes: 15);

/// 滚动排期覆盖的天数（含今天）。
const int kReminderWindowDays = 7;

class CourseReminderTarget {
  /// 课程开始的墙上时间（年月日时分，不带时区语义）。
  final DateTime courseTime;

  /// 通知 id，同一门课的同一次课保持稳定（重启后也不变），用于去重和替换。
  final int notificationId;

  const CourseReminderTarget({
    required this.courseTime,
    required this.notificationId,
  });
}

/// 单条经过校验、可写入系统的未来课程提醒。
class ScheduledCourseReminder {
  final CourseModel course;
  final CourseReminderTarget target;
  final tz.TZDateTime reminderTime;
  final tz.TZDateTime courseStart;

  const ScheduledCourseReminder({
    required this.course,
    required this.target,
    required this.reminderTime,
    required this.courseStart,
  });
}

/// 滚动排期筛选结果。
class CourseReminderSelection {
  /// 最近一个有待发提醒的日期（校区日历年月日）；没有时为今天。
  final DateTime targetDate;

  /// 窗口内仍在未来的课程提醒，按提醒时刻排序。
  final List<ScheduledCourseReminder> reminders;

  /// 今日刚到点、但仍处于 Doze 延迟送达宽限窗口内的通知 `id -> scheduledAtMs`，
  /// 全量对齐时保留以避免误撤正在投递中的闹钟。
  final Map<int, int> inGraceSchedule;

  const CourseReminderSelection({
    required this.targetDate,
    required this.reminders,
    this.inGraceSchedule = const <int, int>{},
  });
}

class CourseReminderHelper {
  static tz.Location? _campusLocation;

  /// 测试时钟注入钩子（默认为空，读取系统当前校区时刻）。
  static tz.TZDateTime Function()? campusNowOverride;

  /// 校区时区。按需初始化时区库，后台 isolate 里没初始化过也能用。
  static tz.Location get campusLocation {
    final cached = _campusLocation;
    if (cached != null) {
      return cached;
    }
    tzdata.initializeTimeZones();
    return _campusLocation = tz.getLocation(kCampusTimeZoneName);
  }

  /// 获取校区时区下的当前绝对时刻。
  static tz.TZDateTime nowInCampus() {
    return campusNowOverride?.call() ?? tz.TZDateTime.now(campusLocation);
  }

  /// 获取校区时区当前对应的墙上日历时间（年月日时分秒与校区一致，不受设备本地时区影响）。
  static DateTime campusWallClockNow([tz.TZDateTime? campusNow]) {
    final current = campusNow ?? nowInCampus();
    return DateTime(
      current.year,
      current.month,
      current.day,
      current.hour,
      current.minute,
      current.second,
      current.millisecond,
    );
  }

  /// 生成校区日历日期键 `YYYY-MM-DD`。
  static String formatDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// 计算某天这门课的提醒目标；作息表里取不到开始时间时返回 null。
  static CourseReminderTarget? buildTarget({
    required CourseModel course,
    required DateTime courseDate,
  }) {
    // 用课程当天的日期挑选季节作息表，避免跨季节边界时拿到另一季的时间。
    final time = TimeService.getStartAndEnd(course, date: courseDate);
    final start = time.startDateTime(courseDate);
    if (start == null) {
      return null;
    }

    return CourseReminderTarget(
      courseTime: start,
      notificationId: _buildNotificationId(course, start),
    );
  }

  /// 把墙上时间换算成校区时区下的绝对时刻。
  ///
  /// 只依赖 tz 数据库里的时区规则，不依赖设备当前的时区偏移，因此设备时区
  /// 被改过或系统时间未校准时也不会把 8:00 算成前一天半夜。
  static tz.TZDateTime toCampusTime(DateTime wallClock) {
    return tz.TZDateTime(
      campusLocation,
      wallClock.year,
      wallClock.month,
      wallClock.day,
      wallClock.hour,
      wallClock.minute,
      wallClock.second,
    );
  }

  /// 把提前量收敛到合理范围，坏数据（0、负数、几百分钟）不会把提醒推到半夜。
  static int normalizeAdvanceMinutes(int? minutes) {
    if (minutes == null) {
      return kDefaultReminderAdvanceMinutes;
    }
    if (minutes < kMinReminderAdvanceMinutes) {
      return kMinReminderAdvanceMinutes;
    }
    if (minutes > kMaxReminderAdvanceMinutes) {
      return kMaxReminderAdvanceMinutes;
    }
    return minutes;
  }

  /// 计算提醒时刻。
  ///
  /// 返回 null 的两种情形都不能排：
  /// - 提醒时刻已经过去/马上过去：Android 收到过去的闹钟会**立刻**弹出，
  ///   用户就会在半夜或者开机时突然收到“课程即将开始”。
  /// - 提前量把提醒推到了课程前一天：这种跨天提醒没有意义。
  static tz.TZDateTime? resolveReminderTime({
    required CourseReminderTarget target,
    required int advanceMinutes,
    required tz.TZDateTime now,
    Duration tolerance = const Duration(seconds: 2),
  }) {
    final courseStart = toCampusTime(target.courseTime);
    final reminderTime = courseStart.subtract(
      Duration(minutes: normalizeAdvanceMinutes(advanceMinutes)),
    );

    if (!reminderTime.isAfter(now.add(tolerance))) {
      return null;
    }

    final courseDay = tz.TZDateTime(
      campusLocation,
      target.courseTime.year,
      target.courseTime.month,
      target.courseTime.day,
    );
    if (reminderTime.isBefore(courseDay)) {
      return null;
    }

    return reminderTime;
  }

  /// 按校区时区挑选从今天起 [kReminderWindowDays] 天内的待发提醒：
  /// - 系统不保证后台任务按时运行，提前排好几天，用户不打开应用也不会漏掉；
  /// - 按提醒时刻排序，超过 [maxReminders] 时保留最近的，其余等下次更新补上；
  /// - 同时收集今天刚到点、仍在 [staleGrace] 内的通知，防止全量对齐误撤系统延迟投递中的闹钟。
  static CourseReminderSelection selectUpcomingReminders({
    required List<CourseModel> allCourses,
    required DateTime semesterStartDate,
    required int weekStartDay,
    required int advanceMinutes,
    required tz.TZDateTime campusNow,
    required int maxReminders,
    Duration staleGrace = kReminderStaleGrace,
  }) {
    final normalizedAdvance = normalizeAdvanceMinutes(advanceMinutes);
    final nowMs = campusNow.millisecondsSinceEpoch;
    final staleBeforeMs = nowMs - staleGrace.inMilliseconds;
    final inGrace = <int, int>{};
    final upcoming = <int, ScheduledCourseReminder>{};

    for (var dayOffset = 0; dayOffset < kReminderWindowDays; dayOffset++) {
      final targetDate = DateTime(
        campusNow.year,
        campusNow.month,
        campusNow.day + dayOffset,
      );
      final targetWeek = EduTimeService.getWeekIndexByStartTime(
        targetDate,
        semesterStartDate,
        weekStartDay: weekStartDay,
      );

      for (final course in allCourses) {
        if (course.weekday != targetDate.weekday ||
            !course.weekIndexes.contains(targetWeek)) {
          continue;
        }
        final target = buildTarget(course: course, courseDate: targetDate);
        if (target == null) continue;

        final courseStart = toCampusTime(target.courseTime);
        final reminderTime = resolveReminderTime(
          target: target,
          advanceMinutes: normalizedAdvance,
          now: campusNow,
        );

        if (reminderTime != null) {
          upcoming.putIfAbsent(
            target.notificationId,
            () => ScheduledCourseReminder(
              course: course,
              target: target,
              reminderTime: reminderTime,
              courseStart: courseStart,
            ),
          );
        } else if (dayOffset == 0) {
          final rawReminder = courseStart.subtract(
            Duration(minutes: normalizedAdvance),
          );
          final courseDay = tz.TZDateTime(
            campusLocation,
            targetDate.year,
            targetDate.month,
            targetDate.day,
          );
          final rawMs = rawReminder.millisecondsSinceEpoch;
          if (!rawReminder.isBefore(courseDay) &&
              rawMs <= nowMs &&
              rawMs > staleBeforeMs) {
            inGrace[target.notificationId] = rawMs;
          }
        }
      }
    }

    final reminders = upcoming.values.toList()
      ..sort((a, b) => a.reminderTime.compareTo(b.reminderTime));
    final nearest = reminders.isEmpty
        ? campusNow
        : reminders.first.target.courseTime;
    return CourseReminderSelection(
      targetDate: DateTime(nearest.year, nearest.month, nearest.day),
      reminders: reminders.take(maxReminders).toList(),
      inGraceSchedule: inGrace,
    );
  }

  /// 由课程名和开课时刻得到的固定 id。
  ///
  /// 同一节课拆成多个教室或教学班时通知内容完全相同，共用一个 id，只提醒一次。
  /// 取值不超过 0x3FFFFFFF，避开密钥到期提醒使用的 0x60000000-0x6FFFFFFF。
  static int _buildNotificationId(CourseModel course, DateTime courseTime) {
    final bytes = sha256
        .convert(
          utf8.encode(
            jsonEncode([course.courseName, courseTime.toIso8601String()]),
          ),
        )
        .bytes;
    return ((bytes[0] & 0x3f) << 24) |
        (bytes[1] << 16) |
        (bytes[2] << 8) |
        bytes[3];
  }
}
