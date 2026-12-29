import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ios_club_app/ui/components/selection_sheet.dart';

void main() {
  Future<void> launch(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(
      top: 62,
      bottom: 34,
    );
    addTearDown(tester.view.reset);
  }

  Future<(GlobalKey<NavigatorState>, BuildContext)> pumpShell(
    WidgetTester tester, {
    required VoidCallback onBottomBarTap,
  }) async {
    final rootKey = GlobalKey<NavigatorState>();
    late BuildContext innerContext;
    final nestedKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: rootKey,
        home: Scaffold(
          body: Navigator(
            key: nestedKey,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                body: Builder(
                  builder: (context) {
                    innerContext = context;
                    return const Text('home');
                  },
                ),
              ),
            ),
          ),
          bottomNavigationBar: SizedBox(
            height: 72,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onBottomBarTap,
              child: const Center(child: Text('shell bottom bar')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (rootKey, innerContext);
  }

  Future<int?> open(
    WidgetTester tester,
    BuildContext context, {
    void Function(BuildContext sheet)? onSheet,
  }) => showSelectionSheet<int>(
    context: context,
    items: (sheet) {
      onSheet?.call(sheet);
      return [
        for (int i = 0; i < 40; i++)
          McListTile(
            title: Text('item $i'),
            onTap: () => Navigator.pop(sheet, i),
          ),
      ];
    },
  );

  testWidgets(
    'should_present_selector_on_root_navigator_above_shell_bottom_bar',
    (tester) async {
      await launch(tester, const Size(390, 844));
      var bottomBarTaps = 0;
      final (rootKey, innerContext) = await pumpShell(
        tester,
        onBottomBarTap: () => bottomBarTaps++,
      );
      late BuildContext sheetContext;
      final result = open(
        tester,
        innerContext,
        onSheet: (sheet) => sheetContext = sheet,
      );
      await tester.pumpAndSettle();

      expect(ModalRoute.of(sheetContext)!.navigator, rootKey.currentState);
      expect(find.byType(CloseButton), findsNothing);
      expect(find.byType(McListTile), findsWidgets);
      expect(tester.getRect(find.byType(McListTile).first).top, closeTo(90, 1));

      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      final lastItem = find.text('item 39');
      expect(tester.getBottomLeft(lastItem).dy, lessThanOrEqualTo(802));
      await tester.tap(lastItem);
      await tester.pumpAndSettle();
      expect(await result, 39);
      expect(bottomBarTaps, 0);
    },
  );

  testWidgets('should_center_selector_sheet_when_on_tablet', (tester) async {
    await launch(tester, const Size(1024, 768));
    final (_, innerContext) = await pumpShell(tester, onBottomBarTap: () {});
    final result = open(tester, innerContext);
    await tester.pumpAndSettle();

    final list = tester.getRect(find.byType(ListView));
    expect(list.width, lessThan(1024));
    expect(list.center.dx, 512);
    expect(list.top, greaterThanOrEqualTo(62));
    await tester.tap(find.text('item 0'));
    await tester.pumpAndSettle();
    expect(await result, 0);
  });
}
