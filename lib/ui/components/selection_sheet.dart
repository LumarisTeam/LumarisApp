import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

/// 长列表在手机上全屏选择，宽屏沿用 LuUI 的居中弹窗。
Future<T?> showSelectionSheet<T>({
  required BuildContext context,
  required String title,
  required List<Widget> Function(BuildContext) items,
}) {
  Widget list(BuildContext context) =>
      ListView(padding: EdgeInsets.zero, children: items(context));

  if (!McResponsive.isPhone(context)) {
    return showMcBottomSheet<T>(context: context, builder: list);
  }

  final wrap = McGlassTheme.capture(context);
  return Navigator.of(context, rootNavigator: true).push<T>(
    McPageRoute<T>(
      fullscreenDialog: true,
      builder: (_) => wrap(
        McPageScaffold.builder(
          title: title,
          leading: const CloseButton(),
          bodyBuilder: (context, safePadding) =>
              Padding(padding: safePadding, child: list(context)),
        ),
      ),
    ),
  );
}
