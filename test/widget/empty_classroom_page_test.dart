import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ios_club_app/features/education/models/classroom_models.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/empty_classroom_store.dart';
import 'package:ios_club_app/ui/components/frosted_glass_bar.dart';
import 'package:ios_club_app/ui/components/page_app_bar.dart';
import 'package:ios_club_app/ui/pages/empty_classroom_page/empty_classroom_page.dart';

class _TestNotifier extends EmptyClassroomNotifier {
  @override
  EmptyClassroomState build() => EmptyClassroomState(
    units: const [
      ClassroomUnit(
        value: '1',
        name: '第1节',
        time: '08:00-08:50',
        dayPart: 'MORNING',
      ),
    ],
    selectedUnits: const ['1'],
    hasQueried: true,
    results: [
      for (int i = 1; i <= 7; i++)
        FreeRoom.fromJson({
          'id': i,
          'name': 'Room $i',
          'buildingName': i <= 6 ? 'A' : 'B',
          'floor': 1,
          'seats': 50,
          'roomTypeName': '普通',
        }),
    ],
  );
}

Future<void> _pump(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(320, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [emptyClassroomStoreProvider.overrideWith(_TestNotifier.new)],
      child: MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: McThemeData.materialTheme(McColors.light),
        home: const Scaffold(
          extendBodyBehindAppBar: true,
          appBar: PageAppBar(title: '空教室查询'),
          body: EmptyClassroomContent(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('should_scroll_under_frosted_header_when_swiping_up', (
    tester,
  ) async {
    await _pump(tester);
    await tester.binding.setSurfaceSize(const Size(320, 540));
    await tester.pumpAndSettle();
    final header = find.byType(FrostedGlassBar);
    final campus = find.text('校区');
    final bottom = tester.getBottomLeft(header).dy;
    expect(tester.getTopLeft(campus).dy, greaterThan(bottom));
    await tester.drag(find.text('节次'), const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(header).dy, bottom);
    expect(tester.getTopLeft(campus).dy, lessThan(bottom));
  });

  testWidgets('should_reveal_filters_when_opened', (tester) async {
    await _pump(tester);
    expect(find.text('08:00-08:50'), findsNothing);
    expect(find.text('教室类型'), findsNothing);
    await tester.tap(find.text('节次'));
    await tester.pumpAndSettle();
    expect(find.text('08:00-08:50'), findsOneWidget);
    await tester.tap(find.text('更多筛选'));
    await tester.pumpAndSettle();
    expect(find.text('教室类型'), findsOneWidget);
  });
  testWidgets('should_reset_page_when_switching_buildings', (tester) async {
    await _pump(tester);
    expect(find.textContaining('·'), findsNothing);
    expect(find.text('Room 5'), findsOneWidget);
    expect(find.text('Room 6'), findsNothing);
    await tester.tap(
      find.byTooltip(
        MaterialLocalizations.of(
          tester.element(find.byType(EmptyClassroomContent)),
        ).nextPageTooltip,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Room 6'), findsOneWidget);
    await tester.tap(find.text('B 1 间'));
    await tester.pumpAndSettle();
    expect(find.text('Room 7'), findsOneWidget);
    expect(find.text('Room 6'), findsNothing);
  });
}
