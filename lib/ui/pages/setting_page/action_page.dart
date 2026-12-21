import 'package:flutter/services.dart';

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, CupertinoSwitch;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import '../../../core/extensions/localization_extensions.dart';
import '../../../core/utils/platform_utils.dart';
import '../../../features/actions/action_channel.dart';
import '../../../features/actions/action_executor.dart';
import '../../../features/actions/action_settings.dart';
import '../../../features/actions/app_action.dart';
import '../../../features/actions/school_actions.dart';
import '../../../routes/router.dart';
import '../../../state/tile_edit_notifier.dart';
import '../../components/page_scaffold.dart';
import '../../components/settings_group.dart';

enum ActionSection { all, menu, desktop, slots, external, detail }

Future<void> pinAction(BuildContext context, AppAction action) async {
  final text = context.l10n;
  final success = await ActionChannel.request(
    'pin',
    action.id,
    action.title(text),
  );
  if (!context.mounted) return;
  if (success) {
    McFeedback.showSuccess(context, message: text.widgetAddSuccess);
    return;
  }
  final openSettings = await showMcConfirmDialog(
    context: context,
    title: text.addToDesktop,
    message: text.actionPinUnconfirmed,
    confirmText: text.goToSettings,
    cancelText: text.cancel,
  );
  if (openSettings == true) await openAppSettings();
}

