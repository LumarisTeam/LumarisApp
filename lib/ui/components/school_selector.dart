import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/extensions/localization_extensions.dart';
import '../../features/basic/models/school.dart';

class SchoolSelector extends StatelessWidget {
  const SchoolSelector({
    super.key,
    required this.selectedSchool,
    required this.onChanged,
    this.schools,
  });

  final School? selectedSchool;
  final ValueChanged<School> onChanged;
  final List<School>? schools;

  @override
  Widget build(BuildContext context) {
    final List<School> allSchools = schools ?? School.fallbackList;
    final Color? iconColor = Theme.of(
      context,
    ).textTheme.bodyMedium?.color?.withValues(alpha: 0.5);

    return McPopoverMenu<String>(
      matchTriggerWidth: true,
      selectedValue: selectedSchool?.code,
      items: [
        for (final School school in allSchools)
          McPopoverMenuItem<String>(
            value: school.code,
            label: school.name,
            icon: CupertinoIcons.building_2_fill,
          ),
      ],
      onSelected: (String code) {
        for (final School school in allSchools) {
          if (school.code == code) {
            onChanged(school);
            return;
          }
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: McSpacing.md,
          vertical: McSpacing.md,
        ),
        child: Row(
          children: [
            Icon(CupertinoIcons.building_2_fill, color: iconColor, size: 18),
            const SizedBox(width: McSpacing.sm),
            Expanded(
              child: McSeparatorAnchor(
                child: Text(
                  selectedSchool?.name ?? context.l10n.selectSchool,
                  style: McTextStyles.navTitle(context),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            Icon(CupertinoIcons.chevron_down, color: iconColor, size: 16),
          ],
        ),
      ),
    );
  }
}
