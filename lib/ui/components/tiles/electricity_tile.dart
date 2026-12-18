import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../routes/router.dart';
import '../../../state/electricity_store.dart';
import 'campus_service_tile.dart';

class ElectricityTile extends ConsumerWidget {
  const ElectricityTile({super.key, this.customIcon});

  final Widget? customIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final electricity = ref.watch(electricityStoreProvider);
    final colors = context.mc.colors;
    final bool hasData = !electricity.isLoading && electricity.hasData;
    final bool isLow = hasData && electricity.electricity <= 10;

    return CampusServiceTile(
      title: l10n.electricity,
      icon: CupertinoIcons.bolt_fill,
      customIcon: customIcon,
      accentColor: isLow
          ? colors.danger
          : hasData
          ? colors.primary
          : colors.secondaryLabel,
      content: electricity.isLoading
          ? l10n.electricityLoading
          : hasData
          ? '¥${electricity.electricity.toStringAsFixed(2)}'
          : electricity.hasConfiguredSource
          ? l10n.electricityNoData
          : l10n.tapToSubscribe,
      isLoading: electricity.isLoading,
      isMetric: hasData,
      contentColor: isLow
          ? colors.danger
          : hasData
          ? colors.label
          : colors.secondaryLabel,
      onTap: () => AppRouter.push(AppRoutes.electricity),
    );
  }
}
