import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ios_club_app/ui/components/tiles/campus_service_tile.dart';

import 'theme_test_helpers.dart';

void main() {
  testWidgets('should_keep_status_readable_when_text_is_large', (tester) async {
    await tester.pumpWidget(
      themedTestApp(
        child: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Center(
            child: SizedBox(
              width: 136,
              height: 276,
              child: CampusServiceTile(
                title: '校车',
                icon: Icons.directions_bus,
                accentColor: Colors.green,
                content: '今天没有车了',
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('今天没有车了'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('should_keep_title_and_tap_action_when_loading', (tester) async {
    final semantics = tester.ensureSemantics();
    int taps = 0;
    await tester.pumpWidget(
      themedTestApp(
        child: Center(
          child: SizedBox(
            width: 156,
            height: 156,
            child: CampusServiceTile(
              title: '饭卡',
              icon: Icons.credit_card,
              accentColor: Colors.orange,
              content: '正在读取饭卡',
              isLoading: true,
              onTap: () => taps++,
            ),
          ),
        ),
      ),
    );
    expect(find.text('正在读取饭卡'), findsOneWidget);
    expect(find.bySemanticsLabel('饭卡，正在读取饭卡'), findsOneWidget);
    await tester.tap(find.text('正在读取饭卡'));
    await tester.pump();
    expect(taps, 1);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
