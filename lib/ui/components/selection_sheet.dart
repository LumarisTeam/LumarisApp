import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

/// 从长列表中选择一项：手机为底部弹层，宽屏沿用 LuUI 的居中弹层。
Future<T?> showSelectionSheet<T>({
  required BuildContext context,
  required List<Widget> Function(BuildContext) items,
}) {
  // 页面可能位于 Shell 的分支 Navigator 中；在根 Navigator 上弹出，
  // 避免弹层被主导航底栏遮挡或受页面内边距影响。
  final navigatorContext = Navigator.of(context, rootNavigator: true).context;
  return showMcBottomSheet<T>(
    context: navigatorContext,
    builder: (sheet) => ListView(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      children: items(sheet),
    ),
  );
}
