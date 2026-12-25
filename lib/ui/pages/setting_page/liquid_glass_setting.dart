import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../state/settings_store.dart';

/// 液态玻璃开关，切换后立即生效。
class LiquidGlassSetting extends ConsumerWidget {
  const LiquidGlassSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      settingsStoreProvider.select((settings) => settings.liquidGlass),
    );
    return McListTile(
      leading: Icon(
        CupertinoIcons.drop,
        size: 20,
        color: context.mc.colors.primary,
      ),
      title: Text(context.l10n.liquidGlass),
      subtitle: Text(context.l10n.liquidGlassSubtitle),
      trailing: McSwitch(
        value: enabled,
        onChanged: ref.read(settingsStoreProvider.notifier).setLiquidGlass,
      ),
    );
  }
}
