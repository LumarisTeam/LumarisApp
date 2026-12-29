import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../core/services/app_locale_service.dart';
import '../../../state/settings_store.dart';

class LanguageSetting extends ConsumerWidget {
  const LanguageSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final localeCode = ref.watch(
      settingsStoreProvider.select((settings) => settings.localeCode),
    );

    return McMenuTile<AppLocaleCode>(
      leading: Icon(
        CupertinoIcons.globe,
        size: 20,
        color: context.mc.colors.primary,
      ),
      title: Text(l10n.language),
      selectedValue: localeCode,
      items: [
        for (final option in AppLocaleService.options)
          McPopoverMenuItem(
            value: option.code,
            label: option.labelBuilder(l10n),
            icon: option.code == AppLocaleCode.system
                ? CupertinoIcons.gear
                : CupertinoIcons.globe,
          ),
      ],
      onSelected: ref.read(settingsStoreProvider.notifier).setLocaleCode,
    );
  }
}
