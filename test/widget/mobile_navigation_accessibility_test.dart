import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ios_club_app/platform/mobile/bottom_navigation.dart';
import 'package:ios_club_app/ui/components/frosted_glass_bar.dart';
import 'theme_test_helpers.dart';

void main() {
  testWidgets('should_announce_selected_destination_when_navigation_changes', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    int selectedIndex = 0;
    await tester.pumpWidget(
      themedTestApp(
        child: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return BottomNavigation(
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home), label: '首页'),
                NavigationDestination(
                  icon: Icon(Icons.calendar_today),
                  label: '课表',
                ),
              ],
              selectedIndex: selectedIndex,
              onDestinationSelected: (int value) {
                setState(() => selectedIndex = value);
              },
            );
          },
        ),
      ),
    );

    expect(
      tester.getSemantics(find.bySemanticsLabel('首页')),
      matchesSemantics(
        label: '首页',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    tester
        .getSemantics(find.bySemanticsLabel('课表'))
        .owner!
        .performAction(
          tester.getSemantics(find.bySemanticsLabel('课表')).id,
          SemanticsAction.tap,
        );
    await tester.pumpAndSettle();
    expect(selectedIndex, 1);
    expect(
      tester.getSemantics(find.bySemanticsLabel('课表')),
      matchesSemantics(
        label: '课表',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('首页')),
      matchesSemantics(
        label: '首页',
        isButton: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('should_render_frosted_glass_surface_without_top_border', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      themedTestApp(
        child: BottomNavigation(
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home), label: '首页'),
            NavigationDestination(icon: Icon(Icons.person), label: '我的'),
          ],
          selectedIndex: 0,
          onDestinationSelected: (_) {},
        ),
      ),
    );

    expect(find.byType(FrostedGlassBar), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
    final FrostedGlassBar bar = tester.widget(find.byType(FrostedGlassBar));
    expect(bar.showTopBorder, isFalse);
    expect(bar.showBottomBorder, isFalse);
    expect(
      DefaultTextStyle.of(tester.element(find.text('首页'))).style.color,
      const Color(0xFF007AFF),
    );
    expect(
      DefaultTextStyle.of(tester.element(find.text('我的'))).style.color,
      const Color(0xFF666666),
    );
  });
}
