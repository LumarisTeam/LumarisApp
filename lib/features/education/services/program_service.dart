import '../../../core/services/network_exception.dart';
import '../apis/program_api.dart';
import '../models/edu_api_codes.dart';
import '../models/program_module.dart';
import '../models/plan_course.dart';
import '../../user_keys/shared_data_refresh.dart';
import 'education_write_guard.dart';

class ProgramService {
  // 这里仅需要当前学号。实际认证和 401/403 续期交给 EduHttpClient，
  // 避免本地刷新时间过期时，在读取有效方案或发出请求之前就失败。
  static EducationSessionContext _session() {
    final session = EducationWriteGuard.capture();
    if (session.studentId.isEmpty || session.studentId == '/student/login') {
      throw AuthenticationException('请先登录教务系统');
    }
    return session;
  }

  static Future<List<ProgramModule>> getModules(String type) async {
    final session = _session();
    final modules = await ProgramApi.getModules(type);
    if (!EducationWriteGuard.isCurrent(session)) {
      throw AuthenticationException('登录状态已变更');
    }
    SharedDataRefresh.progress();
    return modules;
  }

  static Future<List<PlanCourse>> getProgram({
    bool forceRefresh = false,
  }) async {
    final session = _session();
    final courses = await ProgramApi.getProgram(
      session.studentId,
      forceRefresh: forceRefresh,
    );
    if (!EducationWriteGuard.isCurrent(session)) {
      throw AuthenticationException('登录状态已变更');
    }
    SharedDataRefresh.program();
    return courses;
  }

  static Future<List<PlanCourseList>> getPrograms({
    bool forceRefresh = false,
  }) async {
    final session = _session();
    final groups = <String, List<PlanCourse>>{};
    try {
      final result = await ProgramApi.getProgramDic(
        session.studentId,
        forceRefresh: forceRefresh,
      );
      for (final entry in result.entries) {
        if (entry.value.isNotEmpty) groups[entry.key] = entry.value;
      }
    } on NetworkException catch (error) {
      if (error.statusCode != 404 && error.apiCode != EduApiCodes.notFound) {
        rethrow;
      }
    }
    if (!EducationWriteGuard.isCurrent(session)) {
      throw AuthenticationException('登录状态已变更');
    }
    if (groups.isNotEmpty) {
      SharedDataRefresh.program();
    } else {
      final courses = await getProgram(forceRefresh: forceRefresh);
      if (!EducationWriteGuard.isCurrent(session)) {
        throw AuthenticationException('登录状态已变更');
      }
      for (final course in courses) {
        (groups[course.termStr.trim()] ??= []).add(course);
      }
    }
    return [
      for (final group in groups.entries)
        PlanCourseList(term: group.key, courses: group.value),
    ];
  }
}
