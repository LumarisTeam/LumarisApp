import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/state/tile_edit_notifier.dart';

import '../../../features/actions/action_executor.dart';
import '../../../features/actions/action_settings.dart';
import '../../pages/home_page/home_section_header.dart';
import '../selection_sheet.dart';

/// Controls for entering and exiting tile edit mode
class TileEditControls extends ConsumerWidget {
  const TileEditControls({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final isEditMode = ref.watch(
      tileEditControllerProvider.select((value) => value.isEditMode),
    );
    final controller = ref.read(tileEditControllerProvider.notifier);

    return HomeSectionHeader(
      title: l10n.shortcuts,
      trailing: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: McSectionAction(
          key: ValueKey(isEditMode ? 'done_button' : 'edit_button'),
          icon: isEditMode ? CupertinoIcons.checkmark : CupertinoIcons.pencil,
          label: isEditMode ? l10n.done : l10n.edit,
          onPressed: controller.toggleEditMode,
        ),
      ),
    );
  }
}

/// Visual indicator for edit mode (optional overlay)
class EditModeIndicator extends ConsumerWidget {
  final Widget child;

  const EditModeIndicator({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isEditMode = ref.watch(
      tileEditControllerProvider.select((value) => value.isEditMode),
    );
    final colors = context.mc.colors;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: ShapeDecoration(
        shape: McSmoothCorners.shape(
          McRadii.controlBorder,
          side: isEditMode
              ? BorderSide(
                  color: colors.primary.withValues(alpha: 0.3),
                  width: 2,
                )
              : BorderSide.none,
        ),
      ),
      child: child,
    );
  }
}

/// Empty state message when all tiles are hidden
class EmptyTilesMessage extends StatelessWidget {
  const EmptyTilesMessage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return McCard.elevated(
      margin: const EdgeInsets.fromLTRB(
        McSpacing.md,
        0,
        McSpacing.md,
        McSpacing.xl,
      ),
      padding: EdgeInsets.zero,
      child: McEmpty.placeholder(
        card: false,
        title: l10n.noShortcuts,
        icon: CupertinoIcons.square_grid_2x2,
        description: l10n.addInEditMode,
      ),
    );
  }
}

/// Available tiles list for edit mode (shows hidden tiles)
class AvailableTilesList extends ConsumerWidget {
  const AvailableTilesList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tileEditState = ref.watch(tileEditControllerProvider);
    final controller = ref.read(tileEditControllerProvider.notifier);
    if (!tileEditState.isEditMode) return const SizedBox.shrink();
    final hidden = ref
        .watch(actionsProvider)
        .values
        .where((action) => !controller.isTileVisible(action.tileId))
        .toList();
    if (hidden.isEmpty) return const SizedBox.shrink();
    return McSection(
      margin: const EdgeInsets.fromLTRB(
        McSpacing.md,
        0,
        McSpacing.md,
        McSpacing.xl,
      ),
      children: [
        McListTile(
          leading: Icon(CupertinoIcons.add, color: context.mc.colors.success),
          title: Text(context.l10n.moreFunctions),
          onTap: () async {
            final id = await showSelectionSheet<String>(
              context: context,
              title: context.l10n.moreFunctions,
              items: (sheet) => [
                for (final action in hidden)
                  McListTile(
                    leading: ref
                        .read(actionSettingsProvider)
                        .iconWidget(action),
                    title: Text(action.title(context.l10n)),
                    onTap: () => Navigator.pop(sheet, action.tileId),
                  ),
              ],
            );
            if (id != null &&
                context.mounted &&
                !controller.isTileVisible(id)) {
              await controller.toggleVisibility(id);
            }
          },
        ),
      ],
    );
  }
}
