import 'package:flutter_test/flutter_test.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';

import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/ui/pages/schedule_list_page/custom_course_manage_page.dart';

void main() {
  for (final area in ['title', 'field', 'save', 'first period']) {
    testWidgets('should handle course sheet when interacting with $area', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (area == 'first period') {
        tester.view.padding = const FakeViewPadding(top: 59);
        tester.view.viewPadding = const FakeViewPadding(top: 59);
      }
      String? saved;
      List<int>? weeks;
      await tester.pumpWidget(
        MaterialApp(
          theme: McThemeData.materialTheme(McColors.light),
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAddEditCourseSheet(
                  context: context,
                  onSave: (course) {
                    saved = course.courseName;
                    weeks = course.weekIndexes;
                  },
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final field = find.byType(CupertinoTextField).first;
      if (area == 'first period') {
        final l10n = AppLocalizations.of(tester.element(field));
        await tester.tap(find.text(l10n.courseEndUnit));
        await tester.pumpAndSettle();
        final first = find.text(l10n.periodUnit(1)).last;
        expect(tester.getTopLeft(first).dy, greaterThan(59));
        await tester.tap(first);
        await tester.pumpAndSettle();
        expect(find.text(l10n.periodUnit(1)), findsNWidgets(2));
        expect(find.text(l10n.periodUnit(2)), findsNothing);
        await tester.tap(find.text(l10n.cancel));
      } else if (area == 'save') {
        await tester.enterText(field, 'Math');
        await tester.pump();
        await tester.dragFrom(const Offset(25, 490), const Offset(0, -160));
        await tester.pumpAndSettle();
        await tester.tap(find.text('5'));
        await tester.pump();
        await tester.tap(
          find.text(AppLocalizations.of(tester.element(field)).save),
        );
      } else {
        await tester.flingFrom(
          area == 'title'
              ? Offset(
                  195,
                  tester.getTopLeft(find.byType(AddEditCourseDialog)).dy + 32,
                )
              : tester.getCenter(field),
          const Offset(0, 410),
          1300,
        );
      }
      await tester.pumpAndSettle();
      expect(find.byType(AddEditCourseDialog), findsNothing);
      if (area == "save") {
        expect(weeks, hasLength(19));
        expect(weeks, isNot(contains(5)));
      }
      expect(saved, area == 'save' ? 'Math' : null);
    });
  }
}
