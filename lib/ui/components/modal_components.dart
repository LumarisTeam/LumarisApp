import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';

/// 详情弹层的标题与可选副标题。
class ModalHeader extends StatelessWidget {
  const ModalHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    final isTablet = McResponsive.isTablet(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: McTextStyles.title(context),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (subtitle case final text?) ...[
          const SizedBox(height: McSpacing.xxs),
          Text(
            text,
            style: McTextStyles.footnote(
              context,
            ).copyWith(color: colors.secondaryLabel),
          ),
        ],
        SizedBox(height: isTablet ? McSpacing.xl : McSpacing.lg),
      ],
    );
  }
}

/// 信息展示类底部弹层使用的平铺式详情行（无卡片、无分隔线）。
///
/// 左侧为 36×36 浅色圆角图标容器，右侧上方为次级标签、下方为主内容。
class SheetInfoRow extends StatelessWidget {
  const SheetInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    final accent = color ?? colors.primary;

    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: ShapeDecoration(
              color: accent.withValues(alpha: 0.12),
              shape: McSmoothCorners.shape(McRadii.controlBorder),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: McTextStyles.label(context).copyWith(
                    color: colors.secondaryLabel,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: McSpacing.xxs),
                Text(
                  value,
                  style: McTextStyles.callout(
                    context,
                  ).copyWith(color: colors.label, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
