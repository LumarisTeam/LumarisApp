import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/ui/pages/helper_page/helper_page.dart';

void main() {
  testWidgets('should_sync_tabs_when_tapping_and_swiping_help_pages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HelperPage(),
      ),
    );
    await tester.pumpAndSettle();
    McTabBar tabs() => tester.widget<McTabBar>(find.byType(McTabBar));
    final pages = find.byType(PageView);
    expect(tabs().selectedIndex, 0);
    await tester.tap(find.text(tabs().labels[1]).first);
    await tester.pumpAndSettle();
    expect(tabs().selectedIndex, 1);
    expect(tester.widget<PageView>(pages).controller!.page, 1);
    await tester.drag(pages, const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(tabs().selectedIndex, 2);
    expect(tester.takeException(), isNull);
  });
}
