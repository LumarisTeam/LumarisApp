import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/ui/pages/setting_page/liquid_glass_setting.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    McGlassTheme.debugLiquidSupportedOverride = true;
  });
  tearDown(() => McGlassTheme.debugLiquidSupportedOverride = null);

  testWidgets('should_switch_style_and_persist_when_toggled', (tester) async {
    late bool liquid;
    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            theme: McThemeData.materialTheme(McColors.light),
            builder: (context, child) => McGlassTheme(
              style: ref.watch(settingsStoreProvider).liquidGlass
                  ? McGlassStyle.liquid
                  : McGlassStyle.frosted,
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  liquid = McGlassTheme.isLiquid(context);
                  return const LiquidGlassSetting();
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('液态玻璃'), findsOneWidget);
    expect(liquid, isTrue);

    for (final expected in [false, true]) {
      await tester.tap(find.byType(McSwitch));
      await tester.pumpAndSettle();
      expect(liquid, expected);
      expect(PrefsService.instance.getBool(PrefsKeys.LIQUID_GLASS), expected);
    }
  });
}
