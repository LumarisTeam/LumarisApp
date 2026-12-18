import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoSwitch;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/extensions/localization_extensions.dart';
import '../../../core/utils/platform_utils.dart';
import '../../../features/actions/action_executor.dart';
import '../../../features/actions/action_settings.dart';
import '../../../features/actions/app_action.dart';
import '../../../features/actions/school_actions.dart';
import '../../../routes/router.dart';
import '../../../state/tile_edit_notifier.dart';
import '../../components/page_app_bar.dart';
import '../../components/settings_group.dart';

enum ActionSection { all, detail }

class ActionPage extends ConsumerWidget {
  const ActionPage({super.key, this.section = ActionSection.all, this.id});
  final ActionSection section;
  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final android = PlatformUtils.isAndroid;
    final text = context.l10n;
    final registry = ref.watch(actionsProvider);
    final settings = ref.watch(actionSettingsProvider);
    final tileState = ref.watch(tileEditControllerProvider);
    final action = registry[id];
    final titles = {
      ActionSection.all: text.shortcuts,
      ActionSection.detail: action?.title(text) ?? text.actionUnavailable,
    };
    void feedback(String message) {
      if (context.mounted) McFeedback.showMessage(context, message: message);
    }

    Future<bool> save(ActionSettings next) async {
      try {
        await ref.read(actionSettingsProvider.notifier).save(next);
        return true;
      } catch (_) {
        feedback(text.saveFailedRetry);
        return false;
      }
    }

    Future<void> chooseIcon(AppAction item) async {
      final choice = await showMcBottomSheet<String>(
        context: context,
        scrollable: true,
        builder: (sheet) => Column(
          children: [
            McListTile(
              title: Text(text.systemDefault),
              leading: Icon(item.icon),
              onTap: () => Navigator.pop(sheet, ''),
            ),
            McListTile(
              title: const Text('Emoji'),
              leading: const Text('🎨'),
              onTap: () => Navigator.pop(sheet, 'emoji'),
            ),
            Wrap(
              children: [
                for (final option in builtInActions)
                  IconButton(
                    tooltip: option.title(text),
                    icon: Icon(option.icon),
                    onPressed: () => Navigator.pop(sheet, option.id),
                  ),
              ],
            ),
          ],
        ),
      );
      if (choice == null || !context.mounted) return;
      var value = choice;
      if (choice == 'emoji') {
        final input = await showMcInputDialog(
          context: context,
          title: 'Emoji',
          message: text.actionIcon,
          hintText: '📚',
          confirmText: text.save,
          cancelText: text.cancel,
        );
        if (input == null || !context.mounted) return;
        value = input.trim();
        if (value.length > 32 || value.characters.length != 1) {
          feedback(text.actionEmojiHint);
          return;
        }
      }
      await save(
        ref.read(actionSettingsProvider).changed('icon:${item.id}', value),
      );
    }

    Widget entry(ActionSection target, IconData icon, {AppAction? item}) =>
        McListTile(
          leading: item == null
              ? Icon(icon, size: 20)
              : settings.iconWidget(item),
          title: Text(item?.title(text) ?? titles[target]!),
          showChevron: true,
          onTap: () => AppRouter.push(
            Uri(
              path: AppRoutes.actions,
              queryParameters: {
                'section': target.name,
                if (item != null) 'id': item.id,
              },
            ).toString(),
          ),
        );
    Widget toggle(
      String title,
      bool value,
      ValueChanged<bool>? update, {
      String? subtitle,
    }) => McListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: CupertinoSwitch(value: value, onChanged: update),
    );
    final children = <Widget>[
      if (section == ActionSection.all) ...[
        SettingsSectionTitle(title: text.actionAll),
        const SizedBox(height: 12),
        SettingsGroup(
          children: [
            for (final item in registry.values)
              entry(ActionSection.detail, item.icon, item: item),
          ],
        ),
      ],
      if (section == ActionSection.detail && action != null)
        SettingsGroup(
          children: [
            McListTile(
              leading: settings.iconWidget(action),
              title: Text(text.actionIcon),
              showChevron: true,
              onTap: () => chooseIcon(action),
            ),
            if (android && action.target != null)
              toggle(
                text.actionBrowser,
                settings.inBrowser(action),
                (value) => save(settings.browser(action, value)),
                subtitle:
                    action.preferBrowser && isSeatReservation(action.target)
                    ? text.reservationBrowserHint
                    : text.actionBrowserHint,
              ),
            toggle(
              text.addToHome,
              tileState.config.configurations.any(
                (tile) => tile.id == action.tileId && tile.isVisible,
              ),
              tileState.isLoading
                  ? null
                  : (_) async {
                      try {
                        await ref
                            .read(tileEditControllerProvider.notifier)
                            .toggleVisibility(action.tileId);
                      } catch (_) {
                        feedback(text.saveFailedRetry);
                      }
                    },
            ),
          ],
        ),
    ];
    return Scaffold(
      appBar: PageAppBar(title: titles[section]!),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}
