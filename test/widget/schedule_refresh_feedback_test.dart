import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _course = CourseModel(
  courseName: '高等数学',
  room: '草堂A101',
  teachers: const ['张老师'],
  weekday: 1,
  startUnit: 1,
  endUnit: 2,
  weekIndexes: const [1],
);

class _ScheduleStore extends ScheduleStore {
  _ScheduleStore(this.result, {required this.hasCourses});

  final ScheduleRefreshResult? result;
  final bool hasCourses;

  @override
  ScheduleState build() => ScheduleState(
    isLoading: false,
    maxWeek: 1,
    currentWeek: 1,
    allCourses: [
      hasCourses ? [_course] : [],
    ],
  );

  @override
  Future<void> refreshCourses() async =>
      state = state.copyWith(lastRefresh: result);
}

class _UserStore extends UserStore {
  _UserStore(this.signedIn);

  final bool signedIn;

  @override
  UserState build() => UserState(isLogin: signedIn);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    TimeService.useBuiltInTables();
  });

  Future<void> tapRefresh(
    WidgetTester tester,
    ScheduleRefreshResult? result, {
    bool hasCourses = true,
    bool signedIn = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    AppRouter.go(AppRoutes.schedule);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          scheduleStoreProvider.overrideWith(
            () => _ScheduleStore(result, hasCourses: hasCourses),
          ),
          userStoreProvider.overrideWith(() => _UserStore(signedIn)),
        ],
        child: MaterialApp.router(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: McThemeData.materialTheme(McColors.light),
          routerConfig: AppRouter.router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('scheduleRefresh')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  const failed = ScheduleRefreshResult(error: ScheduleRefreshError.network);

  testWidgets('should_show_complete_when_courses_come_from_server', (
    tester,
  ) async {
    await tapRefresh(tester, const ScheduleRefreshResult(courseCount: 1));
    expect(find.text('更新完成'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('should_say_local_data_is_shown_when_refresh_falls_back', (
    tester,
  ) async {
    await tapRefresh(tester, failed);
    expect(find.text('更新完成'), findsNothing);
    expect(find.text('更新失败，当前显示本地数据'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('should_only_show_failure_when_there_is_no_local_course', (
    tester,
  ) async {
    await tapRefresh(tester, failed, hasCourses: false);
    expect(find.text('更新完成'), findsNothing);
    expect(find.text('更新失败'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('should_not_claim_completion_when_result_was_discarded', (
    tester,
  ) async {
    await tapRefresh(tester, null);
    expect(find.text('更新完成'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('should_show_complete_when_guest_reloads_local_timetable', (
    tester,
  ) async {
    await tapRefresh(tester, failed, signedIn: false);
    expect(find.text('更新完成'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });
}
