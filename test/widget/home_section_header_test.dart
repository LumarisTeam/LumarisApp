import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/models/tile_configuration.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/models/edu_api_models.dart';
import 'package:ios_club_app/features/education/models/exam_model.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:ios_club_app/state/tile_edit_notifier.dart';
import 'package:ios_club_app/ui/components/tiles/tile_edit_controls.dart';
import 'package:ios_club_app/ui/pages/home_page/exam_card.dart';
import 'package:ios_club_app/ui/pages/home_page/home_section_header.dart';
import 'package:ios_club_app/ui/pages/home_page/schedule_widget.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyScheduleStore extends ScheduleStore {
  @override
  ScheduleState build() => const ScheduleState(isLoading: false);
}

List<Override> _overrides() => [
  scheduleStoreProvider.overrideWith(_EmptyScheduleStore.new),
  tileConfigurationReaderProvider.overrideWithValue(
    () async => TileConfigurationList.defaultConfig(),
  ),
  tileConfigurationWriterProvider.overrideWithValue((config) async {}),
  availableTilesReaderProvider.overrideWithValue(
    () => const ['电费', '校车', '饭卡'],
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final DateTime now = DateTime.now();
    SharedPreferences.setMockInitialValues({
      PrefsKeys.EXAM_DATA: jsonEncode(
        ExamResponse(
          exams: [
            ExamItem(
              name: '高等数学',
              examTime: '${now.year + 1}-12-01 09:00-11:00',
              room: '教学楼 101',
              seatNo: '12',
            ),
          ],
          canClick: true,
        ).toJson(),
      ),
      PrefsKeys.EXAM_TIME: now.microsecondsSinceEpoch,
    });
    await PrefsService.init();
  });

  testWidgets(
    'should_unify_home_section_headers_with_page_header_style_and_section_actions',
    (WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(),
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            theme: McThemeData.materialTheme(McColors.light),
            home: Scaffold(
              body: ListView(
                children: const [
                  ScheduleWidget(),
                  TileEditControls(),
                  ExamCard(),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(HomeSectionHeader), findsNWidgets(3));
      expect(find.byType(McSectionAction), findsNWidgets(3));
      expect(find.byType(McGlassActionGroup), findsNothing);
      expect(find.byType(McSectionHeader), findsNothing);

      for (final String title in const ['今日课表', '快捷功能', '近期考试']) {
        final Finder titleFinder = find.text(title);
        final Text text = tester.widget<Text>(titleFinder);
        expect(text.style, McPageHeader.titleStyle);
        expect(tester.getTopLeft(titleFinder).dx, 16);
      }

      for (final Element action in find.byType(McSectionAction).evaluate()) {
        final Rect rect = tester.getRect(find.byWidget(action.widget));
        expect(rect.right, 390 - 16);
      }

      expect(find.byIcon(CupertinoIcons.gear_solid), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.pencil), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.arrow_clockwise), findsOneWidget);
    },
  );
}
