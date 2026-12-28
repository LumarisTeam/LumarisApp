import 'package:flutter_test/flutter_test.dart';

import 'package:ios_club_app/features/education/models/info_model.dart';
import 'package:ios_club_app/features/education/models/program_module.dart';

void main() {
  final credit = TotalData(name: '实践', actual: 36, full: 35);
  final plan = InfoModel(
    type: '主修',
    total: TotalData(name: '总学分', actual: 100, full: 170),
    other: [credit],
  );

  ProgramModule root(int required) => ProgramModule.fromJson({
    'requiredCredits': required,
    'children': [
      {'name': '实践', 'requiredCredits': 35},
    ],
  });

  test('should_select_matching_plan_when_module_names_overlap', () {
    final major = root(170);
    final roots = [root(50), major];
    expect(ProgramModule.match(roots, plan, credit), major.children.single);
  });

  test('should_match_by_type_when_both_plans_share_identical_credits', () {
    ProgramModule typed(String type) => ProgramModule.fromJson({
      'cultivateType': type,
      'requiredCredits': 170,
      'children': [
        {'name': '实践', 'requiredCredits': 35},
      ],
    });
    final major = typed('主修');
    final minor = typed('辅修');
    final other = InfoModel(type: '辅修', total: plan.total, other: plan.other);
    expect(ProgramModule.forPlan([minor, major], plan), major);
    expect(ProgramModule.forPlan([major, minor], other), minor);
    expect(ProgramModule.forPlan([major], other), isNull);
  });

  test('should_hide_courses_when_plan_is_ambiguous_or_missing', () {
    expect(ProgramModule.match([root(170), root(170)], plan, credit), isNull);
    expect(ProgramModule.match([root(50)], plan, credit), isNull);
  });

  test('should_use_final_result_when_credit_target_is_met', () {
    final module = ProgramModule.fromJson({
      'requiredCredits': 10,
      'passedCredits': 12,
      'status': 'FAILED',
      'requiredSubModules': 2,
      'passedSubModules': 1,
    });
    expect(module.credit.actual, 10);
    expect(module.passedCredits, 12);
    expect(module.incomplete, isTrue);
  });

  test('should_bound_progress_when_over_target_or_target_is_zero', () {
    expect(credit.fraction, 1);
    expect(credit.belowTarget, isFalse);
    final unset = TotalData(name: '其他', actual: 3, full: 0);
    expect(unset.fraction, 0);
    expect(unset.belowTarget, isFalse);
  });

  test('should_not_throw_when_required_credits_is_negative', () {
    final module = ProgramModule.fromJson({
      'name': '异常模块',
      'requiredCredits': -1,
      'passedCredits': 2,
    });
    expect(module.credit.actual, 0);
    expect(module.credit.full, -1);
  });
}
