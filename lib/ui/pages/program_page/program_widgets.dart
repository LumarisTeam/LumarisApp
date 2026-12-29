import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/education/models/info_model.dart';
import '../../../features/education/models/program_module.dart';
import '../../components/study_credit_card.dart';

/// 去掉多余的小数位，例如 45.50 → 45.5。
String formatCredits(double value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

String auditStatusLabel(BuildContext context, String status) =>
    switch (status) {
      'PASSED' => context.l10n.auditPassed,
      'FAILED' => context.l10n.auditFailed,
      'TAKING' => context.l10n.auditTaking,
      'UNREPAIRED' => context.l10n.auditUnstudied,
      _ => context.l10n.auditUnknown,
    };

Color auditStatusColor(BuildContext context, String status) {
  final m = context.mc;
  return switch (status) {
    'PASSED' => m.success,
    'TAKING' => m.primary,
    'FAILED' => m.destructive,
    _ => m.tertiaryLabel,
  };
}

/// 模块是否已经完成。没有审核结果时只看学分。
bool isModuleDone(TotalData credit, ProgramModule? module) =>
    module == null ? !credit.belowTarget : !module.incomplete;

/// 模块进度的一行说明，例如“还需 21.5 学分 · 在读 3.5 学分 · 子模块 1 / 3”。
String moduleCaption(
  BuildContext context,
  TotalData credit,
  ProgramModule? module,
) {
  final l10n = context.l10n;
  final parts = [
    if (credit.full <= 0)
      l10n.creditTargetUnset
    else if (credit.belowTarget)
      l10n.creditsRemaining(formatCredits(credit.full - credit.actual)),
    if (module != null) ...[
      if (module.takingCredits > 0)
        '${l10n.auditTaking} ${l10n.creditUnit(formatCredits(module.takingCredits))}',
      if ((module.passedCredits ?? 0) > module.requiredCredits &&
          module.requiredCredits > 0)
        '${l10n.auditActual} ${l10n.creditUnit(formatCredits(module.passedCredits!))}',
      if (module.incomplete && module.requiredSubModules > 0)
        '${l10n.auditChildren} ${module.passedSubModules} / ${module.requiredSubModules}',
    ],
  ];
  if (parts.isNotEmpty) return parts.join(' · ');
  // 学分够了但审核没通过时，不能写成已达标。
  return module != null && module.incomplete
      ? auditStatusLabel(context, module.status)
      : l10n.creditTargetMet;
}

/// “已修 / 要求”，要求部分用次要颜色。
class CreditAmount extends StatelessWidget {
  const CreditAmount(this.credit, {super.key, this.fontSize = 15});

  final TotalData credit;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: formatCredits(credit.actual),
      children: [
        TextSpan(
          // 不换行空格，避免大字号时从斜杠处断开。
          text: '\u00A0/\u00A0${formatCredits(credit.full)}',
          style: TextStyle(
            fontSize: math.max(15, fontSize / 2),
            fontWeight: FontWeight.w400,
            color: context.mc.secondaryLabel,
          ),
        ),
      ],
    ),
    style: TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w600,
      color: context.mc.foreground,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

/// 学分进度条：深色是已修，浅色是在读。旁边都有文字，所以不朗读。
class CreditBar extends StatelessWidget {
  const CreditBar({
    super.key,
    required this.credit,
    this.taking = 0,
    this.height = 6,
  });

  final TotalData credit;
  final double taking;
  final double height;

  @override
  Widget build(BuildContext context) {
    final color = context.mc.primary;
    final withTaking = credit.full > 0
        ? ((credit.actual + taking) / credit.full).clamp(0.0, 1.0)
        : 0.0;
    Widget fill(double fraction, Color color) => FractionallySizedBox(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: fraction,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(height),
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: McGlass.trackFillOf(context)),
            if (taking > 0) fill(withTaking, color.withValues(alpha: 0.35)),
            fill(credit.fraction, color),
          ],
        ),
      ),
    );
  }
}

/// 页面顶部的学分总览。
class CreditOverviewCard extends StatelessWidget {
  const CreditOverviewCard({
    super.key,
    this.title,
    required this.credit,
    required this.module,
  });

