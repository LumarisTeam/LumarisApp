import 'dart:io';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ios_club_app/core/models/tile_configuration.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/action_executor.dart';
import 'package:ios_club_app/features/actions/app_action.dart';
import 'package:ios_club_app/features/education/models/payment_model.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/payment_store.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/school_store.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/tile_edit_notifier.dart';
import 'package:ios_club_app/state/tile_store_providers.dart';
import 'package:ios_club_app/ui/pages/payment_page/payment_page.dart';
import 'package:ios_club_app/ui/pages/setting_page/action_page.dart';
import 'package:ios_club_app/ui/pages/setting_page/setting_page.dart';

class _PaymentStore extends PaymentStore {
  @override
  PaymentState build() => super.build().copyWith(isLoading: false);

  void showState(PaymentState value) => state = value;
}

class _SchoolStore extends SchoolStore {
  @override
  SchoolStoreState build() => const SchoolStoreState();
}

Widget _app(ProviderContainer container, Widget home) =>
    UncontrolledProviderScope(
      container: container,
      child: RepaintBoundary(
        key: const ValueKey('settings-preview'),
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: McThemeData.materialTheme(McColors.light).copyWith(
            textTheme: McThemeData.materialTheme(McColors.light).textTheme
                .apply(fontFamily: _savePreviews ? 'SettingsPreview' : null),
          ),
          debugShowCheckedModeBanner: false,
          home: home,
        ),
      ),
    );

// flutter test --dart-define=SAVE_SETTING_PREVIEWS=true test/widget/payment_launch_settings_test.dart
const bool _savePreviews = bool.fromEnvironment('SAVE_SETTING_PREVIEWS');

void _configurePhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 852);
  addTearDown(tester.view.reset);
}

