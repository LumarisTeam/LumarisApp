import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import 'frosted_glass_bar.dart';

class PageAppBar extends StatelessWidget implements PreferredSizeWidget {
  const PageAppBar({
    super.key,
    this.title,
    this.titleWidget,
    this.onBack,
    this.actions,
    this.bottom,
    this.translucent = true,
    this.showBottomBorder = false,
  });

  final String? title;
  final Widget? titleWidget;
  final VoidCallback? onBack;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final bool translucent;
  final bool showBottomBorder;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    final canPop =
        navigator.canPop() || (ModalRoute.of(context)?.canPop ?? false);

    return AppBar(
      title:
          titleWidget ??
          Text(
            title ?? '',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
      actions: actions,
      bottom: bottom,
      automaticallyImplyLeading: false,
      leading: canPop || onBack != null
          ? IconButton(
              icon: const Icon(CupertinoIcons.chevron_back),
              onPressed: onBack ?? () => navigator.maybePop(),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            )
          : null,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: true,
      flexibleSpace: translucent
          ? FrostedGlassBar(showBottomBorder: showBottomBorder)
          : null,
    );
  }
}
