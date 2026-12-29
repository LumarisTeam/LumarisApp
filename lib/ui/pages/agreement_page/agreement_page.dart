import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/ui/pages/protocol_page/protocol_page.dart';

class AgreementPage extends ConsumerStatefulWidget {
  const AgreementPage({super.key});

  @override
  ConsumerState<AgreementPage> createState() => _AgreementPageState();
}

class _AgreementPageState extends ConsumerState<AgreementPage> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  Future<void> _onAgree(BuildContext context, WidgetRef ref) async {
    await ref
        .read(settingsStoreProvider.notifier)
        .setHasAcceptedAgreement(true);
  }

  void _onDisagree() {
    exit(0);
  }

  void _viewProtocol(ProtocolDocument document) {
    _navigatorKey.currentState?.push(
      McPageRoute<void>(builder: (_) => ProtocolPage(document: document)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: _navigatorKey,
      onGenerateRoute: (_) {
        return McPageRoute<void>(
          builder: (context) => _AgreementHomeView(
            onAgree: () => _onAgree(context, ref),
            onDisagree: _onDisagree,
            onViewPrivacyPolicy: () =>
                _viewProtocol(ProtocolDocument.privacyPolicy),
            onViewUserAgreement: () =>
                _viewProtocol(ProtocolDocument.userAgreement),
          ),
        );
      },
    );
  }
}

class _AgreementHomeView extends StatelessWidget {
  const _AgreementHomeView({
    required this.onAgree,
    required this.onDisagree,
    required this.onViewPrivacyPolicy,
    required this.onViewUserAgreement,
  });

  final Future<void> Function() onAgree;
  final VoidCallback onDisagree;
  final VoidCallback onViewPrivacyPolicy;
  final VoidCallback onViewUserAgreement;

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;

    return McPageScaffold.builder(
      bodyBuilder: (context, mediaPadding) => SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = PlatformUtils.isDesktop;
            final isTablet = constraints.maxWidth > 600 && !isDesktop;
            final isWide = isDesktop || isTablet;

            // 桌面端内容区最大宽度
            final contentMaxWidth = isDesktop
                ? 520.0
                : (isTablet ? 480.0 : double.infinity);
            // 水平内边距
            final horizontalPadding = isDesktop
                ? 48.0
                : (isTablet ? 40.0 : 28.0);
            // 顶部间距
            final topSpacing = isDesktop ? 48.0 : (isTablet ? 64.0 : 60.0);

            return Center(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentMaxWidth),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(height: topSpacing),
                      // App 图标
                      _buildAppIcon(context, isWide),
                      const SizedBox(height: McSpacing.xl),
                      // 标题
                      Text(
                        context.l10n.appName,
                        style: TextStyle(
                          fontSize: isWide ? 30 : 26,
                          fontWeight: FontWeight.bold,
                          color: colors.label,
                        ),
                      ),
                      const SizedBox(height: McSpacing.xs),
                      Text(
                        context.l10n.agreementWelcomeTitle,
                        style: TextStyle(
                          fontSize: isWide ? 17 : 16,
                          color: colors.secondaryLabel,
                        ),
                      ),
                      const SizedBox(height: McSpacing.xxl),
                      // 说明文字
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: horizontalPadding,
                        ),
                        child: Text(
                          context.l10n.agreementDescription,
                          style: TextStyle(
                            fontSize: isWide ? 16 : 15,
                            color: colors.label,
                            height: 1.6,
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),
                      // 协议入口
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: horizontalPadding,
                        ),
                        child: McSection(
                          footer: Text(context.l10n.agreementReadTip),
                          children: [
                            _buildAgreementTile(
                              icon: CupertinoIcons.shield_fill,
                              iconColor: colors.primary,
                              title: context.l10n.privacyPolicy,
                              description:
                                  context.l10n.agreementPrivacyDescription,
                              onTap: onViewPrivacyPolicy,
                            ),
                            _buildAgreementTile(
                              icon: CupertinoIcons.doc_text_fill,
                              iconColor: colors.purple,
                              title: context.l10n.userAgreement,
                              description:
                                  context.l10n.agreementUserDescription,
                              onTap: onViewUserAgreement,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),
                      // 按钮区域
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: horizontalPadding,
                        ),
                        child: _buildButtons(context),
                      ),
                      SizedBox(height: isDesktop ? 40 : 24),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildAppIcon(BuildContext context, bool isWide) {
    final colors = context.mc.colors;
    final size = isWide ? 100.0 : 90.0;
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        shape: McSmoothCorners.shape(
          isWide ? McRadii.tileBorder : McRadii.cardBorder,
        ),
        shadows: [
          BoxShadow(
            color: colors.shadowColor.withValues(alpha: 0.2),
            blurRadius: 16,
            spreadRadius: 2,
          ),
        ],
      ),
      child: McSmoothCorners.clip(
        borderRadius: isWide ? McRadii.tileBorder : McRadii.cardBorder,
        child: const Image(
          image: AssetImage('assets/icon.webp'),
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  Widget _buildButtons(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        McButton.primary(
          expand: true,
          onPressed: onAgree,
          child: Text(context.l10n.agreeAndContinue),
        ),
        const SizedBox(height: McSpacing.sm),
        McButton.secondary(
          expand: true,
          onPressed: onDisagree,
          child: Text(context.l10n.disagree),
        ),
      ],
    );
  }

  Widget _buildAgreementTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
    required VoidCallback onTap,
  }) {
    return McListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: ShapeDecoration(
          color: iconColor.withValues(alpha: 0.12),
          shape: McSmoothCorners.shape(McRadii.controlBorder),
        ),
        child: Icon(icon, size: 20, color: iconColor),
      ),
      title: Text(title),
      subtitle: Text(description),
      showChevron: true,
      onTap: onTap,
    );
  }
}
