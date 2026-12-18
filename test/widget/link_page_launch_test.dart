import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/action_executor.dart';
import 'package:ios_club_app/features/actions/app_action.dart';
import 'package:ios_club_app/features/education/models/link_model.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/ui/pages/link_page/link_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final key in ['', 'duplicate']) {
    testWidgets('should_open_valid_url_when_action_is_unavailable_$key', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await PrefsService.init();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return true;
      });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [actionsProvider.overrideWithValue(<String, AppAction>{})],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ScoreBuilder(
                categoryList: CategoryModel(
                  key: 'category',
                  name: 'Tools',
                  icon: '',
                  index: 0,
                  links: [
                    LinkModel(
                      key: key,
                      name: 'Open tool',
                      url: 'https://example.org/tool',
                      index: 0,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open tool'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      debugDefaultTargetPlatformOverride = null;
      expect(
        calls.any(
          (call) =>
              call.method == 'launch' &&
              (call.arguments as Map)['url'] == 'https://example.org/tool',
        ),
        isTrue,
      );
    });
  }
}
