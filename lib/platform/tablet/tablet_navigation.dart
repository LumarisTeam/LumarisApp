import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

/// 平板导航：左侧窄栏与手机底栏共用同一组主导航项。
class TabletNavigation extends StatelessWidget {
  final List<McBottomBarItem> items;

  /// 当前页面不在 [items] 中（如电费、校车）时，侧栏不选中任何一项。
  final int selectedIndex;
  final ValueChanged<int> onItemSelected;
  final Widget child;

  const TabletNavigation({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onItemSelected,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final isLtr = Directionality.of(context) == TextDirection.ltr;
    return McPageScaffold.builder(
      bodyBuilder: (context, safePadding) => Row(
        children: [
          McNavigationRail(
            items: items,
            selectedIndex: selectedIndex < items.length ? selectedIndex : -1,
            onItemSelected: onItemSelected,
            enableHaptics: false,
          ),
          Expanded(
            // 侧栏已经占用了这一侧的安全区；另一侧（横屏手机的刘海）在这里避让，
            // 上下由页面自己处理。
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: isLtr,
              removeRight: !isLtr,
              child: SafeArea(top: false, bottom: false, child: child),
            ),
          ),
        ],
      ),
    );
  }
}
