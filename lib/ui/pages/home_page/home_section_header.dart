import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Unified section header for sections on the home page.
///
/// Matches the title typography and height of [McPageHeader] while rendering
/// [trailing] directly (e.g. a [McSectionAction]) without wrapping it in a
/// glass action group.
class HomeSectionHeader extends StatelessWidget {
  const HomeSectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final Widget? trailing = this.trailing;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kToolbarHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: McSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                container: true,
                header: true,
                child: Text(title, style: McPageHeader.titleStyle),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: McSpacing.sm),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.widthOf(context) * 0.45,
                ),
                child: trailing,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
