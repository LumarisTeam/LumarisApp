import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ios_club_app/ui/components/frosted_glass_bar.dart';
import 'package:ios_club_app/ui/components/page_app_bar.dart';

void main() {
  testWidgets('should_show_cupertino_back_button_when_route_can_pop', (
    WidgetTester tester,
  ) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(appBar: PageAppBar(title: 'Home')),
      ),
    );

    final backButton = find.byIcon(CupertinoIcons.chevron_back);
    expect(backButton, findsNothing);

    navigatorKey.currentState!.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(appBar: PageAppBar(title: 'Details')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Details'), findsOneWidget);
    expect(backButton, findsOneWidget);

    await tester.tap(backButton);
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(backButton, findsNothing);
  });

  testWidgets('should_render_frosted_glass_backdrop_when_translucent_is_true', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          extendBodyBehindAppBar: true,
          appBar: PageAppBar(title: 'Frosted'),
          body: SizedBox.expand(),
        ),
      ),
    );

    expect(find.byType(FrostedGlassBar), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
    final FrostedGlassBar bar = tester.widget(find.byType(FrostedGlassBar));
    expect(bar.showBottomBorder, isFalse);
  });

  testWidgets('should_omit_frosted_glass_when_translucent_is_false', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          appBar: PageAppBar(title: 'Plain', translucent: false),
          body: SizedBox.expand(),
        ),
      ),
    );

    expect(find.byType(FrostedGlassBar), findsNothing);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('should_render_progressive_blur_when_top_padding_is_positive', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.only(top: 59)),
          child: Scaffold(
            body: Stack(
              children: [
                SizedBox.expand(),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: ProgressiveBlurOverlay(),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(ProgressiveBlurOverlay), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNWidgets(5));
    expect(
      find.descendant(
        of: find.byType(ProgressiveBlurOverlay),
        matching: find.byType(IgnorePointer),
      ),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byType(ProgressiveBlurOverlay)).height,
      59 + ProgressiveBlurOverlay.defaultExtraExtent,
    );
  });

  testWidgets('should_hide_progressive_blur_when_top_padding_is_zero', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.zero),
          child: Scaffold(body: ProgressiveBlurOverlay()),
        ),
      ),
    );

    expect(find.byType(BackdropFilter), findsNothing);
  });
}
