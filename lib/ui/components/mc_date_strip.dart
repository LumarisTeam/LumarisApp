import 'package:intl/intl.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/extensions/localization_extensions.dart';

/// 横向日期条：今天 / 明天 / 星期几 + 月日。
///
/// 从校车页的 `_BusDateStrip` 抽出来，供空教室查询等页面复用。
class McDateStrip extends StatelessWidget {
  const McDateStrip({
    super.key,
    required this.dates,
    required this.selectedDate,
    required this.onSelected,
  });

  final List<DateTime> dates;
  final DateTime? selectedDate;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final String locale = Localizations.localeOf(context).toString();
    final DateFormat weekday = DateFormat.E(locale);
    final DateFormat monthDay = DateFormat.Md(locale);
    final DateFormat fullDate = DateFormat.yMMMMEEEEd(locale);
    final m = context.mc;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 4,
        children: [
          for (final (int index, DateTime date) in dates.indexed)
            Builder(
              builder: (context) {
                final bool selected = DateUtils.isSameDay(date, selectedDate);
                final String title = switch (index) {
                  0 => l10n.busDateToday,
                  1 => l10n.busDateTomorrow,
                  _ => weekday.format(date),
                };
                return Semantics(
                  label: fullDate.format(date),
                  selected: selected,
                  child: McButton.ghost(
                    onPressed: () => onSelected(index),
                    padding: EdgeInsets.zero,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: selected ? m.colors.primarySoft : null,
                        shape: McSmoothCorners.shape(McRadii.navigationBorder),
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 62,
                          minHeight: 56,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: ExcludeSemantics(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 2,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    color: selected
                                        ? m.foreground
                                        : m.secondaryLabel,
                                    fontSize: 14,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                Text(monthDay.format(date), style: m.textMuted),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
