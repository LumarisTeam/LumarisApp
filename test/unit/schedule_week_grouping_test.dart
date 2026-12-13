import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/state/schedule_store.dart';

CourseModel _course(String name, List<int> weeks) {
  return CourseModel(
    lessonId: 'id_$name',
    courseName: name,
    room: '草堂A101',
    teachers: const ['张老师'],
    weekday: 1,
    startUnit: 1,
    endUnit: 2,
    weekIndexes: weeks,
    campus: '草堂校区',
  );
}

void main() {
  group('ScheduleStore.groupCoursesByWeek (D2 / T04)', () {
    test('should_preserve_full_list_at_index_zero_and_exact_course_order', () {
      final c1 = _course('高等数学', [1, 3]);
      final c2 = _course('大学英语', [1, 2]);
      final c3 = _course('体育', [2, 3]);

      final grouped = ScheduleStore.groupCoursesByWeek([c1, c2, c3], 3);

      expect(grouped, hasLength(4));
      expect(grouped[0].map((c) => c.courseName), ['高等数学', '大学英语', '体育']);
      expect(grouped[1].map((c) => c.courseName), ['高等数学', '大学英语']);
      expect(grouped[2].map((c) => c.courseName), ['大学英语', '体育']);
      expect(grouped[3].map((c) => c.courseName), ['高等数学', '体育']);
    });

    test('should_deduplicate_repeated_weeks_and_ignore_out_of_range_weeks', () {
      final c1 = _course('数据结构', [-1, 0, 1, 1, 2, 2, 2, 5, 99]);

      final grouped = ScheduleStore.groupCoursesByWeek([c1], 4);

      expect(grouped, hasLength(5));
      expect(grouped[0], hasLength(1));
      expect(grouped[1], hasLength(1));
      expect(grouped[2], hasLength(1));
      expect(grouped[3], isEmpty);
      expect(grouped[4], isEmpty);
    });

    test('should_handle_zero_max_week_and_empty_course_list', () {
      final groupedZero = ScheduleStore.groupCoursesByWeek([
        _course('算法', [1]),
      ], 0);
      expect(groupedZero, hasLength(1));
      expect(groupedZero[0], hasLength(1));

      final groupedEmpty = ScheduleStore.groupCoursesByWeek(const [], 20);
      expect(groupedEmpty, hasLength(21));
      for (final bucket in groupedEmpty) {
        expect(bucket, isEmpty);
      }
    });
  });
}
