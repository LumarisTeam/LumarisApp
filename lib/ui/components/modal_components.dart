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
