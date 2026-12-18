import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../routes/router.dart';
import '../../../state/bus_tile_store.dart';
import 'campus_service_tile.dart';

class BusTile extends ConsumerWidget {
  const BusTile({super.key, this.customIcon});

  final Widget? customIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final bus = ref.watch(busTileStoreProvider);
    final colors = context.mc.colors;
    final bool hasBus = bus.busCount > 0;

    return CampusServiceTile(
      title: l10n.schoolBus,
      icon: CupertinoIcons.bus,
      customIcon: customIcon,
      accentColor: colors.success,
      content: bus.isLoading
          ? l10n.busLoading
          : hasBus
          ? '${bus.busCount}'
          : l10n.noBusToday,
      isLoading: bus.isLoading,
      isMetric: !bus.isLoading && hasBus,
      contentColor: !bus.isLoading && hasBus
          ? colors.label
          : colors.secondaryLabel,
      onTap: () => AppRouter.push(AppRoutes.schoolBus),
    );
  }
}
