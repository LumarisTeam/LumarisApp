import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ios_club_app/features/education/models/info_model.dart';
import 'package:ios_club_app/features/education/models/program_module.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/ui/components/study_credit_card.dart';
import 'package:ios_club_app/ui/pages/program_page/program_completion_page.dart';
import 'package:ios_club_app/ui/pages/program_page/program_module_page.dart';
import 'package:ios_club_app/ui/theme/app_theme_color.dart';

void main() {
  final plan = InfoModel(
    type: '主修',
    total: TotalData(name: '总学分', actual: 100.5, full: 170),
    other: [
      TotalData(name: '通识教育教学模块', actual: 45.5, full: 67),
      TotalData(name: '实践', actual: 36, full: 35),
      TotalData(name: '其他', actual: 0, full: 0),
    ],
  );
  final root = ProgramModule.fromJson({
    'cultivateType': '主修',
    'requiredCredits': 170,
    'passedCredits': 101,
    'outerCourses': [
      {'name': '计划外课程', 'credits': 1, 'status': 'PASSED'},
    ],
    'children': [
      {
        'name': '通识教育教学模块',
        'requiredCredits': 67,
        'passedCredits': 45.5,
        'status': 'FAILED',
        'children': [
          {
            'name': '核心必修',
            'requiredCredits': 47.5,
            'passedCredits': 20,
            'takingCredits': 3.5,
            'status': 'FAILED',
            'courses': [
              {
                'name': '高等数学',
                'credits': 3.5,
                'status': 'TAKING',
                'systemStatus': 'UNREPAIRED',
              },
              {'name': '已修课程', 'credits': 1, 'status': 'PASSED'},
              {'name': '待修课程', 'credits': 1, 'status': 'UNREPAIRED'},
            ],
          },
        ],
      },
      {
        'name': '实践',
        'requiredCredits': 35,
        'passedCredits': 36,
        'status': 'PASSED',
      },
      {
        'name': '其他',
        'requiredCredits': 0,
        'passedCredits': 0,
        'status': 'PASSED',
      },
    ],
  });

  testWidgets('should_follow_luui_glass_theme_and_refresh_selected_plan', (
    tester,
  ) async {
    McGlassTheme.debugLiquidSupportedOverride = true;
    addTearDown(() => McGlassTheme.debugLiquidSupportedOverride = null);
    final style = ValueNotifier(McGlassStyle.liquid);
    addTearDown(style.dispose);
    int requests = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          programModulesProvider('主修').overrideWith((ref) async {
            requests++;
            return [root];
          }),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          theme: AppThemeColor.blue.materialTheme(Brightness.light),
          builder: (context, child) => ValueListenableBuilder(
            valueListenable: style,
            builder: (context, value, _) =>
                McGlassTheme(style: value, child: child!),
          ),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ProgramCompletionPage(data: plan),
                ),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.byType(McPageScaffold), findsOneWidget);
    expect(find.byType(McScrollEdge), findsOneWidget);
    expect(find.byType(McGlassActionGroup), findsNWidgets(2));
    expect(
      McGlassTheme.isLiquid(
        tester.element(find.byType(McSegmentedControl<bool>)),
      ),
      isTrue,
    );
    await tester.tap(find.byTooltip('刷新数据'));
    await tester.pumpAndSettle();
    expect(requests, 2);
    style.value = McGlassStyle.frosted;
    await tester.pumpAndSettle();
    expect(find.byType(McGlassActionGroup), findsNothing);
    expect(
      McGlassTheme.isLiquid(
        tester.element(find.byType(McSegmentedControl<bool>)),
      ),
      isFalse,
    );
    expect(find.text('主修学分'), findsOneWidget);
    expect(requests, 2);
  });

  testWidgets('should_show_selected_plan_and_filter_modules_when_card_tapped', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(380, 1100);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          programModulesProvider('主修').overrideWith((ref) async => [root]),
        ],
        child: MaterialApp(
          theme: AppThemeColor.blue.materialTheme(Brightness.light),
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: Builder(
              builder: (context) => StudyCreditCard(
                data: plan,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ProgramCompletionPage(data: plan),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('主修学分'));
    await tester.pumpAndSettle();
    expect(find.text('培养方案完成情况'), findsOneWidget);
    expect(find.text('59%'), findsOneWidget);
    expect(find.text('计划外课程'), findsOneWidget);
    expect(find.text('实际完成 36 学分'), findsOneWidget);
    expect(find.text('未设置学分要求'), findsOneWidget);
    await tester.tap(find.text('未完成'));
    await tester.pumpAndSettle();
    expect(find.text('实践'), findsNothing);
    expect(find.text('其他'), findsNothing);
    await tester.tap(find.text('通识教育'));
    await tester.pumpAndSettle();
    expect(find.byType(ProgramModulePage), findsOneWidget);
    expect(find.text('核心必修'), findsOneWidget);
    expect(find.text('在读'), findsOneWidget);
    expect(find.text('未修'), findsOneWidget);
    expect(find.text('系统检查 未修'), findsOneWidget);
    expect(find.text('已修课程'), findsNothing);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(find.text('已修课程'), findsOneWidget);
    // 没完成的排在前面。
    expect(
      tester.getTopLeft(find.text('待修课程')).dy,
      lessThan(tester.getTopLeft(find.text('已修课程')).dy),
    );
  });

  testWidgets(
    'should_keep_duplicate_modules_and_direct_courses_when_minor_selected',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1100);
      addTearDown(tester.view.reset);
      final minor = InfoModel(
        type: '辅修',
        total: TotalData(name: '总学分', actual: 15.5, full: 39),
        other: [],
      );
      final audit = ProgramModule.fromJson({
        'cultivateType': '辅修',
        'requiredCredits': 39,
        'passedCredits': 15.5,
        'requiredSubModules': 5,
        'passedSubModules': 0,
        'children': [
          for (final credits in [10, 5])
            {
              'name': '专业基础课程-必修',
              'requiredCredits': credits,
              'passedCredits': credits,
              'status': 'FAILED',
              'requiredSubModules': 1,
              'passedSubModules': 0,
              'courses': [
                {'name': '课程$credits', 'credits': credits, 'status': 'TAKING'},
              ],
            },
        ],
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            programModulesProvider('辅修').overrideWith((ref) async => [audit]),
          ],
          child: MaterialApp(
            theme: AppThemeColor.blue.materialTheme(Brightness.light),
            locale: const Locale('zh'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: ProgramCompletionPage(data: minor),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('辅修学分'), findsOneWidget);
      expect(find.text('子模块 0 / 5'), findsOneWidget);
      expect(find.text('学分已达标'), findsNothing);
      await tester.tap(find.text('未完成'));
      await tester.pumpAndSettle();
      final titles = find.text('专业基础课程-必修');
      expect(titles, findsNWidgets(2));
      await tester.tap(titles.last);
      await tester.pumpAndSettle();
      expect(find.text('课程5'), findsOneWidget);
      expect(find.text('课程10'), findsNothing);
    },
  );

  testWidgets('should_fit_large_text_and_reduce_motion_when_narrow_and_dark', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          programModulesProvider('主修').overrideWith((ref) async => [root]),
        ],
        child: MaterialApp(
          theme: AppThemeColor.blue.materialTheme(Brightness.dark),
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(1.8),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: ProgramCompletionPage(data: plan),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('通识教育'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('通识教育'));
    await tester.pumpAndSettle();
    expect(find.text('高等数学'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('should_fallback_and_retry_when_modules_request_fails', (
    tester,
  ) async {
    int attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          programModulesProvider('主修').overrideWith((ref) async {
            attempts++;
            if (attempts == 1) {
              throw Exception('network timeout');
            }
            return [root];
          }),
        ],
        child: MaterialApp(
          theme: AppThemeColor.blue.materialTheme(Brightness.light),
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: ProgramCompletionPage(data: plan),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('主修学分'), findsOneWidget);
    expect(find.text('通识教育'), findsOneWidget);
    expect(find.text('加载失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.text('加载失败'), findsNothing);
    expect(find.text('计划外课程'), findsOneWidget);
  });
}
