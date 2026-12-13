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

/// iOS 26 风格的顶部逐步模糊遮罩（Progressive Blur / Soft Scroll Edge）。
///
/// 适用于没有固定 AppBar、内容会直接滚动到状态栏/灵动岛下方的页面（如主页）。
/// 通过多层递进的 [BackdropFilter] 与平滑背景色渐变，使滚入顶部的内容由下至上
/// 逐步虚化，保证状态栏时间、信号与电量始终清晰可读，同时避免生硬边界。
class ProgressiveBlurOverlay extends StatelessWidget {
  const ProgressiveBlurOverlay({
    super.key,
    this.height,
    this.extraExtent = defaultExtraExtent,
    this.tintColor,
  });

  /// 状态栏下方用于渐进模糊过渡的额外高度。
  static const double defaultExtraExtent = 28.0;

  /// 自下而上逐层叠加的高度占比与单层模糊半径。
  /// 每层均从顶部 (y = 0) 开始向下延伸，越靠近顶部叠加层数越多、模糊越强。
  static const List<({double fraction, double sigma})> _blurLayers = [
    (fraction: 1.00, sigma: 1.5),
    (fraction: 0.82, sigma: 2.5),
    (fraction: 0.66, sigma: 4.0),
    (fraction: 0.50, sigma: 5.5),
    (fraction: 0.34, sigma: 7.0),
  ];

  final double? height;
  final double extraExtent;
  final Color? tintColor;

  @override
  Widget build(BuildContext context) {
    final double topPadding = MediaQuery.paddingOf(context).top;
    final double resolvedHeight =
        height ?? (topPadding > 0 ? topPadding + extraExtent : 0);

    if (resolvedHeight <= 0) {
      return const SizedBox.shrink();
    }

    final Color tint = tintColor ?? Theme.of(context).scaffoldBackgroundColor;

    return IgnorePointer(
      child: SizedBox(
        height: resolvedHeight,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (final layer in _blurLayers)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: resolvedHeight * layer.fraction,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: layer.sigma,
                      sigmaY: layer.sigma,
                    ),
                    child: const ColoredBox(color: Colors.transparent),
                  ),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.45, 0.78, 1.0],
                  colors: [
                    tint.withValues(alpha: 0.86),
                    tint.withValues(alpha: 0.62),
                    tint.withValues(alpha: 0.22),
                    tint.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
