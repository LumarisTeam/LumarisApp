import 'package:material_ui/material_ui.dart';

import 'page_app_bar.dart';

/// 通用毛玻璃页脚手架：
/// - 顶部使用 [PageAppBar] 并默认开启 [Scaffold.extendBodyBehindAppBar]，实现滚动内容穿透毛玻璃顶栏。
/// - 底部不包裹 [SafeArea]，而是通过 [Scaffold.body] 内部的 `MediaQuery.paddingOf`
///   将顶栏高度与底部安全区合并进滚动内边距，使列表内容可一直延伸显示到屏幕底边，
///   同时滚动到底部时仍保留安全区留白。
///
/// - 默认构造 [PageScaffold] 适用于常见的单列滚动页面（内置 [SingleChildScrollView] 与可选 [maxWidth] 居中）。
/// - [PageScaffold.builder] 适用于自定义滚动容器（如 `ListView`、`CustomScrollView`、双栏布局等），
///   会将包含顶栏高度与系统安全区的 `safePadding` 传给 [bodyBuilder]。
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    super.key,
    this.title,
    this.titleWidget,
    this.onBack,
    this.actions,
    this.bottom,
    this.appBar,
    this.translucent = true,
    this.showAppBarBottomBorder = false,
    this.extendBodyBehindAppBar = true,
    this.backgroundColor,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.scrollController,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
    this.contentPadding = const EdgeInsets.fromLTRB(16, 12, 16, 32),
    this.maxWidth,
    this.physics,
    required Widget this.child,
  }) : bodyBuilder = null;

  const PageScaffold.builder({
    super.key,
    this.title,
    this.titleWidget,
    this.onBack,
    this.actions,
    this.bottom,
    this.appBar,
    this.translucent = true,
    this.showAppBarBottomBorder = false,
    this.extendBodyBehindAppBar = true,
    this.backgroundColor,
    this.floatingActionButton,
    this.bottomNavigationBar,
    required Widget Function(BuildContext context, EdgeInsets safePadding)
    this.bodyBuilder,
  }) : child = null,
       scrollController = null,
       keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
       contentPadding = EdgeInsets.zero,
       maxWidth = null,
       physics = null;

  final String? title;
  final Widget? titleWidget;
  final VoidCallback? onBack;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final PreferredSizeWidget? appBar;
  final bool translucent;
  final bool showAppBarBottomBorder;
  final bool extendBodyBehindAppBar;
  final Color? backgroundColor;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;

  final ScrollController? scrollController;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;
  final EdgeInsets contentPadding;
  final double? maxWidth;
  final ScrollPhysics? physics;
  final Widget? child;
  final Widget Function(BuildContext context, EdgeInsets safePadding)?
  bodyBuilder;

  @override
  Widget build(BuildContext context) {
    final PreferredSizeWidget resolvedAppBar =
        appBar ??
        PageAppBar(
          title: title,
          titleWidget: titleWidget,
          onBack: onBack,
          actions: actions,
          bottom: bottom,
          translucent: translucent,
          showBottomBorder: showAppBarBottomBorder,
        );

    return Scaffold(
      extendBodyBehindAppBar: extendBodyBehindAppBar,
      backgroundColor: backgroundColor,
      appBar: resolvedAppBar,
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomNavigationBar,
      body: Builder(
        builder: (bodyContext) {
          final EdgeInsets safePadding = MediaQuery.paddingOf(bodyContext);
          if (bodyBuilder != null) {
            return bodyBuilder!(bodyContext, safePadding);
          }

          Widget content = child!;
          if (maxWidth != null) {
            content = Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth!),
                child: content,
              ),
            );
          }

          return SingleChildScrollView(
            controller: scrollController,
            physics: physics,
            keyboardDismissBehavior: keyboardDismissBehavior,
            padding: EdgeInsets.fromLTRB(
              safePadding.left + contentPadding.left,
              safePadding.top + contentPadding.top,
              safePadding.right + contentPadding.right,
              safePadding.bottom + contentPadding.bottom,
            ),
            child: content,
          );
        },
      ),
    );
  }
}