Future<void> _savePreview(WidgetTester tester, String name) async {
  if (!_savePreviews) return;
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject;
    if (paragraph is! RenderParagraph || paragraph.text is! TextSpan) continue;
    final span = paragraph.text as TextSpan;
    final family = span.style?.fontFamily ?? '';
    if (family.contains('Icons')) continue;
    paragraph.text = TextSpan(
      text: span.text,
      children: span.children,
      style: (span.style ?? const TextStyle()).copyWith(
        fontFamily: 'SettingsPreview',
      ),
    );
  }
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('settings-preview')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('build/design').create(recursive: true);
    await File(
      'build/design/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!_savePreviews) return;
    final font = File('/System/Library/Fonts/Hiragino Sans GB.ttc');
    if (await font.exists()) {
      final loader = FontLoader('SettingsPreview')
        ..addFont(Future.value(ByteData.sublistView(await font.readAsBytes())));
      await loader.load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(
          rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
        ))
        .load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    await PrefsService.instance.clear();
  });

  testWidgets('should_keep_cached_content_when_refreshing_payment', (
    tester,
  ) async {
    _configurePhone(tester);
    final container = ProviderContainer(
      overrides: [
        tileStoreAutoLoadProvider.overrideWithValue(false),
        paymentStoreProvider.overrideWith(_PaymentStore.new),
        schoolStoreProvider.overrideWith(_SchoolStore.new),
      ],
    );
    addTearDown(container.dispose);
    final store =
        container.read(paymentStoreProvider.notifier) as _PaymentStore;
    const cached = PaymentState(
      isLoading: true,
      hasData: true,
      totalRecharge: 28.5,
      records: [
        PaymentModel(
          turnoverType: '消费',
          datetimeStr: '2026-12-01 12:00',
          resume: '校园餐厅',
          amount: 12,
        ),
      ],
    );
    store.showState(cached);
    await tester.pumpWidget(_app(container, const PaymentPage()));
    await tester.pump();

    expect(find.text('正在同步饭卡余额'), findsOneWidget);
    expect(find.text('¥28.50'), findsOneWidget);
    expect(find.text('校园餐厅'), findsOneWidget);
    expect(find.text('支付码'), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byType(IconButton).last).onPressed,
      isNull,
    );
    await _savePreview(tester, 'payment-loading-inline');

    store.showState(cached.copyWith(isLoading: false));
    await tester.pumpAndSettle();
    expect(find.text('正在同步饭卡余额'), findsNothing);
    expect(find.text('校园餐厅'), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byType(IconButton).last).onPressed,
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final style in McGlassStyle.values) {
    testWidgets(
      'should_save_preferences_when_selecting_from_${style.name}_menus',
      (tester) async {
        _configurePhone(tester);
        McGlassTheme.debugLiquidSupportedOverride =
            style == McGlassStyle.liquid;
        addTearDown(() => McGlassTheme.debugLiquidSupportedOverride = null);
        PackageInfo.setMockInitialValues(
          appName: '光序',
          packageName: 'ios_club_app',
          version: '1.0.0',
          buildNumber: '1',
          buildSignature: '',
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);
        await tester.pumpWidget(_app(container, const SettingPage()));
        await tester.pumpAndSettle();

        Future<void> openMenu(String title) async {
          final row = find.text(title);
          await Scrollable.ensureVisible(tester.element(row), alignment: 0.3);
          await tester.pumpAndSettle();
          await tester.tap(row);
          await tester.pumpAndSettle();
          expect(find.byType(CupertinoActionSheet), findsNothing);
          expect(find.byIcon(CupertinoIcons.checkmark), findsOneWidget);
        }

        Future<void> select(String label) async {
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
          expect(find.byIcon(CupertinoIcons.checkmark), findsNothing);
          expect(find.text(label), findsOneWidget);
        }

        expect(
          find.byIcon(CupertinoIcons.chevron_up_chevron_down),
          findsNWidgets(4),
        );
        await openMenu('外观');
        await _savePreview(tester, 'settings-appearance-${style.name}-menu');
        await select('深色');
        expect(PrefsService.instance.getString(PrefsKeys.THEME_MODE), 'dark');

        await openMenu('主题色');
        await select('绿色');
        expect(PrefsService.instance.getString(PrefsKeys.THEME_COLOR), 'green');

        await openMenu('语言');
        await select('English');
        expect(PrefsService.instance.getString(PrefsKeys.LOCALE_CODE), 'en');

        const launchTitle = '打开应用的第一个页面';
        await openMenu(launchTitle);
        await _savePreview(tester, 'settings-launch-${style.name}-menu');
        await select('成绩页');
        expect(container.read(settingsStoreProvider).pageIndex, 2);
        expect(PrefsService.instance.getInt(PrefsKeys.PAGE_DATA), 2);

        await openMenu(launchTitle);
        await tester.tapAt(const Offset(8, 100));
        await tester.pumpAndSettle();
        expect(find.byIcon(CupertinoIcons.checkmark), findsNothing);
        expect(container.read(settingsStoreProvider).pageIndex, 2);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets('should_sync_payment_switch_when_home_action_is_toggled', (
    tester,
  ) async {
    _configurePhone(tester);
    final container = ProviderContainer(
      overrides: [
        schoolStoreProvider.overrideWith(_SchoolStore.new),
        actionsProvider.overrideWithValue({
          for (final action in builtInActions) action.id: action,
        }),
        paymentStudentIdReaderProvider.overrideWithValue(() async => 'student'),
        paymentPasswordReaderProvider.overrideWithValue(() async => null),
        paymentDataFetcherProvider.overrideWithValue(
          (_, _) async => const PaymentData([], 20),
        ),
      ],
    );
    addTearDown(container.dispose);
    final store = container.read(paymentStoreProvider.notifier);
    const settings = ActionPage(section: ActionSection.detail, id: 'payment');
    for (final visible in [false, true]) {
      await tester.pumpWidget(_app(container, settings));
      await tester.pumpAndSettle();
      expect(store.isShowTile, !visible);
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(McListTile, '添加到首页'),
          matching: find.byType(CupertinoSwitch),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(_app(container, const PaymentPage()));
      await tester.pumpAndSettle();
      final tileSwitch = find.byType(CupertinoSwitch).first;
      expect(tester.widget<CupertinoSwitch>(tileSwitch).value, visible);
      expect(find.text('进入磁贴直接展示支付码'), visible ? findsOneWidget : findsNothing);
      expect(store.isShowTile, visible);
    }
  });

  testWidgets('should_show_qr_shortcut_setting_when_payment_tile_is_enabled', (
    tester,
  ) async {
    _configurePhone(tester);
    final container = ProviderContainer(
      overrides: [
        tileStoreAutoLoadProvider.overrideWithValue(false),
        paymentStoreProvider.overrideWith(_PaymentStore.new),
        schoolStoreProvider.overrideWith(_SchoolStore.new),
        tileAdderProvider.overrideWithValue((_) async {}),
        tileRemoverProvider.overrideWithValue((_) async {}),
        tileConfigurationReaderProvider.overrideWithValue(
          () async => TileConfigurationList.defaultConfig(),
        ),
        tileConfigurationWriterProvider.overrideWithValue((_) async {}),
        availableTilesReaderProvider.overrideWithValue(() => const ['饭卡']),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(_app(container, const PaymentPage()));
    await tester.pumpAndSettle();
    expect(find.text('进入磁贴直接展示支付码'), findsNothing);

    final tileSwitch = find.byType(CupertinoSwitch).first;
    await tester.ensureVisible(tileSwitch);
    await tester.tap(tileSwitch);
    await tester.pumpAndSettle();
    expect(find.text('进入磁贴直接展示支付码'), findsOneWidget);

    final qrSwitch = find.byType(CupertinoSwitch).last;
    expect(tester.widget<CupertinoSwitch>(qrSwitch).value, isFalse);
    await tester.ensureVisible(qrSwitch);
    await tester.tap(qrSwitch);
    await tester.pumpAndSettle();
    expect(container.read(paymentStoreProvider).openQrCodeFromTile, isTrue);
    expect(
      PrefsService.instance.getBool(PrefsKeys.PAYMENT_TILE_OPEN_QR_CODE),
      isTrue,
    );
    await _savePreview(tester, 'payment-tile-settings');

    await tester.ensureVisible(tileSwitch);
    await tester.tap(tileSwitch);
    await tester.pumpAndSettle();
    expect(find.text('进入磁贴直接展示支付码'), findsNothing);

    // 隐藏后重新开启磁贴，保留用户选过的直达行为。
    await tester.tap(tileSwitch);
    await tester.pumpAndSettle();
    expect(
      tester.widget<CupertinoSwitch>(find.byType(CupertinoSwitch).last).value,
      isTrue,
    );

    container.invalidate(paymentStoreProvider);
    expect(container.read(paymentStoreProvider).openQrCodeFromTile, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
