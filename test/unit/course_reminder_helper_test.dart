import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/system/notifications/course_reminder_helper.dart';
import 'package:timezone/timezone.dart' as tz;

CourseModel _buildCourse({
  String campus = '雁塔校区',
  int startUnit = 1,
  int endUnit = 2,
  int weekday = DateTime.tuesday,
  String name = '高等数学',
  String code = 'MATH101',
  String lessonId = 'lesson-1',
  String room = '教室101',
}) {
  return CourseModel(
    courseName: name,
    courseCode: code,
    lessonId: lessonId,
    room: room,
    campus: campus,
    startUnit: startUnit,
    endUnit: endUnit,
    weekday: weekday,
  );
}

void main() {
  group('CourseReminderHelper', () {
    test('should_build_target_for_tomorrow_course_with_correct_date', () {
      final course = _buildCourse();

      final target = CourseReminderHelper.buildTarget(
        course: course,
        courseDate: DateTime(2026, 4, 19),
      );

      expect(target, isNotNull);
      expect(target!.courseTime, DateTime(2026, 4, 19, 8, 0));
    });

    test(
      'should_generate_stable_notification_id_for_same_course_occurrence',
      () {
        final course = _buildCourse(
          name: '大学英语',
          code: 'ENG201',
          room: '教室202',
          lessonId: 'lesson-2',
          startUnit: 8,
          endUnit: 9,
          weekday: DateTime.wednesday,
        );

        final first = CourseReminderHelper.buildTarget(
          course: course,
          courseDate: DateTime(2026, 4, 20),
        );
        final second = CourseReminderHelper.buildTarget(
          course: course,
          courseDate: DateTime(2026, 4, 20),
        );

        expect(first, isNotNull);
        expect(second, isNotNull);
        expect(first!.notificationId, second!.notificationId);
      },
    );

    test('should_anchor_course_start_to_campus_time_zone', () {
      final target = CourseReminderHelper.buildTarget(
        course: _buildCourse(),
        courseDate: DateTime(2026, 4, 20),
      );

      final start = CourseReminderHelper.toCampusTime(target!.courseTime);

      expect(start.hour, 8);
      expect(start.minute, 0);
      // 上海 2026-04-20 08:00 就是 2026-04-20 00:00 UTC。
      // 结论与运行测试的机器时区无关，能挡住“按设备时区换算导致整体偏移”的回归。
      expect(
        start.millisecondsSinceEpoch,
        DateTime.utc(2026, 4, 20).millisecondsSinceEpoch,
      );
    });

    test('should_use_course_date_to_pick_seasonal_schedule_table', () {
      final course = _buildCourse(startUnit: 7, endUnit: 8);

      // 10/01~04/30 是雁塔冬季表：第 7 节 14:00
      final winter = CourseReminderHelper.buildTarget(
        course: course,
        courseDate: DateTime(2026, 4, 20),
      );
      // 05/01~09/30 是雁塔夏季表：第 7 节 14:30
      final summer = CourseReminderHelper.buildTarget(
        course: course,
        courseDate: DateTime(2026, 6, 1),
      );

      expect(winter!.courseTime, DateTime(2026, 4, 20, 14, 0));
      expect(summer!.courseTime, DateTime(2026, 6, 1, 14, 30));
    });

    test('should_return_null_when_start_time_is_missing', () {
      final target = CourseReminderHelper.buildTarget(
        // 节次超出作息表范围，取不到开始时间
        course: _buildCourse(startUnit: 99, endUnit: 99),
        courseDate: DateTime(2026, 4, 20),
      );

      expect(target, isNull);
    });

    test('should_schedule_reminder_before_course_start', () {
      final target = CourseReminderHelper.buildTarget(
        course: _buildCourse(),
        courseDate: DateTime(2026, 4, 20),
      );
      final now = tz.TZDateTime(
        CourseReminderHelper.campusLocation,
        2026,
        4,
        20,
        7,
      );

      final reminder = CourseReminderHelper.resolveReminderTime(
        target: target!,
        advanceMinutes: 15,
        now: now,
      );

      expect(reminder, isNotNull);
      expect(reminder!.hour, 7);
      expect(reminder.minute, 45);
      expect(
        reminder.millisecondsSinceEpoch,
        DateTime.utc(2026, 4, 19, 23, 45).millisecondsSinceEpoch,
      );
    });

    test('should_skip_reminder_that_is_already_in_the_past', () {
      final target = CourseReminderHelper.buildTarget(
        course: _buildCourse(),
        courseDate: DateTime(2026, 4, 20),
      );
      final now = tz.TZDateTime(
        CourseReminderHelper.campusLocation,
        2026,
        4,
        20,
        7,
        50,
      );

      final reminder = CourseReminderHelper.resolveReminderTime(
        target: target!,
        advanceMinutes: 15,
        now: now,
      );

      expect(reminder, isNull);
    });

    test('should_keep_large_advance_on_the_same_day', () {
      final target = CourseReminderHelper.buildTarget(
        course: _buildCourse(),
        courseDate: DateTime(2026, 4, 20),
      );
      final now = tz.TZDateTime(
        CourseReminderHelper.campusLocation,
        2026,
        4,
        20,
        5,
      );

      final reminder = CourseReminderHelper.resolveReminderTime(
        target: target!,
        advanceMinutes: 120,
        now: now,
      );

      expect(reminder, isNotNull);
      expect(reminder!.day, 20);
      expect(reminder.hour, 6);
    });

    test('should_skip_reminder_that_crosses_to_the_previous_day', () {
      final target = CourseReminderTarget(
        // 00:10 的课，提前 120 分钟就会落到前一天 22:10
        courseTime: DateTime(2026, 4, 20, 0, 10),
        notificationId: 1,
      );
      final now = tz.TZDateTime(
        CourseReminderHelper.campusLocation,
        2026,
        4,
        19,
        22,
      );

      final reminder = CourseReminderHelper.resolveReminderTime(
        target: target,
        advanceMinutes: 120,
        now: now,
      );

      expect(reminder, isNull);
    });

    test('should_clamp_invalid_advance_minutes', () {
      expect(CourseReminderHelper.normalizeAdvanceMinutes(null), 15);
      expect(CourseReminderHelper.normalizeAdvanceMinutes(15), 15);
      expect(CourseReminderHelper.normalizeAdvanceMinutes(480), 120);
      expect(CourseReminderHelper.normalizeAdvanceMinutes(0), 1);
      expect(CourseReminderHelper.normalizeAdvanceMinutes(-30), 1);
    });

    test(
      'should_switch_to_tomorrow_courses_when_all_today_reminder_times_have_passed',
      () {
        // 2026-04-20 是周一，2026-04-21 是周二（第 1 周）
        final mondayMorning = CourseModel(
          courseName: '高等数学',
          courseCode: 'MATH101',
          lessonId: 'mon-1',
          room: '教室101',
          campus: '雁塔校区',
          startUnit: 3, // 10:10 开始，提醒时间 09:55，结束时间 12:00
          endUnit: 4,
          weekday: DateTime.monday,
          weekIndexes: const [1],
        );
        final tuesdayMorning = CourseModel(
          courseName: '大学英语',
          courseCode: 'ENG101',
          lessonId: 'tue-1',
          room: '教室202',
          campus: '雁塔校区',
          startUnit: 1, // 08:00 开始，提醒时间 07:45
          endUnit: 2,
          weekday: DateTime.tuesday,
          weekIndexes: const [1],
        );

        // 周一 10:05：课还没结束（12:00 才下课），但今日最后一条提醒（09:55）已过 10 分钟
        final campusNow = tz.TZDateTime(
          CourseReminderHelper.campusLocation,
          2026,
          4,
          20,
          10,
          5,
        );

        final selection = CourseReminderHelper.selectUpcomingReminders(
          allCourses: [mondayMorning, tuesdayMorning],
          semesterStartDate: DateTime(2026, 4, 20),
          weekStartDay: DateTime.monday,
          advanceMinutes: 15,
          campusNow: campusNow,
          maxReminders: 50,
        );

        // 无需等到半夜 0:00，立即切换排期周二早八，同时保留周一 09:55 在 15 分钟宽限期内的保护记录
        expect(selection.targetDate, DateTime(2026, 4, 21));
        expect(selection.reminders, hasLength(1));
        expect(selection.reminders.single.course.courseName, '大学英语');
        expect(
          selection.reminders.single.reminderTime,
          tz.TZDateTime(
            CourseReminderHelper.campusLocation,
            2026,
            4,
            21,
            7,
            45,
          ),
        );
        expect(selection.inGraceSchedule, hasLength(1));
      },
    );
  });

  group('CourseReminderHelper rolling window', () {
    CourseReminderSelection select(
      List<CourseModel> courses, {
      int maxReminders = 50,
    }) => CourseReminderHelper.selectUpcomingReminders(
      allCourses: courses,
      semesterStartDate: DateTime(2026, 4, 20),
      weekStartDay: DateTime.monday,
      advanceMinutes: 15,
      // 2026-04-24 是周五
      campusNow: tz.TZDateTime(
        CourseReminderHelper.campusLocation,
        2026,
        4,
        24,
        12,
      ),
      maxReminders: maxReminders,
    );
    CourseModel weekly(int weekday, {String room = 'A', String id = '1'}) =>
        CourseModel(
          courseName: '课程$weekday',
          courseCode: 'C$weekday',
          lessonId: id,
          room: room,
          campus: '雁塔校区',
          startUnit: 1,
          endUnit: 2,
          weekday: weekday,
          weekIndexes: const [1, 2],
        );

    test('should_schedule_monday_when_app_is_opened_on_friday', () {
      final selection = select([
        for (var day = 1; day <= 7; day++) weekly(day),
      ]);
      // 周五的课已过，窗口到下周四为止
      expect(selection.reminders.map((r) => r.courseStart.day), [
        25,
        26,
        27,
        28,
        29,
        30,
      ]);
      expect(selection.targetDate, DateTime(2026, 4, 25));
    });

    test('should_keep_nearest_reminders_when_exceeding_platform_limit', () {
      final selection = select([
        for (var day = 1; day <= 7; day++) weekly(day),
      ], maxReminders: 2);
      expect(selection.reminders.map((r) => r.courseStart.day), [25, 26]);
    });

    test('should_remind_once_when_class_is_split_across_rooms', () {
      final selection = select([weekly(1), weekly(1, room: 'B', id: '2')]);
      expect(selection.reminders, hasLength(1));
    });

    test('should_keep_ids_fixed_and_outside_key_expiry_range', () {
      for (var day = 1; day <= 28; day++) {
        final id = CourseReminderHelper.buildTarget(
          course: _buildCourse(),
          courseDate: DateTime(2026, 4, day),
        )!.notificationId;
        expect(id, inInclusiveRange(0, 0x3fffffff));
      }
    });
  });

  group('StartAndEnd', () {
    test('should_parse_clock_strings_into_date_time', () {
      final time = StartAndEnd(start: '8:00', end: '09:50');

      expect(
        time.startDateTime(DateTime(2026, 4, 20)),
        DateTime(2026, 4, 20, 8),
      );
      expect(
        time.endDateTime(DateTime(2026, 4, 20)),
        DateTime(2026, 4, 20, 9, 50),
      );
      expect(
        StartAndEnd(
          start: '9：05',
          end: '',
        ).startDateTime(DateTime(2026, 4, 20)),
        DateTime(2026, 4, 20, 9, 5),
      );
    });

    test('should_return_null_for_empty_or_invalid_clock_strings', () {
      final date = DateTime(2026, 4, 20);

      expect(StartAndEnd(start: '', end: '').startDateTime(date), isNull);
      expect(StartAndEnd(start: 'abc', end: '').startDateTime(date), isNull);
      expect(StartAndEnd(start: '25:00', end: '').startDateTime(date), isNull);
      expect(StartAndEnd(start: '8:70', end: '').startDateTime(date), isNull);
    });
  });
}
