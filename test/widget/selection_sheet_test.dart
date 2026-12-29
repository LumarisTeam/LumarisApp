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
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('home'))),
    );
  }

  Future<int?> open(WidgetTester tester) => showSelectionSheet<int>(
    context: tester.element(find.text('home')),
    title: 'Choose',
    items: (sheet) => [
      for (int i = 0; i < 40; i++)
        McListTile(
          title: Text('item $i'),
          onTap: () => Navigator.pop(sheet, i),
        ),
    ],
  );

  testWidgets('should_keep_list_inside_safe_area_when_fullscreen', (
    tester,
  ) async {
    await launch(tester, const Size(390, 844));
    final result = open(tester);
    await tester.pumpAndSettle();
    final close = tester.getRect(find.byType(CloseButton));
    final list = tester.getRect(find.byType(ListView));
    expect(close.top, greaterThanOrEqualTo(62));
    expect(list.top, greaterThanOrEqualTo(close.bottom));
    expect(list.bottom, 810);
    expect(tester.getTopLeft(find.byType(McListTile).first).dy, list.top);
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byType(McListTile).last).dy,
      closeTo(list.bottom, 0.01),
    );
    await tester.tap(find.text('item 39'));
    await tester.pumpAndSettle();
    expect(await result, 39);
    final dismissed = open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(await dismissed, isNull);
  });

  testWidgets('should_center_list_when_on_tablet', (tester) async {
    await launch(tester, const Size(1024, 768));
    final result = open(tester);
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
