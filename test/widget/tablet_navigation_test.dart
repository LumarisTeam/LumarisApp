import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ios_club_app/platform/tablet/tablet_navigation.dart';

void main() {
  const items = [
    McBottomBarItem(icon: Icon(CupertinoIcons.house), label: '首页'),
    McBottomBarItem(icon: Icon(CupertinoIcons.book), label: '课表'),
  ];

  Future<EdgeInsets> pump(
    WidgetTester tester, {
    required int selectedIndex,
    ValueChanged<int>? onItemSelected,
  }) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(
      left: 40,
      top: 24,
      right: 30,
      bottom: 20,
    );
    addTearDown(tester.view.reset);
    late EdgeInsets pagePadding;
    await tester.pumpWidget(
      MaterialApp(
        theme: McThemeData.materialTheme(McColors.light),
        home: TabletNavigation(
          items: items,
          selectedIndex: selectedIndex,
          onItemSelected: onItemSelected ?? (_) {},
          child: Builder(
            builder: (context) {
              pagePadding = MediaQuery.paddingOf(context);
              return const SizedBox.expand(key: ValueKey('page'));
            },
          ),
        ),
      ),
    );
    return pagePadding;
  }

  testWidgets('should_report_taps_and_leave_safe_area_to_the_page', (
    tester,
  ) async {
    final taps = <int>[];
    final padding = await pump(
      tester,
      selectedIndex: 0,
      onItemSelected: taps.add,
    );
    expect(padding, const EdgeInsets.only(top: 24, bottom: 20));
    // 横屏手机的刘海可能在右侧。
    expect(tester.getRect(find.byKey(const ValueKey('page'))).right, 994);
    await tester.tap(find.text('课表'));
    expect(taps, [1]);
  });

  testWidgets('should_select_nothing_on_pages_outside_the_rail', (
    tester,
  ) async {
    await pump(tester, selectedIndex: 5);
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<McNavigationRail>(find.byType(McNavigationRail)),
      isA<McNavigationRail>().having((it) => it.selectedIndex, 'index', -1),
    );
  });
}
