import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/models/edu_api_models.dart';
import 'package:ios_club_app/features/education/models/exam_model.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/ui/pages/home_page/exam_card.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
  });

  for (final double width in <double>[390, 800]) {
    testWidgets('should_layout_exams_and_scroll_home_when_width_is_$width', (
      WidgetTester tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 600);
      addTearDown(tester.view.reset);

      final DateTime now = DateTime.now();
      final String time = '${now.year + 1}-12-01 09:00-11:00';
      final ExamResponse response = ExamResponse(
        exams: List<ExamItem>.generate(
          12,
          (int index) => ExamItem(
            name: '考试 $index',
            examTime: time,
            room: '教学楼 101',
            seatNo: '12',
          ),
        ),
        canClick: true,
      );
      await PrefsService.instance.setString(
        PrefsKeys.EXAM_DATA,
        jsonEncode(response.toJson()),
      );
      await PrefsService.instance.setInt(
        PrefsKeys.EXAM_TIME,
        now.microsecondsSinceEpoch,
      );

      final ScrollController controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: ListView(
              controller: controller,
              children: const <Widget>[ExamCard(), Text('首页底部')],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('考试 0'), findsOneWidget);
      expect(controller.position.maxScrollExtent, greaterThan(0));

      await tester.drag(find.text('考试 0'), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(0));

      await tester.scrollUntilVisible(
        find.text('首页底部'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('首页底部').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final String locale in ['de', 'ru']) {
    testWidgets('should_not_overflow_header_when_locale_is_$locale', (
      WidgetTester tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(locale),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(body: ListView(children: const <Widget>[ExamCard()])),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final Rect button = tester.getRect(find.byType(McSectionAction));
      expect(button.right, lessThanOrEqualTo(360 - 16));
    });
  }
}
