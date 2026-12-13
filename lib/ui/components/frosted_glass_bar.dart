import 'dart:ui';

import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

/// iOS 风格的毛玻璃栏背景容器，用于顶部导航栏与底部菜单栏。
class FrostedGlassBar extends StatelessWidget {
  const FrostedGlassBar({
    super.key,
    this.child,
    this.backgroundColor,
    this.blurSigma = defaultBlurSigma,
    this.showTopBorder = false,
    this.showBottomBorder = false,
    this.borderColor,
  });

  static const double defaultBlurSigma = 20.0;
  static const double _lightAlpha = 0.78;
  static const double _darkAlpha = 0.78;

  final Widget? child;
  final Color? backgroundColor;
  final double blurSigma;
  final bool showTopBorder;
  final bool showBottomBorder;
  final Color? borderColor;

  /// 根据当前主题解析默认毛玻璃半透明底色。
  ///
  /// 浅色模式跟随页面背景色，深色模式采用略高于纯黑的卡片底色以还原
  /// iOS systemChromeMaterialDark 的层次感。
  static Color resolveBackgroundColor(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final McColors colors = context.mc.colors;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color baseColor = isDark
        ? colors.card
        : theme.scaffoldBackgroundColor;
    return baseColor.withValues(alpha: isDark ? _darkAlpha : _lightAlpha);
  }

  @override
  Widget build(BuildContext context) {
    final McColors colors = context.mc.colors;
    final Color resolvedBackground =
        backgroundColor ?? resolveBackgroundColor(context);
    final Color resolvedBorder = borderColor ?? colors.separator;
    final BorderSide hairline = BorderSide(color: resolvedBorder, width: 0.5);

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: resolvedBackground,
            border: (showTopBorder || showBottomBorder)
                ? Border(
                    top: showTopBorder ? hairline : BorderSide.none,
                    bottom: showBottomBorder ? hairline : BorderSide.none,
                  )
                : null,
          ),
          child: child ?? const SizedBox.expand(),
        ),
      ),
    );
  }
}
