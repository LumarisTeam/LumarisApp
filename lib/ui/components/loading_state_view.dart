import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';

/// [McLoading] with the app's default texts, page padding and an optional card.
class LoadingStateView extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final bool compact;
  final bool showCard;
  final EdgeInsetsGeometry padding;

  const LoadingStateView({
    super.key,
    this.title,
    this.subtitle,
    this.compact = false,
    this.showCard = false,
    this.padding = const EdgeInsets.all(24),
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;

    Widget content = McLoading(
      key: ValueKey(compact ? 'loading_compact' : 'loading_full'),
      title: title ?? context.l10n.loadingDefaultTitle,
      message: subtitle ?? context.l10n.loadingDefaultSubtitle,
      compact: compact,
    );

    if (showCard) {
      content = _GlassContainer(
        compact: compact,
        // cardOverlay 在深色下是浅色叠加层，不能当玻璃底色。
        backgroundColor: McGlassTheme.isLiquid(context)
            ? colors.card
            : colors.cardOverlay,
        borderColor: colors.separator.withValues(alpha: 0.35),
        child: content,
      );
    }

    return Padding(
      padding: padding,
      child: Center(child: content),
    );
  }
}

class _GlassContainer extends StatelessWidget {
  final Widget child;
  final bool compact;
  final Color backgroundColor;
  final Color borderColor;

  const _GlassContainer({
    required this.child,
    required this.compact,
    required this.backgroundColor,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    // 现代毛玻璃效果：大幅增加模糊半径（VisionOS 风格），优化边框和背景
    return McGlass(
      radius: compact ? 100 : 28,
      blurSigma: 30, // 深度模糊
      color: backgroundColor,
      side: BorderSide(color: borderColor, width: 0.5),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 20 : 36,
          vertical: compact ? 12 : 36,
        ),
        child: child,
      ),
    );
  }
}
