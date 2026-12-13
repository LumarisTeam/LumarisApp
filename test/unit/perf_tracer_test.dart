import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/utils/perf_tracer.dart';

void main() {
  setUp(PerfTracer.reset);

  test('should_record_monotonic_marks_and_durations_when_traced', () async {
    PerfTracer.mark(PerfStages.appStart);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    PerfTracer.mark(PerfStages.firstFrameRendered);

    final duration = PerfTracer.durationMs(
      PerfStages.appStart,
      PerfStages.firstFrameRendered,
    );
    expect(duration, isNotNull);
    expect(duration!, greaterThanOrEqualTo(0));
    expect(PerfTracer.markOf(PerfStages.appStart), isNotNull);
    expect(PerfTracer.snapshot().events, hasLength(2));
  });

  test('should_keep_first_mark_by_default_and_overwrite_when_requested', () {
    final first = PerfTracer.mark(PerfStages.scheduleCoursesPublished);
    final second = PerfTracer.mark(PerfStages.scheduleCoursesPublished);
    expect(PerfTracer.markOf(PerfStages.scheduleCoursesPublished), first);
    expect(second, greaterThanOrEqualTo(first));

    final third = PerfTracer.mark(
      PerfStages.scheduleCoursesPublished,
      overwrite: true,
    );
    expect(PerfTracer.markOf(PerfStages.scheduleCoursesPublished), third);
  });

  test('should_increment_and_reset_counters_when_called', () {
    expect(PerfTracer.countOf(PerfCounters.courseRepoRead), 0);
    PerfTracer.increment(PerfCounters.courseRepoRead);
    PerfTracer.increment(PerfCounters.courseRepoRead, 3);
    expect(PerfTracer.countOf(PerfCounters.courseRepoRead), 4);

    PerfTracer.reset();
    expect(PerfTracer.countOf(PerfCounters.courseRepoRead), 0);
    expect(PerfTracer.markOf(PerfStages.appStart), isNull);
  });
}