  /// 页面标题已经写了模块名时不用再传。
  final String? title;
  final TotalData credit;

  /// 没有审核结果时为 null，此时不显示在读学分。
  final ProgramModule? module;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = context.mc;
    final taking = module?.takingCredits ?? 0;
    return McCard.flat(
      padding: const EdgeInsets.all(McSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?) ...[
            Semantics(
              header: true,
              child: Text(
                title,
                style: McTextStyles.subhead(context).copyWith(
                  fontWeight: FontWeight.w600,
                  color: m.secondaryLabel,
                ),
              ),
            ),
            const SizedBox(height: 2),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: CreditAmount(credit, fontSize: 34),
                ),
              ),
              if (credit.full > 0) ...[
                const SizedBox(width: McSpacing.sm),
                Text(
                  '${(credit.fraction * 100).floor()}%',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: m.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: McSpacing.sm),
          CreditBar(credit: credit, taking: taking, height: 8),
          const SizedBox(height: McSpacing.sm),
          Wrap(
            spacing: McSpacing.lg,
            runSpacing: McSpacing.xs,
            children: [
              _Legend(l10n.creditsEarned, credit.actual, color: m.primary),
              if (taking > 0)
                _Legend(
                  l10n.auditTaking,
                  taking,
                  color: m.primary.withValues(alpha: 0.35),
                ),
              if (credit.belowTarget)
                _Legend(
                  l10n.creditsNeeded,
                  credit.full - credit.actual,
                  color: m.quaternaryLabel,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.value, {required this.color});

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: McTextStyles.footnote(context)),
        const SizedBox(width: McSpacing.xxs),
        Text(
          formatCredits(value),
          style: McTextStyles.footnote(context).copyWith(
            color: context.mc.foreground,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

/// “全部 / 未完成”切换。
class IncompleteFilter extends StatelessWidget {
  const IncompleteFilter({
    super.key,
    required this.incompleteOnly,
    required this.onChanged,
  });

  final bool incompleteOnly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => McSegmentedControl<bool>(
    groupValue: incompleteOnly,
    onValueChanged: (value) {
      if (value != null) onChanged(value);
    },
    children: {
      false: Text(context.l10n.programFilterAll),
      true: Text(context.l10n.programFilterIncomplete),
    },
  );
}

/// 一个模块：未完成的带进度条，已完成的只留一行。
class ModuleTile extends StatelessWidget {
  const ModuleTile({
    super.key,
    required this.credit,
    required this.module,
    this.onTap,
  });

  final TotalData credit;
  final ProgramModule? module;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final m = context.mc;
    final done = isModuleDone(credit, module);
    final name = Text.rich(
      TextSpan(
        text: studyModuleName(credit.name),
        children: [
          if (done)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 6),
                child: Icon(
                  CupertinoIcons.checkmark_circle_fill,
                  size: 17,
                  color: m.success,
                  semanticLabel: context.l10n.auditPassed,
                ),
              ),
            ),
        ],
      ),
      style: McTextStyles.navTitle(
        context,
      ).copyWith(fontWeight: FontWeight.w500),
    );
    final amount = CreditAmount(credit);
    // 大字号下学分放到名称下面，避免把名称挤成一列。
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    return McListTile(
      onTap: onTap,
      showChevron: onTap != null,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: McSpacing.md,
        vertical: 14,
      ),
      title: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [name, if (credit.full > 0) amount],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(child: name),
                if (credit.full > 0) ...[
                  const SizedBox(width: McSpacing.sm),
                  amount,
                ],
              ],
            ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!done && credit.full > 0) ...[
            const SizedBox(height: 6),
            CreditBar(credit: credit, taking: module?.takingCredits ?? 0),
            const SizedBox(height: 6),
          ],
          Text(
            moduleCaption(context, credit, module),
            style: McTextStyles.footnote(
              context,
            ).copyWith(color: m.secondaryLabel),
          ),
        ],
      ),
    );
  }
}

/// 课程状态圆点。颜色之外，行尾另有成绩或状态文字。
class AuditDot extends StatelessWidget {
  const AuditDot(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      color: auditStatusColor(context, status),
      shape: BoxShape.circle,
    ),
  );
}
