class WeekStartUtils {
  const WeekStartUtils._();

  static int normalizeWeekStartDay(int? weekStartDay) {
    return switch (weekStartDay) {
      DateTime.monday => DateTime.monday,
      DateTime.sunday => DateTime.sunday,
      _ => DateTime.sunday,
    };
  }

  static DateTime getWeekStart(DateTime date, int weekStartDay) {
    final normalized = normalizeWeekStartDay(weekStartDay);
    final daysSinceWeekStart = (date.weekday - normalized + 7) % 7;
    // 直接改日期字段，不减固定时长：夏令时切换日不是 24 小时。
    return DateTime(date.year, date.month, date.day - daysSinceWeekStart);
  }

  /// 两个日期之间相差的整周数，只看年月日，不受设备夏令时影响。
  static int weeksBetween(DateTime from, DateTime to) {
    final start = DateTime.utc(from.year, from.month, from.day);
    final end = DateTime.utc(to.year, to.month, to.day);
    return end.difference(start).inDays ~/ 7;
  }

  static int getWeekIndexByStartTime(
    DateTime date,
    DateTime startTime, {
    int weekStartDay = DateTime.sunday,
  }) {
    final startWeek = getWeekStart(startTime, weekStartDay);
    final targetWeek = getWeekStart(date, weekStartDay);
    return weeksBetween(startWeek, targetWeek) + 1;
  }

  static List<int> orderedWeekdays(int weekStartDay) {
    final normalized = normalizeWeekStartDay(weekStartDay);
    if (normalized == DateTime.monday) {
      return const [
        DateTime.monday,
        DateTime.tuesday,
        DateTime.wednesday,
        DateTime.thursday,
        DateTime.friday,
        DateTime.saturday,
        DateTime.sunday,
      ];
    }

    return const [
      DateTime.sunday,
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
      DateTime.saturday,
    ];
  }
}
