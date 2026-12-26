import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

/// 弹窗里的勾选行，点文字与点勾选框效果相同。
class UserKeyCheckRow extends StatelessWidget {
  const UserKeyCheckRow({
    super.key,
    required this.label,
    this.hint,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final hint = this.hint;
    return MergeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Row(
          children: [
            McCheckbox(value: value, onChanged: onChanged),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 15)),
                  if (hint != null)
                    Text(hint, style: McTextStyles.footnote(context)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
