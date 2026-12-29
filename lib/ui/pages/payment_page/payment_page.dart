import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/basic/models/school.dart';
import '../../../features/education/models/payment_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../../routes/router.dart';
import '../../../state/app_states.dart';
import '../../../state/payment_store.dart';
import '../../../state/school_store.dart';

class PaymentPage extends ConsumerStatefulWidget {
  const PaymentPage({super.key});

  @override
  ConsumerState<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends ConsumerState<PaymentPage> {
  Future<void> _savePasswordAndReload(
    PaymentStore controller,
    String password,
  ) async {
    final l10n = context.l10n;
    final saveSuccess = await controller.savePassword(password);

    if (!mounted) {
      return;
    }

    if (!saveSuccess) {
      McFeedback.showMessage(context, message: l10n.saveFailedRetry);
      return;
    }

    McFeedback.showMessage(context, message: l10n.save);
    await controller.loadData();
  }

  Future<void> _showPasswordDialog(
    PaymentStore controller,
    PaymentState payment,
  ) async {
    final l10n = context.l10n;
    final result = await showMcInputDialog(
      context: context,
      title: l10n.paymentPasswordTitle,
      message: l10n.paymentPasswordSubtitle,
      hintText: l10n.password,
      confirmText: l10n.paymentSaveAndRefresh,
      initialValue: payment.password,
      obscureText: true,
      cancelText: context.l10n.cancel,
    );

    if (result == null) {
      return;
    }

    await _savePasswordAndReload(controller, result);
  }

  @override
  Widget build(BuildContext context) {
    final payment = ref.watch(paymentStoreProvider);
    final controller = ref.read(paymentStoreProvider.notifier);
    final colors = context.mc.colors;
    final l10n = context.l10n;
    final school = ref.watch(schoolStoreProvider).school;
    final canPayment = school?.supports(Feature.payment) ?? true;

    if (school != null && !canPayment) {
      return McPageScaffold(
        navigationBarStyle: McNavigationBarStyle.compact,
        title: l10n.payment,
        slivers: [
          McSliverCenter(
            child: McEmpty.placeholder(
              card: false,
              icon: CupertinoIcons.info_circle,
              title: l10n.schoolNotSupported,
            ),
          ),
        ],
      );
    }

    return McPageScaffold.builder(
      title: l10n.payment,
      actions: [
        IconButton(
          icon: const Icon(CupertinoIcons.arrow_clockwise),
          onPressed: payment.isLoading ? null : controller.loadData,
          tooltip: l10n.refreshData,
        ),
      ],
      bodyBuilder: (context, mediaPadding) => RefreshIndicator(
        edgeOffset: mediaPadding.top,
        onRefresh: controller.loadData,
        child: _buildContent(
          context,
          payment,
          controller,
          colors,
          l10n,
          topInset: mediaPadding.top,
          bottomInset: mediaPadding.bottom,
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    PaymentState payment,
    PaymentStore controller,
    McColors colors,
    AppLocalizations l10n, {
    required double topInset,
    required double bottomInset,
  }) {
    return ListView(
      padding: EdgeInsets.fromLTRB(16, topInset + 8, 16, bottomInset + 8),
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      children: [
        _buildBalanceCard(payment, colors, l10n),
        if (payment.hasData) ...[
          const SizedBox(height: McSpacing.xl),
          _buildQrCodeEntry(colors, l10n),
        ],
        const SizedBox(height: McSpacing.xl),
        if (payment.isLoading) ...[
          _buildLoadingStatus(context, l10n),
          const SizedBox(height: McSpacing.md),
          if (payment.hasData)
            _buildRecentTransactionsSection(payment, colors, l10n),
        ] else if (payment.errorMessage.isNotEmpty) ...[
          _buildLoginPrompt(colors, l10n),
          const SizedBox(height: McSpacing.xl),
        ] else
          _buildRecentTransactionsSection(payment, colors, l10n),
        _buildSettingsSection(payment, controller, colors, l10n),
        const SizedBox(height: McSpacing.xxl),
      ],
    );
  }

  Widget _buildLoadingStatus(BuildContext context, AppLocalizations l10n) {
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: McSpacing.md,
          vertical: McSpacing.xs,
        ),
        child: McMotion.reduceMotionOf(context)
            ? Text(
                l10n.paymentLoading,
                textAlign: TextAlign.center,
                style: McTextStyles.muted(context),
              )
            : McLoading(compact: true, message: l10n.paymentLoading),
      ),
    );
  }

  Widget _buildBalanceCard(
    PaymentState payment,
    McColors colors,
    AppLocalizations l10n,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(McSpacing.xl),
      decoration: ShapeDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.primary, colors.primary.withValues(alpha: 0.8)],
        ),
        shape: McSmoothCorners.shape(BorderRadius.circular(20)),
        shadows: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l10n.campusCard,
                style: TextStyle(
                  color: colors.onAccent.withValues(alpha: 0.7),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Icon(
                CupertinoIcons.dot_radiowaves_left_right,
                color: colors.onAccent.withValues(alpha: 0.6),
                size: 24,
              ),
            ],
          ),
          const SizedBox(height: McSpacing.xxl),
          Text(
            l10n.currentBalance,
            style: McTextStyles.callout(
              context,
            ).copyWith(color: colors.onAccent, fontWeight: FontWeight.w400),
          ),
          const SizedBox(height: McSpacing.xxs),
          Text(
            payment.hasData
                ? '¥${payment.totalRecharge.toStringAsFixed(2)}'
                : '¥ ---',
            style: TextStyle(
              color: colors.onAccent,
              fontSize: 36,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: McSpacing.sm),
        ],
      ),
    );
  }

  Widget _buildQrCodeEntry(McColors colors, AppLocalizations l10n) {
    return McSection(
      children: [
        McListTile(
          leading: Icon(CupertinoIcons.qrcode, color: colors.primary),
          title: Text(l10n.paymentQrCode),
          subtitle: Text(l10n.paymentQrCodeSubtitle),
          showChevron: true,
          onTap: () => AppRouter.push(AppRoutes.paymentQrCode),
        ),
      ],
    );
  }

  Widget _buildRecentTransactionsSection(
    PaymentState payment,
    McColors colors,
    AppLocalizations l10n,
  ) {
    final recentRecords = payment.records
        .where(
          (r) =>
              r.turnoverType.contains('支付') ||
              r.turnoverType.contains('消费') ||
              r.turnoverType.contains('充值'),
        )
        .take(10)
        .toList();

    if (recentRecords.isEmpty) {
      return const SizedBox.shrink();
    }

    return McSection(
      margin: const EdgeInsets.only(bottom: McSpacing.xl),
      header: Text(l10n.recentTransactions),
      children: [
        for (final record in recentRecords)
          _buildTransactionItem(record, colors),
      ],
    );
  }

  Widget _buildTransactionItem(PaymentModel record, McColors colors) {
    final isRecharge = record.turnoverType.contains('充值');
    final amount = record.amount;
    final date = record.datetimeStr;
    final description = record.resume;

    return McListTile(
      title: Text(description.trim()),
      subtitle: Text(date),
      trailing: Text(
        '${isRecharge ? '+' : '-'}${amount.toStringAsFixed(2)}',
        style: McTextStyles.navTitle(context).copyWith(
          fontWeight: FontWeight.w600,
          color: isRecharge ? colors.success : colors.label,
        ),
      ),
    );
  }

  Widget _buildLoginPrompt(McColors colors, AppLocalizations l10n) {
    return McCard.elevated(
      padding: const EdgeInsets.symmetric(
        vertical: 40,
        horizontal: McSpacing.xl,
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(McSpacing.md),
            decoration: BoxDecoration(
              color: colors.tertiaryLabel.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              CupertinoIcons.creditcard,
              size: 40,
              color: colors.tertiaryLabel,
            ),
          ),
          const SizedBox(height: McSpacing.xl),
          Text(
            l10n.noCardData,
            style: McTextStyles.sectionTitle(
              context,
            ).copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: McSpacing.xs),
          Text(
            l10n.noCardDataSubtitle,
            textAlign: TextAlign.center,
            style: McTextStyles.subhead(
              context,
            ).copyWith(color: colors.secondaryLabel),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsSection(
    PaymentState payment,
    PaymentStore controller,
    McColors colors,
    AppLocalizations l10n,
  ) {
    return McSection(
      header: Text(l10n.settings),
      children: [
        McListTile(
          leading: Icon(CupertinoIcons.lock, color: colors.primary),
          title: Text(l10n.paymentPasswordTitle),
          subtitle: Text(
            payment.password.isEmpty
                ? l10n.paymentPasswordSubtitle
                : '••••••••',
          ),
          showChevron: true,
          onTap: payment.isLoading
              ? null
              : () => _showPasswordDialog(controller, payment),
        ),
        McListTile(
          leading: Icon(CupertinoIcons.square_grid_3x2, color: colors.primary),
          title: Text(l10n.showPaymentTile),
          subtitle: Text(l10n.showPaymentTileSubtitle),
          trailing: McSwitch(
            value: payment.isShowTile,
            onChanged: (value) => controller.toggleTileShow(value),
          ),
        ),
        if (payment.isShowTile)
          McListTile(
            leading: Icon(CupertinoIcons.qrcode, color: colors.primary),
            title: Text(l10n.paymentTileOpenQrCode),
            subtitle: Text(l10n.paymentTileOpenQrCodeSubtitle),
            trailing: McSwitch(
              value: payment.openQrCodeFromTile,
              onChanged: controller.setOpenQrCodeFromTile,
            ),
          ),
      ],
    );
  }
}
