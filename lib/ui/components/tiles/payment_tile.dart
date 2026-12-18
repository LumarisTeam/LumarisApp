import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../core/utils/error_message_resolver.dart';
import '../../../routes/router.dart';
import '../../../state/payment_store.dart';
import 'campus_service_tile.dart';

class PaymentTile extends ConsumerWidget {
  const PaymentTile({super.key, this.customIcon});

  final Widget? customIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final payment = ref.watch(paymentStoreProvider);
    final colors = context.mc.colors;
    final bool hasData = !payment.isLoading && payment.hasData;
    final bool isLow = hasData && payment.totalRecharge <= 10;
    final bool hasError =
        !payment.isLoading && !hasData && payment.errorMessage.isNotEmpty;

    return CampusServiceTile(
      title: l10n.campusCardBalance,
      icon: CupertinoIcons.money_yen_circle_fill,
      customIcon: customIcon,
      accentColor: isLow
          ? colors.danger
          : hasData
          ? colors.warning
          : colors.secondaryLabel,
      content: payment.isLoading
          ? l10n.readingPaymentCard
          : hasData
          ? '¥${payment.totalRecharge.toStringAsFixed(2)}'
          : hasError
          ? resolveErrorMessage(payment.errorMessage, l10n)
          : l10n.tapToView,
      isLoading: payment.isLoading,
      isMetric: hasData,
      contentColor: isLow || hasError
          ? colors.danger
          : hasData
          ? colors.label
          : colors.secondaryLabel,
      onTap: () => ref
          .read(appRouterProvider)
          .push(
            payment.openQrCodeFromTile
                ? '${AppRoutes.paymentQrCode}?from=tile'
                : AppRoutes.payment,
          ),
    );
  }
}
