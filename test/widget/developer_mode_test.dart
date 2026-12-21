import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoButton, CupertinoContextMenuAction;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_app_info.dart';
import 'package:ios_club_app/features/developer/services/developer_credentials.dart';
import 'package:ios_club_app/features/developer/services/developer_diagnostics_controller.dart';
import 'package:ios_club_app/features/developer/services/developer_export_service.dart';
import 'package:ios_club_app/features/developer/services/developer_search_service.dart';
import 'package:ios_club_app/features/developer/sources/developer_source_utils.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/developer_mode_store.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/ui/pages/developer_page/developer_entry_detail.dart';
import 'package:ios_club_app/ui/pages/developer_page/developer_entry_page.dart';
import 'package:ios_club_app/ui/pages/developer_page/developer_overview_page.dart';
import 'package:ios_club_app/ui/pages/developer_page/developer_source_page.dart';
import 'package:ios_club_app/ui/pages/setting_page/setting_page.dart';
import 'package:ios_club_app/ui/pages/setting_page/version_setting.dart';

import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SyntheticCounters {
  int prefsCollections = 0;
  int hiveCollections = 0;
}

class _CountingSearchService extends DeveloperSearchService {
  int calls = 0;
  final List<DeveloperSnapshot?> snapshots = <DeveloperSnapshot?>[];

  @override
  List<DeveloperSearchHit> search(
    DeveloperSnapshot? snapshot, {
    String query = '',
    DeveloperSection? section,
    String? sourceId,
  }) {
    calls++;
    snapshots.add(snapshot);
    return super.search(
      snapshot,
      query: query,
      section: section,
      sourceId: sourceId,
    );
  }
}

class _FakeCredentialReader extends DeveloperCredentialReader {
  _FakeCredentialReader();

  String? value = 'synthetic-secret-pw';
  int inspectCount = 0;
  int readCount = 0;

  @override
  Future<DeveloperCredentialStatus> inspect(
    DeveloperCredentialSpec spec,
  ) async {
    inspectCount++;
    return DeveloperCredentialStatus(
      spec: spec,
      configured: true,
      sources: const <String>['keychain'],
    );
  }

  @override
  Future<String?> readValue(String credentialId) async {
    readCount++;
    if (credentialId != 'password') return null;
    return value;
  }
}

