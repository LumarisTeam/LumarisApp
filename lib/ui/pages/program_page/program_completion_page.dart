import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, CupertinoActivityIndicator;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/education/models/info_model.dart';
import '../../../features/education/models/program_module.dart';
import '../../../features/education/services/program_service.dart';
import '../../components/study_credit_card.dart';

final programModulesProvider = FutureProvider.autoDispose
    .family<List<ProgramModule>, String>(
      (ref, type) => ProgramService.getModules(type),
    );

String _number(double value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

class ProgramCompletionPage extends ConsumerStatefulWidget {
  const ProgramCompletionPage({super.key, required this.data});
  final InfoModel? data;

  @override
  ConsumerState<ProgramCompletionPage> createState() =>
      _ProgramCompletionPageState();
}

class _ProgramCompletionPageState extends ConsumerState<ProgramCompletionPage> {
  bool _belowOnly = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final plan = widget.data;
    if (plan == null) {
      return McPageScaffold(
        title: l10n.programCompletion,
        navigationBarStyle: McNavigationBarStyle.compact,
        child: Center(child: Text(l10n.noData)),
      );
    }
    final provider = programModulesProvider(plan.type.trim());
    final modules = ref.watch(provider);
    final roots = modules.value ?? const <ProgramModule>[];
    final root = ProgramModule.forPlan(roots, plan);
    final audited = root != null && root.passedCredits != null;
    final visible = [
      if (audited) ...[
        for (final item in root.children)
          if (!_belowOnly || item.incomplete)
            (credit: item.credit, module: item),
      ] else
        for (final credit in plan.other)
          if (!_belowOnly || credit.belowTarget)
            (credit: credit, module: ProgramModule.match(roots, plan, credit)),
    ];
    return McPageScaffold(
      title: l10n.programCompletion,
      navigationBarStyle: McNavigationBarStyle.compact,
      trailing: IconButton(
        tooltip: modules.isLoading ? l10n.refreshingData : l10n.refreshData,
        onPressed: modules.isLoading ? null : () => ref.invalidate(provider),
        icon: modules.isLoading
            ? const CupertinoActivityIndicator()
            : const Icon(CupertinoIcons.arrow_clockwise),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Overview(
            type: plan.type,
            credit: audited ? root.credit : plan.total,
            audit: audited ? root : null,
          ),
          if (plan.other.isNotEmpty ||
              audited ||
              modules.isLoading ||
              modules.hasError) ...[
            const SizedBox(height: McSpacing.md),
            McSectionHeader(
              title: Text(l10n.itemizedCredits),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      audited ? l10n.auditIncomplete : l10n.belowTargetOnly,
                      style: McTextStyles.footnote(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    label: audited
                        ? l10n.auditIncomplete
                        : l10n.belowTargetOnly,
                    child: McSwitch(
                      value: _belowOnly,
                      onChanged: (value) => setState(() => _belowOnly = value),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            if (!modules.isLoading && (modules.hasError || root == null))
              Padding(
                padding: const EdgeInsets.only(bottom: McSpacing.sm),
                child: McButton.secondary(
                  onPressed: () => ref.invalidate(provider),
                  child: Text('${l10n.programLoadFailed} · ${l10n.retry}'),
                ),
              ),
            if (visible.isNotEmpty)
              McSection(
                children: [
                  for (final entry in visible)
                    _ModuleRow(
                      key: ObjectKey(entry.module ?? entry.credit),
                      credit: entry.credit,
                      module: entry.module,
                      incompleteOnly: _belowOnly,
                    ),
                ],
              ),
            if (visible.isEmpty && _belowOnly)
              Center(
                child: Text(
                  audited ? l10n.auditComplete : l10n.creditTargetMet,
                ),
              ),
            if (root != null &&
                root.outerCourses.isNotEmpty &&
                !_belowOnly) ...[
              const SizedBox(height: McSpacing.xl),
              McSection(
                header: Text(l10n.auditOuter),
                children: [
                  for (final course in root.outerCourses) _CourseRow(course),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

String _remaining(BuildContext context, TotalData credit) {
  final l = context.l10n;
  if (credit.full <= 0) return l.creditTargetUnset;
  return credit.belowTarget
      ? l.creditsRemaining(_number(credit.full - credit.actual))
      : l.creditTargetMet;
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.type,
    required this.credit,
    required this.audit,
  });
  final String type;
  final TotalData credit;
  final ProgramModule? audit;

  @override
  Widget build(BuildContext context) {
    final root = audit;
    return McCard.flat(
      padding: const EdgeInsets.all(McSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StudyCreditHeader(type: type, total: credit),
          const SizedBox(height: 8),
          DefaultTextStyle.merge(
            style: McTextStyles.footnote(context),
            child: OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: 12,
              overflowSpacing: 4,
              children: [
                Text(context.l10n.earnedRequired),
                Text(
                  _remaining(context, credit),
                  style: TextStyle(
                    color: context.mc.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (root != null && root.requiredSubModules > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _AuditSummary(root),
            ),
        ],
      ),
    );
  }
}

String _status(BuildContext context, String value) => switch (value) {
  'PASSED' => context.l10n.auditPassed,
  'FAILED' => context.l10n.auditFailed,
  'TAKING' => context.l10n.auditTaking,
  'UNREPAIRED' => context.l10n.auditUnstudied,
  _ => context.l10n.auditUnknown,
};

class _ModuleRow extends StatefulWidget {
  const _ModuleRow({
    super.key,
    required this.credit,
    required this.module,
    required this.incompleteOnly,
    this.depth = 0,
  });
  final TotalData credit;
  final ProgramModule? module;
  final bool incompleteOnly;
  final int depth;

  @override
  State<_ModuleRow> createState() => _ModuleRowState();
}

class _ModuleRowState extends State<_ModuleRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.module;
    final credit = widget.credit;
    final m = context.mc;
    final top = widget.depth == 0;
    final children = item?.children.where(
      (child) => !widget.incompleteOnly || child.incomplete,
    );
    final courses = item?.courses.where(
      (course) => !widget.incompleteOnly || course.status != 'PASSED',
    );
    final expandable =
        (children?.isNotEmpty ?? false) || (courses?.isNotEmpty ?? false);
    final open = expandable && _expanded;
    final duration = McMotion.reduceMotionOf(context)
        ? Duration.zero
        : McMotion.standard;
    final indent = 16.0 + 12 * widget.depth.clamp(0, 3);
    final contents = !open
        ? const SizedBox.shrink()
        : ColoredBox(
            color: m.surfaceSunken.withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final child in children!)
                  _ModuleRow(
                    key: ObjectKey(child),
                    credit: child.credit,
                    module: child,
                    incompleteOnly: widget.incompleteOnly,
                    depth: widget.depth + 1,
                  ),
                for (final course in courses!)
                  _CourseRow(course, indent: indent + 12),
              ],
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: expandable ? open : null,
          child: McListTile(
            onTap: expandable
                ? () => setState(() => _expanded = !_expanded)
                : null,
            contentPadding: EdgeInsets.fromLTRB(
              indent,
              top ? 16 : 12,
              16,
              top ? 16 : 12,
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OverflowBar(
                  alignment: MainAxisAlignment.spaceBetween,
                  spacing: 10,
                  overflowSpacing: 4,
                  children: [
                    Text(
                      credit.name,
                      style: TextStyle(
                        fontSize: top ? 17 : 15,
                        fontWeight: top ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                    if (top)
                      Text(
                        '${_number(credit.actual)} / ${_number(credit.full)}',
                        style: TextStyle(
                          fontSize: 15,
                          color: m.secondaryLabel,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                if (top && credit.full > 0) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: credit.fraction,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(3),
                    color: item?.status == 'PASSED' ? m.success : m.primary,
                    backgroundColor: McGlass.trackFillOf(context),
                  ),
                  const SizedBox(height: 4),
                ],
              ],
            ),
            subtitle: OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: 8,
              overflowSpacing: 4,
              children: [
                if (top && (item?.status != 'FAILED' || credit.belowTarget))
                  Text(_remaining(context, credit)),
                if (item != null) _AuditSummary(item, showCredits: !top),
              ],
            ),
            trailing: expandable
                ? AnimatedRotation(
                    turns: open ? 0.25 : 0,
                    duration: duration,
                    curve: McMotion.defaultCurve,
                    child: Icon(
                      CupertinoIcons.chevron_right,
                      size: 16,
                      color: m.tertiaryLabel,
                    ),
                  )
                : null,
          ),
        ),
        if (duration == Duration.zero)
          contents
        else
          AnimatedSize(
            duration: duration,
            curve: McMotion.defaultCurve,
            alignment: Alignment.topCenter,
            child: contents,
          ),
      ],
    );
  }
}

class _AuditSummary extends StatelessWidget {
  const _AuditSummary(this.item, {this.showCredits = false});
  final ProgramModule item;
  final bool showCredits;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final details = [
      if (item.status.isNotEmpty) _status(context, item.status),
      if (showCredits)
        l.creditUnit(
          item.passedCredits == null
              ? _number(item.requiredCredits)
              : '${_number(item.credit.actual)} / ${_number(item.requiredCredits)}',
        ),
      if ((item.passedCredits ?? 0) > item.requiredCredits)
        '${l.auditActual} ${l.creditUnit(_number(item.passedCredits!))}',
      if (item.takingCredits > 0)
        '${l.auditTaking} ${l.creditUnit(_number(item.takingCredits))}',
      if (item.requiredSubModules > 0)
        '${l.auditChildren} ${item.passedSubModules} / ${item.requiredSubModules}',
    ];
    return Text(details.join(' · '), style: McTextStyles.footnote(context));
  }
}

class _CourseRow extends StatelessWidget {
  const _CourseRow(this.course, {this.indent = 16});
  final double indent;
  final ModuleCourse course;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.mc;
    final details = [
      if (course.compulsory != null)
        course.compulsory! ? l.auditRequired : l.auditElective,
      l.creditUnit(_number(course.credits)),
      if (course.terms.isNotEmpty) '${l.auditTerm} ${course.terms.join(", ")}',
    ];
    final results = [
      if (course.code.isNotEmpty) course.code,
      if (course.grade.isNotEmpty && course.grade != '--')
        l.gradeLabel(course.grade),
      if (course.gp.isNotEmpty) l.gpaLabel(course.gp),
      if (course.systemStatus.isNotEmpty &&
          course.systemStatus != course.status)
        '${l.auditSystem} ${_status(context, course.systemStatus)}',
      if (course.remark.isNotEmpty && course.remark != '--') course.remark,
    ];
    final label = Text(
      _status(context, course.status),
      style: TextStyle(
        fontFamily: Theme.of(context).textTheme.labelSmall?.fontFamily,
      ),
    );
    return McListTile(
      contentPadding: EdgeInsets.fromLTRB(indent, 10, 16, 10),
      title: Text(
        course.name,
        style: McTextStyles.subhead(
          context,
        ).copyWith(fontWeight: FontWeight.w500),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(details.join(' · ')),
          if (results.isNotEmpty) Text(results.join(' · ')),
        ],
      ),
      trailing: switch (course.status) {
        '' => null,
        'PASSED' => McBadge.success(child: label),
        'TAKING' => McBadge(
          backgroundColor: m.primary.withValues(alpha: 0.12),
          foregroundColor: m.primary,
          child: label,
        ),
        'FAILED' => McBadge.warning(child: label),
        _ => McBadge.neutral(child: label),
      },
    );
  }
}
