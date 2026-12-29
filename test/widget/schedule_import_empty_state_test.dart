import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/ui/components/schedule/schedule_import_empty_state.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'should_offer_import_when_schedule_is_empty_${brightness.name}',
      (tester) async {
        var imports = 0;
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            theme: McThemeData.materialTheme(
              brightness == Brightness.dark ? McColors.dark : McColors.light,
            ),
            home: Center(
              child: ScheduleImportEmptyState(onImport: () => imports++),
            ),
          ),
        );
        final empty = find.byType(McEmpty);
        final l10n = AppLocalizations.of(tester.element(empty));
        expect(tester.widget<McEmpty>(empty).card, isFalse);
        expect(find.text(l10n.scheduleNotImported), findsOneWidget);
        expect(find.text(l10n.scheduleNotImportedHint), findsOneWidget);
        await tester.tap(find.text(l10n.importSchedule));
        await tester.pumpAndSettle();
        expect(imports, 1);
      },
    );
  }
}
