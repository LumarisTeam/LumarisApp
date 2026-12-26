import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/features/user_keys/user_key_logout_dialog.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final remove in [false, true]) {
    testWidgets(
      'should_return_selected_copy_cleanup_when_confirming_logout_$remove',
      (tester) async {
        UserKeyLogoutChoice? result;
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showUserKeyLogoutDialog(context);
                },
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<McCheckbox>(find.byType(McCheckbox)).value,
          isFalse,
        );
        if (remove) {
          await tester.tap(find.text('移除此账号在本机保存的密钥副本'));
          await tester.pump();
        }
        await tester.tap(find.text('退出登录').last);
        await tester.pumpAndSettle();
        expect(result?.removeCopies, remove);
      },
    );
  }
  testWidgets('should_not_logout_when_cancelled', (tester) async {
    UserKeyLogoutChoice? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showUserKeyLogoutDialog(context);
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
  testWidgets('should_hide_copy_cleanup_where_copies_are_never_saved', (
    tester,
  ) async {
    UserKeyLogoutChoice? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showUserKeyLogoutDialog(context);
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(McCheckbox), findsNothing);
    await tester.tap(find.text('退出登录').last);
    await tester.pumpAndSettle();
    expect(result?.removeCopies, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