List<DeveloperDataSource> _buildSyntheticSources({
  required _FakeCredentialReader credentialReader,
  required _SyntheticCounters counters,
}) {
  return <DeveloperDataSource>[
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'storage.prefs',
        section: DeveloperSection.storage,
        titleKey: 'developerSourcePrefs',
        location: 'synthetic_prefs',
        readApi: 'synthetic read only',
        sensitivity: DeveloperSensitivity.personal,
        sideEffectNotes: 'synthetic read only, no writes',
      ),
      handler: (_) async {
        counters.prefsCollections++;
        return DeveloperRawSourceResult(
          status: DeveloperReadStatus.success,
          entries: <DeveloperRawEntry>[
            DeveloperRawEntry(
              id: 'profile',
              name: 'Profile JSON',
              key: 'user_data',
              type: 'object',
              rawValue: <String, Object?>{
                'studentId': 'S-WIDGET',
                'cookie': 'widget-cookie',
                'display': '合成用户',
                'count': 3,
                'nested': <String, Object?>{'teacher': '合成教师'},
              },
              sensitivity: DeveloperSensitivity.personal,
              allowUnknownFields: true,
            ),
            const DeveloperRawEntry(
              id: 'profile_alt',
              name: 'Second Profile JSON',
              key: 'second_profile',
              type: 'object',
              rawValue: <String, Object?>{
                'studentId': 'S-WIDGET-SECOND',
                'display': '第二条资料',
              },
              sensitivity: DeveloperSensitivity.personal,
            ),
            const DeveloperRawEntry(
              id: 'note',
              name: 'Synthetic Note',
              key: 'note',
              type: 'string',
              rawValue: '合成说明文本',
            ),
            const DeveloperRawEntry(
              id: 'strict_entry',
              name: 'Strict Entry',
              key: 'strict',
              type: 'object',
              rawValue: <String, Object?>{'unknownField': 'visible-secret'},
            ),
            const DeveloperRawEntry(
              id: 'empty_entry',
              name: 'Empty Entry',
              key: 'empty',
              type: 'object',
              rawValue: null,
              status: DeveloperReadStatus.empty,
            ),
            DeveloperRawEntry(
              id: 'large_entry',
              name: 'Large Entry',
              key: 'large',
              type: 'list',
              rawValue: List<int>.generate(250, (index) => index),
            ),
            const DeveloperRawEntry(
              id: 'dev_mode',
              name: 'Developer Mode Pref',
              key: PrefsKeys.DEVELOPER_MODE,
              type: 'bool',
              rawValue: true,
            ),
            const DeveloperRawEntry(
              id: '/Program/list',
              name: 'Slash Path Entry',
              key: 'request_cache_legacy_1',
              type: 'object',
              rawValue: <String, Object?>{
                'requestUrl': 'https://edu.example.com/Program/list',
                'index': 1,
              },
              allowUnknownFields: true,
            ),
            const DeveloperRawEntry(
              id: 'GET:/Bus/today',
              name: 'Colon Slash Entry',
              key: 'request_cache_legacy_2',
              type: 'object',
              rawValue: <String, Object?>{
                'requestUrl': 'https://edu.example.com/Bus/today',
                'index': 2,
              },
              allowUnknownFields: true,
            ),
          ],
        );
      },
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'storage.hive_boxes',
        section: DeveloperSection.storage,
        titleKey: 'developerSourceHiveBoxes',
        location: 'synthetic_hive',
        readApi: 'synthetic read only',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes: 'synthetic metadata only',
      ),
      handler: (_) async {
        counters.hiveCollections++;
        final entries = <DeveloperRawEntry>[];
        for (var index = 0; index < 56; index++) {
          final isNeedle = index == 0;
          entries.add(
            DeveloperRawEntry(
              id: isNeedle ? 'needle_item' : 'item_$index',
              name: isNeedle ? 'Needle Item' : 'Item $index',
              key: isNeedle ? 'needle_key' : 'key_$index',
              type: 'box_entry',
              rawValue: isNeedle
                  ? const <String, Object?>{
                      'open': true,
                      'note': 'special-value-777',
                    }
                  : <String, Object?>{'open': true, 'index': index},
              allowUnknownFields: true,
            ),
          );
        }
        return DeveloperRawSourceResult(
          status: DeveloperReadStatus.success,
          entries: entries,
        );
      },
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'business.guest_courses',
        section: DeveloperSection.business,
        titleKey: 'developerSourceGuestCourses',
        location: 'synthetic_guest_courses',
        readApi: 'synthetic empty source',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes: 'synthetic empty result',
      ),
      handler: (_) async =>
          const DeveloperRawSourceResult(status: DeveloperReadStatus.empty),
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'session.credentials',
        section: DeveloperSection.session,
        titleKey: 'developerSourceCredentials',
        location: 'synthetic_secure_storage',
        readApi: 'fake credential reader inspect',
        sensitivity: DeveloperSensitivity.credential,
        sideEffectNotes: 'metadata only, no raw value',
      ),
      handler: (_) async {
        final spec = DeveloperCredentialRegistry.specs.firstWhere(
          (item) => item.id == 'password',
        );
        final status = await credentialReader.inspect(spec);
        return DeveloperRawSourceResult(
          status: DeveloperReadStatus.success,
          entries: <DeveloperRawEntry>[
            DeveloperRawEntry(
              id: 'password',
              name: 'password',
              key: 'credential_status',
              type: 'credential',
              rawValue: status.toMetadata(),
              status: status.configured
                  ? DeveloperReadStatus.success
                  : DeveloperReadStatus.notFound,
              sensitivity: DeveloperSensitivity.credential,
              credentialKey: spec.id,
              allowUnknownFields: true,
            ),
          ],
        );
      },
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'system.notifications',
        section: DeveloperSection.system,
        titleKey: 'developerSourceNotifications',
        location: 'synthetic_notifications',
        readApi: 'synthetic failure',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes: 'synthetic failure source',
      ),
      handler: (_) async => const DeveloperRawSourceResult(
        status: DeveloperReadStatus.failed,
        message: 'Read failed: StateError',
      ),
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'logs.error_log',
        section: DeveloperSection.logs,
        titleKey: 'developerSourceErrorLog',
        location: 'synthetic_error_log',
        readApi: 'synthetic log',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes: 'synthetic read only',
      ),
      handler: (_) async => DeveloperRawSourceResult(
        status: DeveloperReadStatus.success,
        entries: <DeveloperRawEntry>[
          failedEntry(
            id: 'failed_entry',
            name: 'Failed Entry',
            key: 'error_log',
            type: 'log',
            error: StateError('synthetic log failure'),
          ),
        ],
      ),
    ),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _FakeCredentialReader fakeReader;
  late _SyntheticCounters counters;
  late _CountingSearchService searchService;
  late ProviderContainer container;
  late List<MethodCall> platformCalls;
  var lifecycleInBackground = false;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await PrefsService.init();
    PackageInfo.setMockInitialValues(
      appName: '光序',
      packageName: 'ios_club_app',
      version: '1.0.0',
      buildNumber: '77',
      buildSignature: '',
    );
  });

  setUp(() async {
    await PrefsService.instance.clear();
    fakeReader = _FakeCredentialReader();
    counters = _SyntheticCounters();
    searchService = _CountingSearchService();
    tempDir = await Directory.systemTemp.createTemp('developer_widget_test_');
    final sources = _buildSyntheticSources(
      credentialReader: fakeReader,
      counters: counters,
    );
    platformCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter.baseflow.com/permissions/methods'),
          (call) async => 0,
        );
    container = ProviderContainer(
      overrides: [
        developerDataSourceRegistryProvider.overrideWithValue(sources),
        developerCredentialReaderProvider.overrideWithValue(fakeReader),
        developerSearchServiceProvider.overrideWithValue(searchService),
        developerExportServiceProvider.overrideWithValue(
          DeveloperExportService(
            tempDirectoryResolver: () async => tempDir,
            appInfoLoader: () async => const DeveloperAppInfo(
              appName: '光序测试',
              version: '1.0.0',
              buildNumber: '77',
              platform: 'test',
            ),
            now: () => DateTime(2026, 12, 16, 10, 0, 0),
          ),
        ),
      ],
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter.baseflow.com/permissions/methods'),
          null,
        );
    if (lifecycleInBackground) {
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.hidden,
      );
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.inactive,
      );
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      lifecycleInBackground = false;
    }
    container.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
    await PrefsService.instance.clear();
  });

  Future<void> prepareEnabled({bool collect = true}) async {
    await container.read(developerModeStoreProvider.notifier).enable();
    if (collect) {
      await container
          .read(developerDiagnosticsControllerProvider.notifier)
          .refresh();
    }
  }

  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    for (var attempt = 0; attempt < 200; attempt++) {
      if (condition()) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    expect(condition(), isTrue);
  }

  Future<void> dismissToasts(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  Future<void> pumpPage(
    WidgetTester tester,
    Widget home, {
    Size? size,
    ThemeMode themeMode = ThemeMode.light,
    double textScale = 1.0,
    bool settle = true,
  }) async {
    final effectiveSize = size ?? const Size(900, 1400);
    tester.view.physicalSize = effectiveSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final lightTheme = McThemeData.materialTheme(McColors.light);
    final darkTheme = McThemeData.materialTheme(McColors.dark);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: themeMode,
          builder: textScale == 1.0
              ? null
              : (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child!,
                ),
          home: home,
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    if (settle) {
      await tester.pumpAndSettle();
    }
  }

  Future<void> enterBackground(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    lifecycleInBackground = true;
    await tester.pumpAndSettle();
  }

  Future<void> returnForeground(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    lifecycleInBackground = false;
    await tester.pumpAndSettle();
  }

  Widget routerApp() {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: AppRouter.router,
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: McThemeData.materialTheme(McColors.light),
        darkTheme: McThemeData.materialTheme(McColors.dark),
        themeMode: ThemeMode.light,
      ),
    );
  }

  Future<void> pumpRouterApp(WidgetTester tester) async {
    await tester.pumpWidget(routerApp());
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(
    WidgetTester tester,
    String key, {
    bool settle = true,
  }) async {
    final finder = find.byKey(ValueKey(key));
    expect(finder, findsOneWidget, reason: 'missing key $key');
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  String treeValue(WidgetTester tester, String pointer) {
    final finder = find.byKey(ValueKey('developer_tree_value_$pointer'));
    expect(finder, findsOneWidget, reason: 'missing tree value $pointer');
    final widget = tester.widget<SelectableText>(finder);
    return widget.data ?? widget.textSpan?.toPlainText() ?? '';
  }

  String selectableTextUnder(WidgetTester tester, String key) {
    final finder = find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(SelectableText),
    );
    expect(
      finder,
      findsOneWidget,
      reason: 'missing selectable text under $key',
    );
    final widget = tester.widget<SelectableText>(finder);
    return widget.data ?? widget.textSpan?.toPlainText() ?? '';
  }

  String? lastClipboardText() {
    for (final call in platformCalls.reversed) {
      if (call.method == 'Clipboard.setData') {
        final arguments = call.arguments;
        if (arguments is Map && arguments['text'] is String) {
          return arguments['text'] as String;
        }
      }
    }
    return null;
  }

  group('入口与设置页', () {
    testWidgets(
      'should_enable_mode_when_context_menu_action_selected_and_keep_tap',
      (tester) async {
        await pumpPage(
          tester,
          const Scaffold(body: SingleChildScrollView(child: VersionSetting())),
        );
        final tileFinder = find.byType(McListTile).first;
        final tile = tester.widget<McListTile>(tileFinder);
        expect(tile.onTap, isNotNull);
        expect(tile.onLongPress, isNull);
        expect(find.byType(McContextMenu), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(McContextMenu),
            matching: find.byType(McCard),
          ),
          findsOneWidget,
        );
        final originalCardSize = tester.getSize(find.byType(McCard));
        expect(readDeveloperModeEnabled(), isFalse);

        await tester.tap(tileFinder);
        await tester.pump();
        expect(readDeveloperModeEnabled(), isFalse);

        final gesture = await tester.startGesture(tester.getCenter(tileFinder));
        await tester.pump(const Duration(milliseconds: 1200));
        await tester.pumpAndSettle();
        await gesture.up();
        await tester.pumpAndSettle();
        expect(readDeveloperModeEnabled(), isFalse);
        final previewCard = find.byType(McCard).last;
        final previewCardSize = tester.getSize(previewCard);
        expect(previewCardSize.width, originalCardSize.width);
        expect(previewCardSize.height, originalCardSize.height);
        final action = find.widgetWithText(CupertinoContextMenuAction, '开发者模式');
        expect(action, findsOneWidget);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(readDeveloperModeEnabled(), isTrue);
        expect(container.read(developerModeStoreProvider).enabled, isTrue);
        expect(find.text('开发者模式已开启'), findsOneWidget);
        await dismissToasts(tester);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets('should_show_developer_tile_only_when_mode_enabled', (
      tester,
    ) async {
      await pumpPage(tester, const SettingPage(), size: const Size(900, 1600));
      expect(
        find.byKey(const ValueKey('developer_mode_settings_tile')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);

      await container.read(developerModeStoreProvider.notifier).enable();
      await tester.pumpAndSettle();

      final tileFinder = find.byKey(
        const ValueKey('developer_mode_settings_tile'),
      );
      expect(tileFinder, findsOneWidget);
      final tile = tester.widget<McListTile>(tileFinder);
      expect(tile.onTap, isNotNull);
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  group('概览页', () {
    testWidgets('should_auto_collect_local_snapshot_when_overview_opened', (
      tester,
    ) async {
      await prepareEnabled(collect: false);
      await pumpPage(tester, const DeveloperOverviewPage());
      await waitFor(
        tester,
        () =>
            container.read(developerDiagnosticsControllerProvider).snapshot !=
            null,
      );
      await tester.pumpAndSettle();
      expect(counters.prefsCollections, 1);
      expect(fakeReader.readCount, 0);
      expect(find.text('5/6 个来源可用'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('developer_source_storage.hive_boxes')),
        findsOneWidget,
      );
    });

    testWidgets('should_render_sections_sources_counts_and_filter_by_section', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(tester, const DeveloperOverviewPage());

      expect(
        find.byKey(const ValueKey('developer_available_sources')),
        findsOneWidget,
      );
      expect(find.text('5/6 个来源可用'), findsOneWidget);
      expect(find.text('2 个来源异常'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('developer_collected_time')),
        findsOneWidget,
      );
      for (final section in DeveloperSection.values) {
        expect(
          find.byKey(ValueKey('developer_section_${section.name}')),
          findsOneWidget,
        );
      }
      for (final sourceId in <String>[
        'storage.prefs',
        'storage.hive_boxes',
        'business.guest_courses',
        'session.credentials',
        'system.notifications',
        'logs.error_log',
      ]) {
        expect(
          find.byKey(ValueKey('developer_source_$sourceId')),
          findsOneWidget,
        );
      }

      await tapKey(tester, 'developer_section_business');
      expect(
        find.byKey(const ValueKey('developer_source_business.guest_courses')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('developer_source_storage.prefs')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('developer_source_session.credentials')),
        findsNothing,
      );

      await tapKey(tester, 'developer_section_business');
      expect(
        find.byKey(const ValueKey('developer_source_storage.prefs')),
        findsOneWidget,
      );
    });

    testWidgets('should_change_search_scope_when_filtering_on_a_small_screen', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperOverviewPage(),
        size: const Size(340, 740),
        themeMode: ThemeMode.dark,
        textScale: 1.5,
      );
      final field = find.byKey(const ValueKey('developer_search_field'));
      final hit = find.byKey(
        const ValueKey('developer_search_hit_storage.prefs_profile'),
      );
      await tester.enterText(field, '合成用户');
      await tester.pumpAndSettle();
      expect(hit, findsOneWidget);
      await tapKey(tester, 'developer_section_logs');
      expect(hit, findsNothing);
      await tapKey(tester, 'developer_section_all');
      expect(hit, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('should_search_redacted_values_and_hide_secrets', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(tester, const DeveloperOverviewPage());
      final searchField = find.byKey(const ValueKey('developer_search_field'));

      await tester.enterText(searchField, '合成用户');
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('developer_search_hit_storage.prefs_profile'),
        ),
        findsOneWidget,
      );

      await tester.enterText(searchField, 'user_data');
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('developer_search_hit_storage.prefs_profile'),
        ),
        findsOneWidget,
      );

      for (final secret in <String>[
        'S-WIDGET',
        'widget-cookie',
        '合成教师',
        'synthetic-secret-pw',
        'visible-secret',
      ]) {
        await tester.enterText(searchField, secret);
        await tester.pumpAndSettle();
        expect(find.text('没有匹配的数据'), findsOneWidget, reason: secret);
        expect(
          find.byKey(
            const ValueKey('developer_search_hit_storage.prefs_profile'),
          ),
          findsNothing,
          reason: secret,
        );
      }

      await tester.enterText(searchField, '');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('developer_source_storage.prefs')),
        findsOneWidget,
      );
    });

    testWidgets(
      'should_show_appbar_search_action_when_scrolled_past_search_field',
      (tester) async {
        await prepareEnabled();
        await pumpPage(
          tester,
          const DeveloperOverviewPage(),
          size: const Size(390, 640),
        );

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
        expect(scaffold.extendBodyBehindAppBar, isTrue);
        expect(
          find.byKey(const ValueKey('developer_appbar_search_button')),
          findsNothing,
        );

        final scrollable = find.byType(SingleChildScrollView).first;
        await tester.drag(scrollable, const Offset(0, -450));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('developer_appbar_search_button')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('developer_appbar_search_button')),
        );
        await tester.pumpAndSettle();

        final appBarSearchField = find.byKey(
          const ValueKey('developer_appbar_search_field'),
        );
        expect(appBarSearchField, findsOneWidget);

        await tester.enterText(appBarSearchField, '合成用户');
        await tester.pumpAndSettle();
        expect(
          find.byKey(
            const ValueKey('developer_search_hit_storage.prefs_profile'),
          ),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('developer_appbar_search_cancel')),
        );
        await tester.pumpAndSettle();
        expect(appBarSearchField, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('should_paginate_overview_search_hits_and_reset_on_query', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(tester, const DeveloperOverviewPage());
      final searchField = find.byKey(const ValueKey('developer_search_field'));

      await tester.enterText(searchField, 'Item');
      await tester.pumpAndSettle();
      expect(find.text('显示 20/56'), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey('developer_search_hit_storage.hive_boxes_item_21'),
        ),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('developer_search_load_more_button')),
        findsOneWidget,
      );

      await tapKey(tester, 'developer_search_load_more_button');
      expect(find.text('显示 40/56'), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey('developer_search_hit_storage.hive_boxes_item_21'),
        ),
        findsOneWidget,
      );

      await tapKey(tester, 'developer_search_load_more_button');
      expect(find.text('显示 56/56'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('developer_search_load_more_button')),
        findsNothing,
      );

      await tester.enterText(searchField, 'Item 5');
      await tester.pumpAndSettle();
      expect(find.text('显示 7/7'), findsOneWidget);
    });

    testWidgets('should_reuse_search_service_provider_across_pages', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(tester, const DeveloperOverviewPage());
      final snapshot = container
          .read(developerDiagnosticsControllerProvider)
          .snapshot!;
      final overviewField = find.byKey(
        const ValueKey('developer_search_field'),
      );
      await tester.enterText(overviewField, 'Item');
      await tester.pumpAndSettle();
      expect(searchService.calls, greaterThan(0));
      expect(searchService.snapshots, everyElement(same(snapshot)));

      final callsBeforeSource = searchService.calls;
      await pumpPage(
        tester,
        const DeveloperSourcePage(sourceId: 'storage.hive_boxes'),
      );
      final sourceField = find.byKey(
        const ValueKey('developer_source_search_field'),
      );
      await tester.enterText(sourceField, 'special-value-777');
      await tester.pumpAndSettle();
      expect(searchService.calls, greaterThan(callsBeforeSource));
      expect(searchService.snapshots.last, same(snapshot));
      expect(find.text('显示 1/1'), findsOneWidget);
    });

    testWidgets('should_refresh_and_export_redacted_snapshot_without_secrets', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(tester, const DeveloperOverviewPage());
      expect(counters.prefsCollections, 1);

      await tapKey(tester, 'developer_refresh_button');
      await waitFor(tester, () => counters.prefsCollections == 2);
      await tester.pumpAndSettle();
      expect(fakeReader.readCount, 0);

      await tapKey(tester, 'developer_export_button', settle: false);
      await waitFor(
        tester,
        () =>
            container
                .read(developerDiagnosticsControllerProvider)
                .lastExportPath !=
            null,
      );
      await tester.pump();
      final exportPath = container
          .read(developerDiagnosticsControllerProvider)
          .lastExportPath!;
      expect(exportPath, startsWith(tempDir.path));
      expect(exportPath, contains(DeveloperExportService.managedDirectoryName));
      final exportFile = File(exportPath);
      expect(exportFile.existsSync(), isTrue);
      final content = exportFile.readAsStringSync();
      for (final secret in <String>[
        'S-WIDGET',
        'widget-cookie',
        '合成教师',
        'synthetic-secret-pw',
        'visible-secret',
      ]) {
        expect(content.contains(secret), isFalse, reason: secret);
      }
      expect(content, contains('••••••'));
      expect(content, contains('[credential]'));
      expect(content, contains('[hidden]'));
      final decoded = jsonDecode(content) as Map<String, dynamic>;
      expect(decoded['schemaVersion'], 1);
      expect((decoded['app'] as Map)['name'], '光序测试');
      final sources = decoded['sources'] as List<dynamic>;
      expect(sources, hasLength(6));
      final prefsSource = sources.cast<Map<String, dynamic>>().firstWhere(
        (item) => item['id'] == 'storage.prefs',
      );
      final prefEntries = (prefsSource['entries'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(
        prefEntries.any((entry) => entry['key'] == PrefsKeys.DEVELOPER_MODE),
        isFalse,
      );
      expect(prefEntries, hasLength(8));
      expect(
        prefEntries.map((entry) => entry['id']),
        containsAll(<String>[
          'profile',
          'profile_alt',
          'note',
          'strict_entry',
          'empty_entry',
          'large_entry',
          '/Program/list',
          'GET:/Bus/today',
        ]),
      );
      expect((decoded['truncation'] as Map)['truncated'], isTrue);
      expect(find.textContaining('已导出到'), findsOneWidget);
      await dismissToasts(tester);
      expect(fakeReader.readCount, 0);
    });

    testWidgets('should_clear_snapshot_and_exports_when_session_changes', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperEntryPage(sourceId: 'storage.prefs', entryId: 'profile'),
      );
      await tapKey(tester, 'developer_reveal_/studentId');
      expect(treeValue(tester, '/studentId'), 'S-WIDGET');

      final exportResult = await tester.runAsync(
        () => container
            .read(developerDiagnosticsControllerProvider.notifier)
            .exportSnapshot(),
      );
      final exportPath = exportResult!.filePath;
      expect(File(exportPath).existsSync(), isTrue);

      AuthSessionGuard.notifyIdentityChanged();
      await tester.pump();
      await waitFor(
        tester,
        () =>
            !File(exportPath).existsSync() &&
            container.read(developerDiagnosticsControllerProvider).snapshot ==
                null,
      );
      await tester.pumpAndSettle();
      expect(
        container.read(developerDiagnosticsControllerProvider).snapshot,
        isNull,
      );
      expect(container.read(developerRevealVaultProvider).isEmpty, isTrue);
      expect(find.text('尚未采集数据，点击刷新开始只读采集'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('developer_tree_value_/studentId')),
        findsNothing,
      );
    });
  });

  group('来源页', () {
    testWidgets('should_paginate_search_and_show_descriptor_information', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperSourcePage(sourceId: 'storage.hive_boxes'),
      );
      expect(find.text('Hive Box 元数据'), findsOneWidget);
      expect(find.textContaining('状态: 读取成功'), findsOneWidget);
      expect(find.textContaining('synthetic_hive'), findsOneWidget);
      expect(find.textContaining('synthetic read only'), findsOneWidget);
      expect(find.text('显示 50/56'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('developer_entry_needle_item')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('developer_entry_item_50')),
        findsNothing,
      );

      await tapKey(tester, 'developer_load_more_button');
      expect(find.text('显示 56/56'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('developer_entry_item_55')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('developer_load_more_button')),
        findsNothing,
      );

      final searchField = find.byKey(
        const ValueKey('developer_source_search_field'),
      );
      await tester.enterText(searchField, 'special-value-777');
      await tester.pumpAndSettle();
      expect(find.text('显示 1/1'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('developer_entry_needle_item')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('developer_entry_item_55')),
        findsNothing,
      );

      await tester.enterText(searchField, 'Needle');
      await tester.pumpAndSettle();
      expect(find.text('显示 1/1'), findsOneWidget);

      await tester.enterText(searchField, '不存在的关键词');
      await tester.pumpAndSettle();
      expect(find.text('没有可展示的条目'), findsOneWidget);
      expect(find.text('暂无数据'), findsOneWidget);
    });

    testWidgets('should_show_empty_failed_and_unknown_source_states', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperSourcePage(sourceId: 'business.guest_courses'),
      );
      expect(find.text('游客课程'), findsOneWidget);
      expect(find.text('没有可展示的条目'), findsOneWidget);
      expect(find.text('暂无数据'), findsOneWidget);
      expect(find.textContaining('状态: 合法空值'), findsOneWidget);

      await pumpPage(
        tester,
        const DeveloperSourcePage(sourceId: 'system.notifications'),
      );
      expect(find.text('读取失败'), findsWidgets);
      expect(find.text('Read failed: StateError'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('developer_source_refresh_button')),
        findsOneWidget,
      );

      await pumpPage(
        tester,
        const DeveloperSourcePage(sourceId: 'missing.source'),
      );
      expect(find.text('来源详情'), findsOneWidget);
      expect(find.text('missing.source'), findsOneWidget);
      expect(find.text('没有可展示的条目'), findsOneWidget);
    });

    testWidgets('should_select_entry_in_secondary_pane_on_wide_layout', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperSourcePage(sourceId: 'storage.prefs'),
        size: const Size(1400, 1200),
      );
      expect(find.byType(McTwoPane), findsOneWidget);
      expect(find.text('选择条目查看详情'), findsOneWidget);
      final listScrollFinder = find.byKey(
        const ValueKey('developer_source_list_scroll'),
      );
      final detailScrollFinder = find.byKey(
        const ValueKey('developer_detail_scroll'),
      );
      expect(listScrollFinder, findsOneWidget);
      expect(detailScrollFinder, findsOneWidget);
      final listScrollable = tester.state<ScrollableState>(
        find
            .descendant(of: listScrollFinder, matching: find.byType(Scrollable))
            .first,
      );
      final detailScrollable = tester.state<ScrollableState>(
        find
            .descendant(
              of: detailScrollFinder,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(identical(listScrollable, detailScrollable), isFalse);

      await tapKey(tester, 'developer_entry_profile');
      expect(
        find.byKey(const ValueKey('storage.prefs_profile')),
        findsOneWidget,
      );
      expect(find.byType(DeveloperEntryDetailView), findsOneWidget);
      expect(treeValue(tester, '/studentId'), '••••••');
      expect(treeValue(tester, '/cookie'), '[credential]');
    });

    testWidgets('should_clamp_wide_layout_height_on_extremely_small_height', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperSourcePage(sourceId: 'storage.prefs'),
        size: const Size(1400, 60),
      );
      expect(find.byType(McTwoPane), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(McTwoPane)).height, 0);
    });

    testWidgets('should_keep_vault_across_wide_entry_switch_and_return', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperSourcePage(sourceId: 'storage.prefs'),
        size: const Size(1400, 1200),
      );
      await tapKey(tester, 'developer_entry_profile');
      expect(
        find.byKey(const ValueKey('storage.prefs_profile')),
        findsOneWidget,
      );
      await tapKey(tester, 'developer_reveal_/studentId');
      expect(treeValue(tester, '/studentId'), 'S-WIDGET');

      await tapKey(tester, 'developer_entry_profile_alt');
      expect(
        find.byKey(const ValueKey('storage.prefs_profile_alt')),
        findsOneWidget,
      );
      expect(treeValue(tester, '/studentId'), '••••••');
      await tapKey(tester, 'developer_reveal_/studentId');
      expect(treeValue(tester, '/studentId'), 'S-WIDGET-SECOND');

      await tapKey(tester, 'developer_entry_note');
      await tapKey(tester, 'developer_entry_profile');
      await tapKey(tester, 'developer_reveal_/studentId');
      expect(treeValue(tester, '/studentId'), 'S-WIDGET');
    });

    testWidgets(
      'should_disable_source_refresh_while_collecting_and_ignore_reentry',
      (tester) async {
        final gate = Completer<void>();
        var collections = 0;
        container.dispose();
        container = ProviderContainer(
          overrides: [
            developerDataSourceRegistryProvider.overrideWithValue(
              <DeveloperDataSource>[
                DeveloperFunctionSource(
                  descriptor: const DeveloperSourceDescriptor(
                    id: 'synthetic.slow',
                    section: DeveloperSection.storage,
                    titleKey: 'developerSourcePrefs',
                    location: 'synthetic slow source',
                    readApi: 'synthetic',
                    sensitivity: DeveloperSensitivity.public,
                  ),
                  handler: (_) async {
                    collections++;
                    await gate.future;
                    return const DeveloperRawSourceResult(
                      status: DeveloperReadStatus.success,
                      entries: <DeveloperRawEntry>[
                        DeveloperRawEntry(
                          id: 'entry',
                          name: 'Entry',
                          key: 'entry',
                          rawValue: 'synthetic value',
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
            developerSearchServiceProvider.overrideWithValue(searchService),
          ],
        );
        await container.read(developerModeStoreProvider.notifier).enable();
        await pumpPage(
          tester,
          const DeveloperSourcePage(sourceId: 'synthetic.slow'),
          settle: false,
        );
        await tester.pump();
        await waitFor(
          tester,
          () => container
              .read(developerDiagnosticsControllerProvider)
              .isCollecting,
        );
        expect(collections, 1);
        final refreshFinder = find.byKey(
          const ValueKey('developer_source_refresh_button'),
        );
        expect(refreshFinder, findsOneWidget);
        expect(tester.widget<McButton>(refreshFinder).onPressed, isNull);

        await container
            .read(developerDiagnosticsControllerProvider.notifier)
            .refresh();
        expect(collections, 1);
        await tester.tap(refreshFinder, warnIfMissed: false);
        await tester.pump();
        expect(collections, 1);

        gate.complete();
        await waitFor(
          tester,
          () => !container
              .read(developerDiagnosticsControllerProvider)
              .isCollecting,
        );
        await tester.pumpAndSettle();
        expect(collections, 1);
        expect(tester.widget<McButton>(refreshFinder).onPressed, isNotNull);

        await tester.tap(refreshFinder);
        await waitFor(tester, () => collections == 2);
        await waitFor(
          tester,
          () => !container
              .read(developerDiagnosticsControllerProvider)
              .isCollecting,
        );
        await tester.pumpAndSettle();
        expect(collections, 2);
      },
    );
  });

  group('详情与临时查看', () {
    testWidgets('should_expand_nested_tree_switch_json_raw_and_copy_masked', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperEntryPage(sourceId: 'storage.prefs', entryId: 'profile'),
      );
      expect(treeValue(tester, '/studentId'), '••••••');
      expect(treeValue(tester, '/cookie'), '[credential]');
      expect(treeValue(tester, '/display'), '合成用户');
      expect(treeValue(tester, '/count'), '3');
      expect(
        find.byKey(const ValueKey('developer_reveal_/studentId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('developer_reveal_/cookie')),
        findsNothing,
      );

      await tapKey(tester, 'developer_tree_toggle_/nested');
      expect(treeValue(tester, '/nested/teacher'), '••••••');
      expect(
        find.byKey(const ValueKey('developer_reveal_/nested/teacher')),
        findsOneWidget,
      );

      await tapKey(tester, 'developer_copy_/studentId', settle: false);
      await tester.pumpAndSettle();
      expect(lastClipboardText(), '••••••');
      await dismissToasts(tester);

      await tester.tap(find.text('JSON'));
      await tester.pumpAndSettle();
      final jsonText = selectableTextUnder(
        tester,
        'developer_json_view_profile',
      );
      expect(jsonText, contains('••••••'));
      expect(jsonText, contains('[credential]'));
      for (final secret in <String>['S-WIDGET', 'widget-cookie', '合成教师']) {
        expect(jsonText.contains(secret), isFalse, reason: secret);
      }

      await tester.tap(find.text('原始值'));
      await tester.pumpAndSettle();
      final rawText = selectableTextUnder(tester, 'developer_raw_view_profile');
      expect(rawText, contains('••••••'));
      expect(rawText, contains('[credential]'));
      expect(rawText.contains('S-WIDGET'), isFalse);
      expect(rawText.contains('widget-cookie'), isFalse);

      await tester.tap(find.text('树形'));
      await tester.pumpAndSettle();
      expect(treeValue(tester, '/studentId'), '••••••');

      await tapKey(tester, 'developer_copy_entry_button', settle: false);
      await tester.pumpAndSettle();
      final copiedEntry = lastClipboardText();
      expect(copiedEntry, isNotNull);
      expect(copiedEntry, contains('••••••'));
      expect(copiedEntry, contains('[credential]'));
      expect(copiedEntry!.contains('S-WIDGET'), isFalse);
      expect(copiedEntry.contains('widget-cookie'), isFalse);
      expect(copiedEntry.contains('合成教师'), isFalse);
      await dismissToasts(tester);
    });

    testWidgets(
      'should_reveal_personal_field_temporarily_and_keep_copy_masked',
      (tester) async {
        await prepareEnabled();
        await pumpPage(
          tester,
          const DeveloperEntryPage(
            sourceId: 'storage.prefs',
            entryId: 'profile',
          ),
        );

        await tapKey(tester, 'developer_reveal_/studentId');
        expect(treeValue(tester, '/studentId'), 'S-WIDGET');
        expect(
          find.byKey(const ValueKey('developer_hide_reveal_button')),
          findsOneWidget,
        );

        await tapKey(tester, 'developer_copy_/studentId', settle: false);
        await tester.pumpAndSettle();
        expect(lastClipboardText(), '••••••');
        await dismissToasts(tester);
        expect(treeValue(tester, '/studentId'), 'S-WIDGET');

        await tapKey(tester, 'developer_hide_reveal_button');
        expect(treeValue(tester, '/studentId'), '••••••');
        expect(
          find.byKey(const ValueKey('developer_hide_reveal_button')),
          findsNothing,
        );
        expect(container.read(developerRevealVaultProvider).isEmpty, isFalse);
        expect(
          container
              .read(developerDiagnosticsControllerProvider.notifier)
              .revealPersonal('storage.prefs', 'profile', '/studentId'),
          'S-WIDGET',
        );
        await tapKey(tester, 'developer_reveal_/studentId');
        expect(treeValue(tester, '/studentId'), 'S-WIDGET');
      },
    );

    testWidgets('should_hide_single_inline_reveal_and_allow_reveal_again', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperEntryPage(sourceId: 'storage.prefs', entryId: 'profile'),
      );
      await tapKey(tester, 'developer_reveal_/studentId');
      expect(treeValue(tester, '/studentId'), 'S-WIDGET');
      await tapKey(tester, 'developer_tree_toggle_/nested');
      await tapKey(tester, 'developer_reveal_/nested/teacher');
      expect(treeValue(tester, '/nested/teacher'), '合成教师');

      await tapKey(tester, 'developer_reveal_/studentId');
      expect(treeValue(tester, '/studentId'), '••••••');
      expect(treeValue(tester, '/nested/teacher'), '合成教师');
      expect(container.read(developerRevealVaultProvider).isEmpty, isFalse);
      expect(
        container
            .read(developerDiagnosticsControllerProvider.notifier)
            .revealPersonal('storage.prefs', 'profile', '/studentId'),
        'S-WIDGET',
      );
      await tapKey(tester, 'developer_reveal_/nested/teacher');
      expect(treeValue(tester, '/nested/teacher'), '••••••');
      expect(
        find.byKey(const ValueKey('developer_hide_reveal_button')),
        findsNothing,
      );
      expect(
        container
            .read(developerDiagnosticsControllerProvider.notifier)
            .revealPersonal('storage.prefs', 'profile', '/studentId'),
        'S-WIDGET',
      );
      await tapKey(tester, 'developer_reveal_/studentId');
      expect(treeValue(tester, '/studentId'), 'S-WIDGET');
    });

    testWidgets('should_revoke_reveals_when_app_becomes_inactive_only', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperEntryPage(sourceId: 'storage.prefs', entryId: 'profile'),
      );
      await tapKey(tester, 'developer_reveal_/studentId');
      expect(treeValue(tester, '/studentId'), 'S-WIDGET');
      expect(container.read(developerRevealVaultProvider).isEmpty, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(treeValue(tester, '/studentId'), '••••••');
      expect(container.read(developerRevealVaultProvider).isEmpty, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await pumpPage(
        tester,
        const DeveloperEntryPage(
          sourceId: 'session.credentials',
          entryId: 'password',
        ),
      );
      await tapKey(tester, 'developer_reveal_credential_button');
      await tester.tap(find.widgetWithText(CupertinoButton, '临时查看'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('developer_credential_revealed')),
        findsOneWidget,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('developer_credential_revealed')),
        findsNothing,
      );
      expect(find.text('synthetic-secret-pw'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    });

    testWidgets(
      'should_revoke_reveal_on_pause_controller_epoch_and_keep_vault_on_dispose',
      (tester) async {
        await prepareEnabled();
        await pumpPage(
          tester,
          const DeveloperEntryPage(
            sourceId: 'storage.prefs',
            entryId: 'profile',
          ),
        );

        await tapKey(tester, 'developer_reveal_/studentId');
        expect(treeValue(tester, '/studentId'), 'S-WIDGET');
        await enterBackground(tester);
        expect(container.read(developerRevealVaultProvider).isEmpty, isTrue);
        await returnForeground(tester);
        expect(treeValue(tester, '/studentId'), '••••••');
        await tapKey(tester, 'developer_reveal_/studentId');
        await dismissToasts(tester);
        expect(treeValue(tester, '/studentId'), '••••••');

        await container
            .read(developerDiagnosticsControllerProvider.notifier)
            .refresh();
        await tester.pumpAndSettle();
        await tapKey(tester, 'developer_reveal_/studentId');
        expect(treeValue(tester, '/studentId'), 'S-WIDGET');
        container
            .read(developerDiagnosticsControllerProvider.notifier)
            .revokeReveals();
        await tester.pumpAndSettle();
        expect(treeValue(tester, '/studentId'), '••••••');
        expect(container.read(developerRevealVaultProvider).isEmpty, isTrue);

        await container
            .read(developerDiagnosticsControllerProvider.notifier)
            .refresh();
        await tester.pumpAndSettle();
        await tapKey(tester, 'developer_reveal_/studentId');
        expect(treeValue(tester, '/studentId'), 'S-WIDGET');
        await tester.pumpWidget(const MaterialApp(home: SizedBox()));
        await tester.pumpAndSettle();
        expect(container.read(developerRevealVaultProvider).isEmpty, isFalse);
        expect(
          container
              .read(developerDiagnosticsControllerProvider.notifier)
              .revealPersonal('storage.prefs', 'profile', '/studentId'),
          'S-WIDGET',
        );
        container
            .read(developerDiagnosticsControllerProvider.notifier)
            .revokeReveals();
        await tester.pumpAndSettle();
        expect(container.read(developerRevealVaultProvider).isEmpty, isTrue);
        expect(
          container
              .read(developerDiagnosticsControllerProvider.notifier)
              .revealPersonal('storage.prefs', 'profile', '/studentId'),
          isNull,
        );
      },
    );

    testWidgets(
      'should_keep_credential_metadata_only_and_reveal_after_confirm',
      (tester) async {
        await prepareEnabled();
        await pumpPage(
          tester,
          const DeveloperEntryPage(
            sourceId: 'session.credentials',
            entryId: 'password',
          ),
        );
        expect(find.text('仅显示配置状态与来源，不包含凭据原文'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('developer_reveal_credential_button')),
          findsOneWidget,
        );
        expect(find.text('synthetic-secret-pw'), findsNothing);
        expect(fakeReader.readCount, 0);

        await tapKey(tester, 'developer_reveal_credential_button');
        expect(find.text('查看凭据？'), findsOneWidget);
        await tester.tap(find.widgetWithText(CupertinoButton, '取消'));
        await tester.pumpAndSettle();
        expect(fakeReader.readCount, 0);
        expect(
          find.byKey(const ValueKey('developer_credential_revealed')),
          findsNothing,
        );
        expect(find.text('synthetic-secret-pw'), findsNothing);

        await tapKey(tester, 'developer_reveal_credential_button');
        await tester.tap(find.widgetWithText(CupertinoButton, '临时查看'));
        await tester.pumpAndSettle();
        expect(fakeReader.readCount, 1);
        expect(
          find.byKey(const ValueKey('developer_credential_revealed')),
          findsOneWidget,
        );
        expect(find.text('synthetic-secret-pw'), findsOneWidget);

        await tapKey(tester, 'developer_copy_entry_button', settle: false);
        await tester.pumpAndSettle();
        final copiedEntry = lastClipboardText();
        expect(copiedEntry, isNotNull);
        expect(copiedEntry!.contains('synthetic-secret-pw'), isFalse);
        expect(copiedEntry, contains('credentialId'));
        await dismissToasts(tester);

        final snapshot = container
            .read(developerDiagnosticsControllerProvider)
            .snapshot!;
        expect(
          const DeveloperSearchService().search(
            snapshot,
            query: 'synthetic-secret-pw',
          ),
          isEmpty,
        );
        final payload = container
            .read(developerExportServiceProvider)
            .buildExport(
              snapshot: snapshot,
              appInfo: const DeveloperAppInfo(
                appName: '光序测试',
                version: '1.0.0',
                buildNumber: '77',
                platform: 'test',
              ),
            );
        expect(jsonEncode(payload).contains('synthetic-secret-pw'), isFalse);

        await tapKey(tester, 'developer_hide_reveal_button');
        expect(
          find.byKey(const ValueKey('developer_credential_revealed')),
          findsNothing,
        );
        expect(find.text('synthetic-secret-pw'), findsNothing);
      },
    );

    testWidgets('should_revoke_credential_reveal_on_pause_and_show_failure', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperEntryPage(
          sourceId: 'session.credentials',
          entryId: 'password',
        ),
      );
      fakeReader.value = null;
      await tapKey(tester, 'developer_reveal_credential_button');
      await tester.tap(find.widgetWithText(CupertinoButton, '临时查看'));
      await tester.pumpAndSettle();
      expect(fakeReader.readCount, 1);
      expect(find.text('读取失败'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('developer_credential_revealed')),
        findsNothing,
      );
      await dismissToasts(tester);

      fakeReader.value = 'synthetic-secret-pw';
      await tapKey(tester, 'developer_reveal_credential_button');
      await tester.tap(find.widgetWithText(CupertinoButton, '临时查看'));
      await tester.pumpAndSettle();
      expect(find.text('synthetic-secret-pw'), findsOneWidget);
      await enterBackground(tester);
      await returnForeground(tester);
      expect(find.text('synthetic-secret-pw'), findsNothing);
      expect(
        find.byKey(const ValueKey('developer_credential_revealed')),
        findsNothing,
      );
    });

    testWidgets('should_render_hidden_truncated_empty_and_failed_entries', (
      tester,
    ) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperEntryPage(
          sourceId: 'storage.prefs',
          entryId: 'strict_entry',
        ),
      );
      expect(treeValue(tester, '/unknownField'), '[hidden]');
      await tapKey(tester, 'developer_copy_entry_button', settle: false);
      await tester.pumpAndSettle();
      expect(lastClipboardText(), isNotNull);
      expect(lastClipboardText(), contains('[hidden]'));
      expect(lastClipboardText()!.contains('visible-secret'), isFalse);
      await dismissToasts(tester);

      await pumpPage(
        tester,
        const DeveloperEntryPage(
          sourceId: 'storage.prefs',
          entryId: 'large_entry',
        ),
      );
      expect(find.textContaining('已截断'), findsWidgets);
      expect(find.textContaining('原始数量 250'), findsOneWidget);
      expect(find.text('Large Entry (200)'), findsOneWidget);
      await tester.tap(find.text('JSON'));
      await tester.pumpAndSettle();
      final jsonText = selectableTextUnder(
        tester,
        'developer_json_view_large_entry',
      );
      expect(jsonText, startsWith('['));
      expect(jsonText, contains('199'));

      await pumpPage(
        tester,
        const DeveloperEntryPage(
          sourceId: 'storage.prefs',
          entryId: 'empty_entry',
        ),
      );
      expect(find.textContaining('状态: 合法空值'), findsOneWidget);
      expect(find.text('暂无数据'), findsOneWidget);
      expect(find.text('没有可展示的条目'), findsOneWidget);

      await pumpPage(
        tester,
        const DeveloperEntryPage(
          sourceId: 'logs.error_log',
          entryId: 'failed_entry',
        ),
      );
      expect(find.textContaining('状态: 读取失败'), findsOneWidget);
      expect(
        find.textContaining('错误: Read failed: StateError'),
        findsOneWidget,
      );
      expect(treeValue(tester, ''), 'null');
    });

    testWidgets('should_show_empty_missing_entry_and_refresh', (tester) async {
      await prepareEnabled();
      await pumpPage(
        tester,
        const DeveloperEntryPage(
          sourceId: 'storage.prefs',
          entryId: 'missing_entry',
        ),
      );
      expect(find.text('没有可展示的条目'), findsOneWidget);
      expect(counters.prefsCollections, 1);

      await tapKey(tester, 'developer_entry_refresh_button');
      expect(counters.prefsCollections, 2);
      expect(find.text('没有可展示的条目'), findsOneWidget);
    });

    testWidgets(
      'should_render_dark_theme_large_text_and_semantics_without_errors',
      (tester) async {
        await prepareEnabled();
        await pumpPage(
          tester,
          const DeveloperEntryPage(
            sourceId: 'storage.prefs',
            entryId: 'profile',
          ),
          size: const Size(390, 844),
          themeMode: ThemeMode.dark,
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Profile JSON'), findsOneWidget);
        final semantics = tester.ensureSemantics();
        await tester.pump();
        expect(find.bySemanticsLabel('临时查看'), findsWidgets);
        expect(find.bySemanticsLabel('复制字段'), findsWidgets);
        expect(find.bySemanticsLabel('点击展开'), findsWidgets);
        semantics.dispose();
        expect(tester.takeException(), isNull);

        await pumpPage(
          tester,
          const DeveloperSourcePage(sourceId: 'storage.prefs'),
          size: const Size(390, 844),
          themeMode: ThemeMode.dark,
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('偏好设置'), findsOneWidget);

        await pumpPage(
          tester,
          const DeveloperOverviewPage(),
          size: const Size(390, 844),
          themeMode: ThemeMode.dark,
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('5/6 个来源可用'), findsOneWidget);
      },
    );
  });

  group('路由与关闭保护', () {
    setUp(() {
      AppRouter.go(AppRoutes.home);
    });

    testWidgets('should_redirect_direct_developer_routes_when_disabled', (
      tester,
    ) async {
      AppRouter.go(AppRoutes.developerSourcePath('storage.prefs'));
      await pumpRouterApp(tester);
      expect(AppRouter.currentLocation, AppRoutes.about);
      expect(find.byType(SettingPage), findsOneWidget);
      expect(find.byType(DeveloperOverviewPage), findsNothing);
      expect(find.byType(DeveloperSourcePage), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('should_navigate_nested_routes_and_exit_when_mode_disabled', (
      tester,
    ) async {
      await prepareEnabled();
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      AppRouter.go(AppRoutes.developer);
      await pumpRouterApp(tester);
      expect(find.byType(DeveloperOverviewPage), findsOneWidget);
      await waitFor(
        tester,
        () =>
            container.read(developerDiagnosticsControllerProvider).snapshot !=
            null,
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'developer_source_storage.prefs');
      expect(
        AppRouter.router.state.uri.path,
        AppRoutes.developerSourcePath('storage.prefs'),
      );
      expect(find.byType(DeveloperSourcePage), findsOneWidget);

      await tapKey(tester, 'developer_entry_profile');
      expect(
        AppRouter.router.state.uri.toString(),
        AppRoutes.developerEntryPath('storage.prefs', 'profile'),
      );
      expect(find.byType(DeveloperEntryPage), findsOneWidget);
      expect(treeValue(tester, '/studentId'), '••••••');

      await container.read(developerModeStoreProvider.notifier).disable();
      await tester.pump();
      await waitFor(tester, () => AppRouter.currentLocation == AppRoutes.about);
      await tester.pumpAndSettle();
      expect(find.byType(SettingPage), findsOneWidget);
      expect(find.byType(DeveloperEntryPage), findsNothing);
      expect(
        container.read(developerDiagnosticsControllerProvider).snapshot,
        isNull,
      );
      expect(container.read(developerRevealVaultProvider).isEmpty, isTrue);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('should_route_to_entries_whose_ids_contain_path_separators', (
      tester,
    ) async {
      await prepareEnabled();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      AppRouter.go(AppRoutes.developerSourcePath('storage.prefs'));
      await pumpRouterApp(tester);
      await waitFor(
        tester,
        () =>
            container.read(developerDiagnosticsControllerProvider).snapshot !=
            null,
      );
      await tester.pumpAndSettle();
      expect(find.byType(DeveloperSourcePage), findsOneWidget);

      for (final id in <String>['/Program/list', 'GET:/Bus/today']) {
        await tapKey(tester, 'developer_entry_$id');
        expect(
          AppRouter.router.state.uri.toString(),
          AppRoutes.developerEntryPath('storage.prefs', id),
        );
        expect(find.byType(DeveloperEntryPage), findsOneWidget);
        final page = tester.widget<DeveloperEntryPage>(
          find.byType(DeveloperEntryPage),
        );
        expect(page.entryId, id);
        final routeUri = AppRouter.router.state.uri;
        expect(routeUri.queryParameters['entryId'], id);
        expect(
          routeUri.path,
          '${AppRoutes.developerSourcePath('storage.prefs')}/Entry',
        );
        expect(routeUri.path, isNot(contains('Program')));
        expect(routeUri.path, isNot(contains('Bus')));
        expect(
          routeUri.toString(),
          contains('entryId=${Uri.encodeQueryComponent(id)}'),
        );
        expect(find.text(id), findsNothing);
        AppRouter.pop();
        await tester.pumpAndSettle();
        expect(find.byType(DeveloperSourcePage), findsOneWidget);
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('should_confirm_close_clean_files_and_disable_mode', (
      tester,
    ) async {
      await prepareEnabled();
      final managed = Directory(
        '${tempDir.path}/${DeveloperExportService.managedDirectoryName}',
      );
      await tester.runAsync(() async {
        await managed.create(recursive: true);
        await File('${managed.path}/old_export.json').writeAsString('old');
      });
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      AppRouter.go(AppRoutes.developer);
      await pumpRouterApp(tester);
      expect(find.byType(DeveloperOverviewPage), findsOneWidget);

      await tapKey(tester, 'developer_close_button');
      expect(find.text('关闭开发者模式？'), findsOneWidget);
      await tester.tap(find.widgetWithText(CupertinoButton, '关闭开发者模式').last);
      await tester.pump();
      await waitFor(tester, () => AppRouter.currentLocation == AppRoutes.about);
      await tester.pumpAndSettle();
      expect(readDeveloperModeEnabled(), isFalse);
      expect(container.read(developerModeStoreProvider).enabled, isFalse);
      expect(
        container.read(developerDiagnosticsControllerProvider).snapshot,
        isNull,
      );
      expect(container.read(developerRevealVaultProvider).isEmpty, isTrue);
      expect(find.byType(SettingPage), findsOneWidget);
      expect(find.byType(DeveloperOverviewPage), findsNothing);
      await waitFor(
        tester,
        () => managed.existsSync() && managed.listSync().isEmpty,
      );
      expect(managed.listSync(), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}
