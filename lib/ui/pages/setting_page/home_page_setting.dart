import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../state/settings_store.dart';

class HomePageSetting extends ConsumerWidget {
  const HomePageSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pageIndex = ref.watch(
      settingsStoreProvider.select((settings) => settings.pageIndex),
    );

    return McMenuTile<int>(
      leading: Icon(
        CupertinoIcons.rectangle_stack,
        size: 20,
        color: context.mc.colors.primary,
      ),
      title: Text(l10n.firstPageOnLaunch),
      selectedValue: pageIndex,
      items: [
        McPopoverMenuItem(
          value: 0,
          label: l10n.home,
          icon: CupertinoIcons.house,
        ),
        McPopoverMenuItem(
          value: 1,
          label: l10n.schedulePage,
          icon: CupertinoIcons.calendar,
        ),
        McPopoverMenuItem(
          value: 2,
          label: l10n.scorePage,
          icon: CupertinoIcons.chart_bar,
        ),
        McPopoverMenuItem(
          value: 3,
          label: l10n.profilePage,
          icon: CupertinoIcons.person,
        ),
      ],
      onSelected: ref.read(settingsStoreProvider.notifier).setPageIndex,
    );
  }
}
