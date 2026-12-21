import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/ui/components/frosted_glass_bar.dart';
import 'package:ios_club_app/ui/components/page_scaffold.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget wrapWithMediaQuery(Widget child, {required EdgeInsets padding}) {
    return MaterialApp(
      theme: McThemeData.materialTheme(McColors.light),
      home: MediaQuery(
        data: MediaQueryData(size: const Size(390, 844), padding: padding),
        child: child,
      ),
    );
  }

  testWidgets(
    'should_extend_behind_app_bar_and_merge_safe_padding_into_scroll_view',
    (tester) async {
      await tester.pumpWidget(
        wrapWithMediaQuery(
          const PageScaffold(
            title: '测试页',
            maxWidth: 600,
            contentPadding: EdgeInsets.fromLTRB(16, 12, 16, 32),
            child: SizedBox(height: 1200, child: Text('正文')),
          ),
          padding: const EdgeInsets.only(top: 47, bottom: 34),
        ),
      );

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.extendBodyBehindAppBar, isTrue);
      expect(find.byType(FrostedGlassBar), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byType(SingleChildScrollView),
          matching: find.byType(SafeArea),
        ),
        findsNothing,
      );
      expect(
        tester.getRect(find.byType(SingleChildScrollView)).bottom,
        tester.getRect(find.byType(Scaffold)).bottom,
      );

      final scrollView = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      );
      expect(
        scrollView.padding,
        const EdgeInsets.fromLTRB(16, 47 + kToolbarHeight + 12, 16, 34 + 32),
      );
      expect(find.text('正文'), findsOneWidget);
    },
  );

  testWidgets('should_pass_safe_padding_to_builder_constructor', (
    tester,
  ) async {
    EdgeInsets? receivedPadding;

    await tester.pumpWidget(
      wrapWithMediaQuery(
        PageScaffold.builder(
          title: '自定义滚动页',
          bodyBuilder: (context, safePadding) {
            receivedPadding = safePadding;
            return ListView(
              padding: safePadding,
              children: const [Text('条目 1')],
            );
          },
        ),
        padding: const EdgeInsets.only(
          top: 44,
          bottom: 34,
          left: 10,
          right: 10,
        ),
      ),
    );

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.extendBodyBehindAppBar, isTrue);
    expect(
      receivedPadding,
      const EdgeInsets.only(
        top: 44 + kToolbarHeight,
        bottom: 34,
        left: 10,
        right: 10,
      ),
    );
    expect(find.text('条目 1'), findsOneWidget);
  });
}
