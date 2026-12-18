import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/state/tile_edit_notifier.dart';
import 'package:ios_club_app/ui/components/empty_widget.dart';

import '../../../features/actions/action_executor.dart';
import '../../../features/actions/action_settings.dart';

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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Title
          Text(
            l10n.shortcuts,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),

          // Edit/Done button
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: isEditMode
                ? _buildDoneButton(context, controller)
                : _buildEditButton(context, controller),
          ),
        ],
      ),
    );
  }

  /// Build edit button
  Widget _buildEditButton(BuildContext context, TileEditNotifier controller) {
    final l10n = context.l10n;
    final colors = context.mc.colors;

    return TextButton.icon(
      key: const ValueKey('edit_button'),
      onPressed: () => controller.toggleEditMode(),
      icon: const Icon(CupertinoIcons.pencil, size: 18),
      label: Text(l10n.edit),
      style: TextButton.styleFrom(
        foregroundColor: colors.primary,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }

  /// Build done button
  Widget _buildDoneButton(BuildContext context, TileEditNotifier controller) {
    final l10n = context.l10n;
    final colors = context.mc.colors;

    return ElevatedButton.icon(
      key: const ValueKey('done_button'),
      onPressed: () => controller.toggleEditMode(),
      icon: const Icon(CupertinoIcons.checkmark, size: 18),
      label: Text(l10n.done),
      style: ElevatedButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: colors.onAccent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        elevation: 2,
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
      margin: const EdgeInsets.all(16),
      padding: EdgeInsets.zero,
      child: EmptyWidget(
        title: l10n.noShortcuts,
        icon: CupertinoIcons.square_grid_2x2,
        subtitle: l10n.addInEditMode,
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: McCard.elevated(
        padding: EdgeInsets.zero,
        child: McListTile(
          leading: Icon(CupertinoIcons.add, color: context.mc.colors.success),
          title: Text(context.l10n.moreFunctions),
          onTap: () async {
            final id = await showMcBottomSheet<String>(
              context: context,
              builder: (sheet) => SafeArea(
                child: ListView(
                  children: [
                    for (final action in hidden)
                      McListTile(
                        leading: ref
                            .read(actionSettingsProvider)
                            .iconWidget(action),
                        title: Text(action.title(context.l10n)),
                        onTap: () => Navigator.pop(sheet, action.tileId),
                      ),
                  ],
                ),
              ),
            );
            if (id != null &&
                context.mounted &&
                !controller.isTileVisible(id)) {
              await controller.toggleVisibility(id);
            }
          },
        ),
      ),
    );
  }
}
