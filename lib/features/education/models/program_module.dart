import 'info_model.dart';
import 'schema_parsers.dart';

class ProgramModule {
  final String name;
  final String cultivateType;
  final double requiredCredits;
  final List<ProgramModule> children;
  final List<ModuleCourse> courses;
  final List<ModuleCourse> outerCourses;
  final double? passedCredits;
  final double takingCredits;
  final int requiredSubModules;
  final int passedSubModules;
  final String status;

  ProgramModule.fromJson(Map<String, dynamic> json)
    : name = parseSchemaString(json['name']),
      cultivateType = parseSchemaString(json['cultivateType']).trim(),
      requiredCredits = parseSchemaDouble(json['requiredCredits']),
      passedCredits = parseSchemaNullableDouble(json['passedCredits']),
      takingCredits = parseSchemaDouble(json['takingCredits']),
      requiredSubModules = parseSchemaInt(json['requiredSubModules']),
      passedSubModules = parseSchemaInt(json['passedSubModules']),
      status = parseSchemaString(json['status']),
      children = parseList(json['children']),
      courses = ModuleCourse.parseList(json['courses']),
      outerCourses = ModuleCourse.parseList(json['outerCourses']);

  TotalData get credit => TotalData(
    name: name,
    full: requiredCredits,
    actual: (passedCredits ?? 0)
        .clamp(0.0, requiredCredits > 0 ? requiredCredits : 0.0)
        .toDouble(),
  );

  bool get incomplete =>
      status.isEmpty ? credit.belowTarget : status != 'PASSED';

  static ProgramModule? forPlan(List<ProgramModule> roots, InfoModel plan) {
    final type = plan.type.trim();
    Iterable<ProgramModule> candidates = roots;
    // 新版接口以学籍培养类型为准。仅旧版无类型数据需要用学分和模块识别。
    if (type.isNotEmpty && roots.any((root) => root.cultivateType.isNotEmpty)) {
      candidates = roots.where((root) => root.cultivateType == type);
      if (candidates.length == 1) return candidates.single;
    }
    return candidates
        .where(
          (root) =>
              root.requiredCredits == plan.total.full &&
              root.children.any((child) => plan.other.any(child.matches)),
        )
        .singleOrNull;
  }

  bool matches(TotalData credit) =>
      name.trim() == credit.name.trim() && requiredCredits == credit.full;

  static List<ProgramModule> parseList(Object? data) => List.unmodifiable([
    for (final item in data as List? ?? [])
      ProgramModule.fromJson(item as Map<String, dynamic>),
  ]);

  // 主辅修可能有同名模块。无法唯一匹配时仅显示教务学分。
  static ProgramModule? match(
    List<ProgramModule> roots,
    InfoModel plan,
    TotalData credit,
  ) {
    return forPlan(
      roots,
      plan,
    )?.children.where((item) => item.matches(credit)).singleOrNull;
  }
}

class ModuleCourse {
  final String name, code, grade, gp, status, systemStatus, remark;
  final bool? compulsory;
  final double credits;
  final List<String> terms;

  ModuleCourse.fromJson(Map<String, dynamic> json)
    : name = parseSchemaString(json['name']),
      code = parseSchemaString(json['code']),
      grade = parseSchemaString(json['grade']),
      gp = parseSchemaString(json['gp']),
      status = parseSchemaString(json['status']),
      systemStatus = parseSchemaString(json['systemStatus']),
      remark = parseSchemaString(json['remark']),
      credits = parseSchemaDouble(json['credits']),
      compulsory = json['compulsory'] as bool?,
      terms = List.unmodifiable(
        (json['terms'] as List? ?? []).map((item) => item.toString()),
      );

  static List<ModuleCourse> parseList(Object? data) => List.unmodifiable([
    for (final item in data as List? ?? [])
      ModuleCourse.fromJson(item as Map<String, dynamic>),
  ]);
}

extension CreditProgress on TotalData {
  bool get belowTarget => full > 0 && actual < full;
  double get fraction => full > 0 ? (actual / full).clamp(0.0, 1.0) : 0;
}
