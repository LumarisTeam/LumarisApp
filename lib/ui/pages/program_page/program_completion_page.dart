import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, CupertinoActivityIndicator;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/education/models/info_model.dart';
import '../../../features/education/models/program_module.dart';
import '../../../features/education/services/program_service.dart';
import 'program_module_page.dart';
import 'program_widgets.dart';

final programModulesProvider = FutureProvider.autoDispose
    .family<List<ProgramModule>, String>(
      (ref, type) => ProgramService.getModules(type),
    );

/// 一个培养方案（主修或辅修）的总体进度和各模块进度。
class ProgramCompletionPage extends ConsumerStatefulWidget {
  const ProgramCompletionPage({super.key, required this.data});
  final InfoModel? data;

  @override
  ConsumerState<ProgramCompletionPage> createState() =>
      _ProgramCompletionPageState();
}

class _ProgramCompletionPageState extends ConsumerState<ProgramCompletionPage> {
  bool _incompleteOnly = false;

  void _openModule(ProgramModule module) => Navigator.of(context).push(
    McPageRoute<void>(
      builder: (_) =>
          ProgramModulePage(module: module, incompleteOnly: _incompleteOnly),
    ),
  );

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
    final roots = modules.valueOrNull ?? const <ProgramModule>[];
    final root = ProgramModule.forPlan(roots, plan);
    // 审核结果比学籍学分更细；拿不到时退回学籍学分。
    final audit = root?.passedCredits == null ? null : root;
    final entries = [
      if (audit != null)
        for (final module in audit.children)
          (credit: module.credit, module: module as ProgramModule?)
      else
        for (final credit in plan.other)
          (credit: credit, module: ProgramModule.match(roots, plan, credit)),
    ];
    final visible = [
      for (final entry in entries)
        if (!_incompleteOnly || !isModuleDone(entry.credit, entry.module))
          entry,
    ];
    final outer = root?.outerCourses ?? const <ModuleCourse>[];
    final type = plan.type.trim();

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
          CreditOverviewCard(
            title: type.isEmpty
                ? l10n.totalCredits
                : l10n.studyCreditTitle(type),
            credit: audit?.credit ?? plan.total,
            module: audit,
          ),
          if (!modules.isLoading && (modules.hasError || root == null)) ...[
            const SizedBox(height: McSpacing.md),
            McSection(
              children: [
                McListTile(
                  leading: Icon(
                    CupertinoIcons.exclamationmark_triangle_fill,
                    size: 20,
                    color: context.mc.warning,
                  ),
                  title: Text(l10n.programLoadFailed),
                  trailing: Text(
                    l10n.retry,
                    style: TextStyle(color: context.mc.primary),
                  ),
                  onTap: () => ref.invalidate(provider),
                ),
              ],
            ),
          ],
          if (entries.isNotEmpty) ...[
            const SizedBox(height: McSpacing.xl),
            McSectionHeader(
              title: Text(l10n.itemizedCredits),
              trailing: audit != null && audit.requiredSubModules > 0
                  ? Text(
                      '${l10n.auditChildren} ${audit.passedSubModules} / ${audit.requiredSubModules}',
                      style: McTextStyles.footnote(context),
                    )
                  : null,
            ),
            IncompleteFilter(
              incompleteOnly: _incompleteOnly,
              onChanged: (value) => setState(() => _incompleteOnly = value),
            ),
            const SizedBox(height: McSpacing.sm),
            if (visible.isEmpty)
              McEmpty.placeholder(
                icon: CupertinoIcons.checkmark_circle,
                title: l10n.creditTargetMet,
                description: l10n.auditComplete,
              )
            else
              McSection(
                children: [
                  for (final (:credit, :module) in visible)
                    ModuleTile(
                      key: ObjectKey(module ?? credit),
                      credit: credit,
                      module: module,
                      onTap:
                          module == null ||
                              module.children.isEmpty && module.courses.isEmpty
                          ? null
                          : () => _openModule(module),
                    ),
                ],
              ),
          ],
          if (outer.isNotEmpty && !_incompleteOnly) ...[
            const SizedBox(height: McSpacing.xl),
            McSection(
              header: Text(l10n.auditOuter),
              children: [for (final course in outer) ProgramCourseTile(course)],
            ),
          ],
        ],
      ),
    );
  }
}
