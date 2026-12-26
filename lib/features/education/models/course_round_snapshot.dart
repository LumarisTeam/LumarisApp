import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/services/education_write_guard.dart';

/// 单轮课表读取构造的只读快照。
///
/// 分别保留仓库原始课程、合并后的自定义课程、未过滤课程和可见课程，
/// 让 ScheduleStore、CourseStore 与系统后台任务在同轮内共享一份基础数据，
/// 同时区分未加载、合法空课表、失败回退和全部隐藏状态。
class CourseRoundSnapshot {
  CourseRoundSnapshot({
    required List<CourseModel> rawServerCourses,
    required List<CourseModel> customCourses,
    required List<CourseModel> unfilteredCourses,
    required List<CourseModel> visibleCourses,
    required List<String> ignoredNames,
    required this.context,
    required this.dataVersion,
    required this.isFromLocal,
    required this.isStale,
    this.hasLoaded = true,
    this.refreshError,
  }) : rawServerCourses = List<CourseModel>.unmodifiable(rawServerCourses),
       customCourses = List<CourseModel>.unmodifiable(customCourses),
       unfilteredCourses = List<CourseModel>.unmodifiable(unfilteredCourses),
       visibleCourses = List<CourseModel>.unmodifiable(visibleCourses),
       ignoredNames = List<String>.unmodifiable(ignoredNames);

  /// 仓库原始服务端课程（传给 CourseStore，保留原始结构）。
  final List<CourseModel> rawServerCourses;

  /// 本地自定义课程（已筛选 isCustom == true）。
  final List<CourseModel> customCourses;

  /// 未应用忽略名单的全量课程（服务端非自定义课程 + 自定义课程）。
  final List<CourseModel> unfilteredCourses;

  /// 应用忽略名单后的可见课程。
  final List<CourseModel> visibleCourses;

  /// 本轮生效的忽略课程名列表。
  final List<String> ignoredNames;

  /// 捕获本轮读取时的会话上下文。
  final EducationSessionContext context;

  /// 本轮快照对应的数据版本。
  final int dataVersion;

  /// 是否来自本地缓存/回退。
  final bool isFromLocal;

  /// 是否为远端失败后的陈旧回退。
  final bool isStale;

  /// 是否已完成加载（用于区分未加载与合法空课表）。
  final bool hasLoaded;

  /// 本轮远端请求失败并回退本地时的原因；成功或未请求远端时为 null。
  final Object? refreshError;

  /// 合法空课表（已加载且无任何课程）。
  bool get isValidEmpty => hasLoaded && unfilteredCourses.isEmpty;

  /// 所有课程均被忽略隐藏。
  bool get isAllHidden =>
      hasLoaded && unfilteredCourses.isNotEmpty && visibleCourses.isEmpty;

  /// 使用内存中的忽略名单重新过滤，不重新读盘。
  List<CourseModel> filterWithIgnored(Iterable<String> ignoreNames) {
    final ignoreSet = ignoreNames is Set<String>
        ? ignoreNames
        : ignoreNames.toSet();
    if (ignoreSet.isEmpty) {
      return unfilteredCourses;
    }
    return unfilteredCourses
        .where((course) => !ignoreSet.contains(course.courseName))
        .toList();
  }
}
