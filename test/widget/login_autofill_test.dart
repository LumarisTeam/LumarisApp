import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/ui/pages/login_page/login_page.dart';

class _LocalSchools extends SchoolListNotifier {
  @override
  Future<List<School>> build() async => School.fallbackList;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PrefsService.init();
  });

  testWidgets(
    'should group student ID and password for autofill when on iOS or Android',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [schoolListProvider.overrideWith(_LocalSchools.new)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: McThemeData.materialTheme(McColors.light),
            home: const LoginPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final group = find.byType(AutofillGroup);
      expect(
        tester.widget<AutofillGroup>(group).onDisposeAction,
        AutofillContextAction.cancel,
      );
      final configurations = tester
          .state<AutofillGroupState>(group)
          .autofillClients
          .map((client) => client.textInputConfiguration)
          .toList();
      expect(configurations, hasLength(2));
      expect(configurations.first.autofillConfiguration.autofillHints, [
        AutofillHints.username,
      ]);
      expect(configurations.last.autofillConfiguration.autofillHints, [
        AutofillHints.password,
      ]);
      expect(configurations.last.obscureText, isTrue);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );
}