class ActionPage extends ConsumerWidget {
  const ActionPage({super.key, this.section = ActionSection.all, this.id});
  final ActionSection section;
  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final android = PlatformUtils.isAndroid;
    final ios = PlatformUtils.isIOS;
    final supported = switch (section) {
      ActionSection.all || ActionSection.detail => true,
      ActionSection.external || ActionSection.menu => android || ios,
      ActionSection.desktop || ActionSection.slots => android,
    };
    if (!supported) {
      return const ActionPage();
    }
    final text = context.l10n;
    final registry = ref.watch(actionsProvider);
    final settings = ref.watch(actionSettingsProvider);
    final tileState = ref.watch(tileEditControllerProvider);
    final action = registry[id];
    final titles = {
      ActionSection.all: text.shortcuts,
      ActionSection.menu: text.actionMenu,
      ActionSection.desktop: text.addToDesktop,
      ActionSection.external: text.actionAllow,
      ActionSection.slots: text.actionSlots,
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
    Widget menu(AppAction item) {
      final selected = settings.menu.contains(item.id);
      return toggle(
        section == ActionSection.detail ? text.actionMenu : item.title(text),
        selected,
        (value) {
          final ids = settings.menu.toList();
          if (value && ids.length >= 4) {
            feedback(text.actionLimit);
            return;
          }
          if (value) {
            ids.add(item.id);
          } else {
            ids.remove(item.id);
          }
          save(settings.changed('menu', ids));
        },
      );
    }

    Widget permission(AppAction item) {
      final login =
          item.access == ActionAccess.sensitive && settings.account == null;
      return toggle(
        section == ActionSection.detail ? text.actionAllow : item.title(text),
        settings.granted(item),
        !settings.external || login
            ? null
            : (value) => save(settings.authorize(item, value)),
        subtitle: login ? text.loginRequired : null,
      );
    }

    Future<void> bind(int index, String choice) async {
      final current = ref.read(actionSettingsProvider);
      final saved = await save(
        current.changed('slots', current.slots.toList()..[index] = choice),
      );
      if (saved && choice.isNotEmpty) {
        await ActionChannel.request(
          'tile',
          '$index',
          registry[choice]?.title(text) ?? text.shortcuts,
        );
      }
    }

    Future<void> choose(int? index) async {
      final choice = await showMcBottomSheet<String>(
        context: context,
        builder: (sheet) => SafeArea(
          child: ListView(
            children: [
              if (index == null)
                for (final (slot, bound) in settings.slots.indexed)
                  McListTile(
                    title: Text(
                      '${slot + 1} · ${registry[bound]?.title(text) ?? text.actionEmpty}',
                    ),
                    onTap: () => Navigator.pop(sheet, '$slot'),
                  )
              else ...[
                McListTile(
                  title: Text(text.actionEmpty),
                  onTap: () => Navigator.pop(sheet, ''),
                ),
                for (final item in registry.values)
                  McListTile(
                    leading: settings.iconWidget(item),
                    title: Text(item.title(text)),
                    onTap: () => Navigator.pop(sheet, item.id),
                  ),
              ],
            ],
          ),
        ),
      );
      if (choice != null && context.mounted) {
        await bind(index ?? int.parse(choice), index == null ? id! : choice);
      }
    }

    final children = <Widget>[
      if (section == ActionSection.all) ...[
        if (android || ios) ...[
          SettingsGroup(
            children: [
              entry(ActionSection.menu, CupertinoIcons.square_grid_2x2),
              if (android) ...[
                entry(ActionSection.desktop, CupertinoIcons.plus_square),
                entry(ActionSection.slots, CupertinoIcons.slider_horizontal_3),
              ],
              entry(ActionSection.external, CupertinoIcons.link),
            ],
          ),
          if (ios)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Text(
                text.iosShortcutGuide,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 24),
        ],
        SettingsSectionTitle(title: text.actionAll),
        const SizedBox(height: 12),
        SettingsGroup(
          children: [
            for (final item in registry.values)
              entry(ActionSection.detail, item.icon, item: item),
          ],
        ),
      ],
      if (section == ActionSection.desktop)
        SettingsGroup(
          children: [
            for (final item in registry.values)
              McListTile(
                leading: settings.iconWidget(item),
                title: Text(item.title(text)),
                trailing: Icon(
                  CupertinoIcons.plus_circle,
                  color: context.mc.colors.primary,
                ),
                onTap: () => pinAction(context, item),
              ),
          ],
        ),
      if (section == ActionSection.menu)
        SettingsGroup(
          children: [
            for (final missing in settings.menu.where(
              (key) => !registry.containsKey(key),
            ))
              toggle(
                text.actionUnavailable,
                true,
                (_) => save(
                  settings.changed(
                    'menu',
                    settings.menu.toList()..remove(missing),
                  ),
                ),
              ),
            for (final item in registry.values) menu(item),
          ],
        ),
      if (section == ActionSection.slots)
        SettingsGroup(
          children: [
            for (final (index, bound) in settings.slots.indexed)
              McListTile(
                title: Text(
                  '${index + 1} · ${registry[bound]?.title(text) ?? (bound.isEmpty ? text.actionEmpty : text.actionUnavailable)}',
                ),
                showChevron: true,
                onTap: () => choose(index),
              ),
          ],
        ),
      if (section == ActionSection.external)
        SettingsGroup(
          children: [
            toggle(
              text.actionAllow,
              settings.external,
              (value) => save(settings.changed('external', value)),
            ),
            for (final item in registry.values)
              if (item.access != ActionAccess.internal) permission(item),
          ],
        ),
      if (section == ActionSection.detail && action != null)
        SettingsGroup(
          children: [
            McListTile(
              leading: settings.iconWidget(action),
              title: Text(text.actionIcon),
              showChevron: true,
              onTap: () => chooseIcon(action),
            ),
            if (supportsEmbeddedBrowser(action))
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
            if (android || ios) menu(action),
            if (android) ...[
              McListTile(
                title: Text(text.addToDesktop),
                showChevron: true,
                onTap: () => pinAction(context, action),
              ),
              McListTile(
                title: Text(text.actionSlots),
                showChevron: true,
                onTap: () => choose(null),
              ),
            ],
            if ((android || ios) && action.access != ActionAccess.internal) ...[
              permission(action),
              if (android) ...[
                McListTile(
                  title: Text(text.actionIntentCopy),
                  subtitle: Text(
                    AppAction.intentAction,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                  ),
                  trailing: const Icon(CupertinoIcons.doc_on_doc),
                  onTap: () async {
                    await Clipboard.setData(
                      const ClipboardData(text: AppAction.intentAction),
                    );
                    feedback(text.copiedSuccess);
                  },
                ),
                McListTile(
                  title: Text(text.actionIntentIdCopy),
                  subtitle: Text(action.id, textDirection: TextDirection.ltr),
                  trailing: const Icon(CupertinoIcons.doc_on_doc),
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: action.id));
                    feedback(text.copiedSuccess);
                  },
                ),
              ],
              McListTile(
                title: Text(text.copyTooltip),
                subtitle: Text(
                  action.link,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                ),
                trailing: const Icon(CupertinoIcons.doc_on_doc),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: action.link));
                  feedback(text.linkCopiedToClipboard);
                },
              ),
            ],
          ],
        ),
    ];
    return PageScaffold.builder(
      title: titles[section]!,
      bodyBuilder: (context, safePadding) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              safePadding.left + 16,
              safePadding.top + 16,
              safePadding.right + 16,
              safePadding.bottom + 16,
            ),
            children: children,
          ),
        ),
      ),
    );
  }
}
