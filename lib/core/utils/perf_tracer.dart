import 'package:ios_club_app/core/utils/app_logger.dart';

/// 轻量级单调时钟性能埋点与计数器。
///
/// 仅记录脱敏后的阶段名称、单调毫秒耗时和读取/请求计数，不记录任何用户
/// 身份或业务明文，便于在启动、课表刷新、后台任务与自动化基准中做对照。
class PerfTracer {
  PerfTracer._();

  static final Stopwatch _clock = Stopwatch()..start();
  static int _epochBaseUs = 0;

  static final Map<String, int> _marksUs = <String, int>{};
  static final Map<String, int> _counters = <String, int>{};
  static final List<PerfEvent> _events = <PerfEvent>[];

  /// 当前单调时间（微秒），相对于最近一次 [reset]。
  static int get elapsedMicroseconds =>
      _clock.elapsedMicroseconds - _epochBaseUs;

  /// 当前单调时间（毫秒，浮点精度）。
  static double get elapsedMilliseconds => elapsedMicroseconds / 1000.0;

  /// 重置时间原点、阶段标记和计数器。
  static void reset() {
    if (!_clock.isRunning) {
      _clock.start();
    }
    _epochBaseUs = _clock.elapsedMicroseconds;
    _marksUs.clear();
    _counters.clear();
    _events.clear();
  }

  /// 记录一个单调时间阶段点（若重复标记，默认保留首次并追加事件流）。
  static int mark(String stage, {bool overwrite = false}) {
    final nowUs = elapsedMicroseconds;
    if (overwrite || !_marksUs.containsKey(stage)) {
      _marksUs[stage] = nowUs;
    }
    _events.add(PerfEvent(stage: stage, elapsedMicroseconds: nowUs));
    return nowUs;
  }

  /// 递增一个计数器（如仓库读取、JSON 解析、远端请求次数）。
  static int increment(String counter, [int delta = 1]) {
    final next = (_counters[counter] ?? 0) + delta;
    _counters[counter] = next;
    return next;
  }

  /// 读取某阶段标记的单调微秒值（未标记返回 null）。
  static int? markOf(String stage) => _marksUs[stage];

  /// 计算两个阶段点之间的耗时（毫秒）。任一阶段缺失时返回 null。
  static double? durationMs(String startStage, String endStage) {
    final startUs = _marksUs[startStage];
    final endUs = _marksUs[endStage];
    if (startUs == null || endUs == null) return null;
    return (endUs - startUs) / 1000.0;
  }

  /// 读取某计数器的当前值。
  static int countOf(String counter) => _counters[counter] ?? 0;

  /// 导出当前所有阶段点、事件与计数器的只读快照。
  static PerfSnapshot snapshot() {
    return PerfSnapshot(
      marksUs: Map<String, int>.unmodifiable(_marksUs),
      counters: Map<String, int>.unmodifiable(_counters),
      events: List<PerfEvent>.unmodifiable(_events),
    );
  }

  /// 以脱敏单行日志输出当前快照摘要。
  static void logSummary(String label) {
    final snap = snapshot();
    final marksSummary = snap.marksUs.entries
        .map((e) => '${e.key}=${(e.value / 1000.0).toStringAsFixed(2)}ms')
        .join(', ');
    final countersSummary = snap.counters.entries
        .map((e) => '${e.key}=${e.value}')
        .join(', ');
    AppLogger.debug(
      '[PerfTracer:$label] marks={$marksSummary} counters={$countersSummary}',
    );
  }
}

class PerfEvent {
  const PerfEvent({required this.stage, required this.elapsedMicroseconds});

  final String stage;
  final int elapsedMicroseconds;

  double get elapsedMilliseconds => elapsedMicroseconds / 1000.0;
}

class PerfSnapshot {
  const PerfSnapshot({
    required this.marksUs,
    required this.counters,
    required this.events,
  });

  final Map<String, int> marksUs;
  final Map<String, int> counters;
  final List<PerfEvent> events;

  double? markMs(String stage) {
    final us = marksUs[stage];
    return us == null ? null : us / 1000.0;
  }

  double? durationMs(String startStage, String endStage) {
    final startUs = marksUs[startStage];
    final endUs = marksUs[endStage];
    if (startUs == null || endUs == null) return null;
    return (endUs - startUs) / 1000.0;
  }

  int countOf(String counter) => counters[counter] ?? 0;
}

/// 标准化埋点名称常量，避免拼写漂移。
abstract final class PerfStages {
  static const String appStart = 'app_start';
  static const String storageInitDone = 'storage_init_done';
  static const String scheduleTimeLoaded = 'schedule_time_loaded';
  static const String layoutMigrated = 'layout_migrated';
  static const String widgetServiceInitDone = 'widget_service_init_done';
  static const String clientInitDone = 'client_init_done';
  static const String feedbackSdkInitDone = 'feedback_sdk_init_done';
  static const String iosBgRegisterDone = 'ios_bg_register_done';
  static const String runAppCalled = 'run_app_called';
  static const String firstFrameRendered = 'first_frame_rendered';
  static const String scheduleWeekLoaded = 'schedule_week_loaded';
  static const String scheduleCoursesPublished = 'schedule_courses_published';
  static const String scheduleInteractive = 'schedule_interactive';
  static const String scheduleRefreshStart = 'schedule_refresh_start';
  static const String scheduleRefreshCoursesPublished =
      'schedule_refresh_courses_published';
  static const String scheduleRefreshDone = 'schedule_refresh_done';
  static const String taskWidgetDone = 'task_widget_done';
  static const String taskReminderDone = 'task_reminder_done';
}

abstract final class PerfCounters {
  static const String courseRepoRead = 'course_repo_read';
  static const String courseRepoWrite = 'course_repo_write';
  static const String courseCustomJsonDecode = 'course_custom_json_decode';
  static const String courseIgnoreJsonDecode = 'course_ignore_json_decode';
  static const String courseRemoteRequest = 'course_remote_request';
  static const String eduTimeRemoteRequest = 'edu_time_remote_request';
  static const String eduTimePrefsDecode = 'edu_time_prefs_decode';
  static const String widgetSnapshotWrite = 'widget_snapshot_write';
  static const String reminderScheduleRun = 'reminder_schedule_run';
}
