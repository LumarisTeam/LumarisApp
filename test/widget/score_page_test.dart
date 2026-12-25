import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ios_club_app/core/repositories/score_repository.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/models/score_model.dart';
import 'package:ios_club_app/features/education/models/semester_model.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/ui/pages/score_page/score_page.dart';

class _SignedInUserStore extends UserStore {
  @override
  UserState build() => const UserState(isLogin: true);
}

void main() {
  late Directory directory;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    directory = await Directory.systemTemp.createTemp('score_page_test_');
    Hive.init(directory.path);
    Hive.registerAdapter(ScoreModelAdapter());
    Hive.registerAdapter(ScoreListAdapter());
    Hive.registerAdapter(SemesterModelAdapter());
    await ScoreRepository().saveScores([
      ScoreList(
        semester: SemesterModel(
          semester: '2025-2026-1',
          name: '2025-2026 第一学期',
        ),
        list: [
          ScoreModel(
            name: '测试课程',
            lessonCode: 'CS001',
            grade: '90',
            gpa: '4.0',
            credit: '3',
          ),
        ],
      ),
    ]);
  });

  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('should_load_once_when_page_mounts_and_locale_changes', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1000);
    addTearDown(tester.view.reset);

    final ValueNotifier<Locale> locale = ValueNotifier(const Locale('zh'));
    addTearDown(locale.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userStoreProvider.overrideWith(_SignedInUserStore.new)],
        child: ValueListenableBuilder<Locale>(
          valueListenable: locale,
          builder: (BuildContext context, Locale value, Widget? child) {
            return MaterialApp(
              locale: value,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: const ScorePage(),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('测试课程'), findsOneWidget);

    // 清除缓存后切换语言，页面应保留已加载的成绩而不再次读取数据。
    await tester.runAsync(() => ScoreRepository().clear());
    locale.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('测试课程'), findsOneWidget);
  });
}
