import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../state/settings_store.dart';

class HomePageSetting extends ConsumerWidget {
  const HomePageSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsStoreProvider);
    final settingsStore = ref.read(settingsStoreProvider.notifier);
    final colors = context.mc.colors;
    final l10n = context.l10n;
    final pageNames = [
      l10n.home,
      l10n.schedulePage,
      l10n.scorePage,
      l10n.profilePage,
    ];

    return McListTile(
      leading: Icon(
        CupertinoIcons.rectangle_stack,
        size: 20,
        color: colors.primary,
      ),
      title: Text(l10n.firstPageOnLaunch),
      subtitle: Text(pageNames[settings.pageIndex]),
      showChevron: true,
      onTap: () async {
        final selected = await showMcActionSheet<int>(
          context: context,
          title: l10n.firstPageOnLaunch,
          options: [
            for (final (index, name) in pageNames.indexed)
              McActionSheetOption(value: index, label: name),
          ],
          selectedValue: settings.pageIndex,
          cancelText: l10n.cancel,
        );
        if (selected != null) {
          await settingsStore.setPageIndex(selected);
        }
      },
    );
  }
}
