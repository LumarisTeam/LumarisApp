import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:ios_club_app/ui/pages/home_page/schedule_widget.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 雁塔作息表里 5、6 节没有时间。
final _course = CourseModel(
  courseName: '午间自定义课',
  room: '教一101',
  campus: TimeService.yanTaCampus,
  weekday: DateTime.now().weekday,
  weekIndexes: [1],
  startUnit: 5,
  endUnit: 6,
  isCustom: true,
);

class _ScheduleStore extends ScheduleStore {
  @override
  ScheduleState build() => ScheduleState(
    isLoading: false,
    currentWeek: 1,
    maxWeek: 1,
    allCourses: [
      [_course],
      [_course],
    ],
  );
}

void main() {
  testWidgets('should_show_today_course_when_section_has_no_time', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    TimeService.useBuiltInTables();
    TimeService.clearImportedTable();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [scheduleStoreProvider.overrideWith(_ScheduleStore.new)],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: McThemeData.materialTheme(McColors.light),
          builder: (context, child) => Material(child: child),
          home: const Scaffold(body: ScheduleWidget()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('午间自定义课'), findsOneWidget);
    final l10n = await AppLocalizations.delegate.load(const Locale('zh'));
    expect(find.text(l10n.periodRange(5, 6)), findsOneWidget);
  });
}
