import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/education/models/program_module.dart';
import '../../components/study_credit_card.dart';
import 'program_widgets.dart';

/// 培养方案中一个模块的子模块和课程。
class ProgramModulePage extends StatefulWidget {
  const ProgramModulePage({
    super.key,
    required this.module,
    this.incompleteOnly = false,
  });

  final ProgramModule module;
  final bool incompleteOnly;

  @override
  State<ProgramModulePage> createState() => _ProgramModulePageState();
}

class _ProgramModulePageState extends State<ProgramModulePage> {
  late bool _incompleteOnly = widget.incompleteOnly;

  /// 没完成的排在前面，同一状态保持教务系统的顺序。
  static const _order = ['FAILED', 'UNREPAIRED', 'TAKING', '', 'PASSED'];

  List<ModuleCourse> _coursesOf(ProgramModule module) {
    int rank(ModuleCourse course) {
      final index = _order.indexOf(course.status);
      return index < 0 ? _order.indexOf('') : index;
    }

    final courses = [
      for (final (index, course) in module.courses.indexed)
        if (!_incompleteOnly || course.status != 'PASSED') (index, course),
    ];
    courses.sort((a, b) {
      final byStatus = rank(a.$2).compareTo(rank(b.$2));
      return byStatus != 0 ? byStatus : a.$1.compareTo(b.$1);
    });
    return [for (final (_, course) in courses) course];
  }

  /// 子模块依次平铺，不再层层缩进。
  Iterable<Widget> _sectionsOf(
    ProgramModule module, {
    required bool isRoot,
  }) sync* {
    if (!isRoot && _incompleteOnly && !module.incomplete) return;
    if (!isRoot && module.courses.isEmpty && module.children.isEmpty) {
      yield SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: McSpacing.lg),
          child: McSection(
            children: [ModuleTile(credit: module.credit, module: module)],
          ),
        ),
      );
      return;
    }
    final courses = _coursesOf(module);
    if (!isRoot) yield SliverToBoxAdapter(child: _ModuleHeader(module));
    if (courses.isNotEmpty) {
      yield McSliverSection(
        itemCount: courses.length,
        itemBuilder: (context, index) => ProgramCourseTile(courses[index]),
      );
      yield const SliverToBoxAdapter(child: SizedBox(height: McSpacing.lg));
    }
    for (final child in module.children) {
      yield* _sectionsOf(child, isRoot: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final module = widget.module;
    final sections = _sectionsOf(module, isRoot: true).toList();
    final empty =
        _incompleteOnly &&
        !sections.any((sliver) => sliver is McSliverSection) &&
        !module.children.any((child) => child.incomplete);
    return McPageScaffold(
      title: studyModuleName(module.name),
      navigationBarStyle: McNavigationBarStyle.compact,
      slivers: [
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final page = McResponsive.pagePadding(
              context,
              narrow: 16,
              wide: 24,
            );
            final safe = MediaQuery.paddingOf(context);
            final spare =
                (constraints.crossAxisExtent -
                    McResponsive.contentMaxWidth(context)) /
                2;
            return SliverPadding(
              padding: EdgeInsets.fromLTRB(
                math.max(spare, safe.left + page.left),
                page.top,
                math.max(spare, safe.right + page.right),
                page.bottom,
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: CreditOverviewCard(
                      credit: module.credit,
                      module: module,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: McSpacing.lg,
                      ),
                      child: IncompleteFilter(
                        incompleteOnly: _incompleteOnly,
                        onChanged: (value) =>
                            setState(() => _incompleteOnly = value),
                      ),
                    ),
                  ),
                  if (empty)
                    McSliverCenter(
                      child: McEmpty.placeholder(
                        icon: CupertinoIcons.checkmark_circle,
                        title: context.l10n.creditTargetMet,
                        description: context.l10n.auditComplete,
                      ),
                    )
                  else
                    ...sections,
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ModuleHeader extends StatelessWidget {
  const _ModuleHeader(this.module);

  final ProgramModule module;

  @override
  Widget build(BuildContext context) {
    final credit = module.credit;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, McSpacing.xs),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 放不下时学分换到下一行。
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: McSpacing.sm,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    module.name,
                    style: McTextStyles.navTitle(context).copyWith(
                      height: 22 / 17,
                      fontWeight: FontWeight.w600,
                      color: context.mc.foreground,
                    ),
                  ),
                ),
                if (credit.full > 0) CreditAmount(credit),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              moduleCaption(context, credit, module),
              style: McTextStyles.footnote(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// 一门课程：左侧是状态，右侧是成绩；没有成绩时写明状态。
class ProgramCourseTile extends StatelessWidget {
  const ProgramCourseTile(this.course, {super.key});

  final ModuleCourse course;

  static String? _text(String value) =>
      value.isEmpty || value == '--' ? null : value;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = context.mc;
    final grade = _text(course.grade);
    final gp = _text(course.gp);
    final status = course.status;
    final details = [
      l10n.creditUnit(formatCredits(course.credits)),
      if (course.compulsory case final compulsory?)
        compulsory ? l10n.auditRequired : l10n.auditElective,
      if (course.terms.isNotEmpty)
        '${l10n.auditTerm} ${course.terms.join(', ')}',
    ];
    final notes = [
      ?_text(course.code),
      if (course.systemStatus.isNotEmpty && course.systemStatus != status)
        '${l10n.auditSystem} ${auditStatusLabel(context, course.systemStatus)}',
      ?_text(course.remark),
    ];
    final statusText = status.isEmpty
        ? null
        : auditStatusLabel(context, status);

    return McListTile(
      leading: AuditDot(status),
      title: Text(course.name, style: McTextStyles.callout(context)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(details.join(' · ')),
          if (notes.isNotEmpty) Text(notes.join(' · ')),
        ],
      ),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (grade != null)
            Semantics(
              label: l10n.gradeLabel(grade),
              excludeSemantics: true,
              child: Text(
                grade,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: status == 'FAILED' ? m.destructive : m.foreground,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          // 圆点不朗读，所以通过的课程没有成绩时也要写出状态。
          if (statusText != null && (grade == null || status != 'PASSED'))
            Text(
              statusText,
              style: TextStyle(
                fontSize: 13,
                color: status == 'FAILED' || status == 'TAKING'
                    ? auditStatusColor(context, status)
                    : m.secondaryLabel,
              ),
            )
          else if (gp != null)
            Text(
              l10n.gpaLabel(gp),
              style: McTextStyles.footnote(
                context,
              ).copyWith(color: m.secondaryLabel),
            ),
        ],
      ),
    );
  }
}
