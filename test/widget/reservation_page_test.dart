import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/school_actions.dart';
import 'package:ios_club_app/features/education/models/link_model.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/ui/pages/link_page/reservation_page.dart';

void main() {
  testWidgets(
    'should_recreate_ios_view_on_retry_and_remove_it_when_logged_out',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        PrefsKeys.USER_DATA: '{"studentId":"A"}',
      });
      await PrefsService.init();
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        (_) async => null,
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      });
      const url = 'https://libspace.xauat.edu.cn/h5/';
      final action = schoolActions('XAUAT', const [
        CategoryModel(
          key: 'library',
          name: '图书馆',
          icon: '',
          index: 0,
          links: [LinkModel(key: 'seat', name: '图书馆座位预约', url: url, index: 0)],
        ),
      ]).single;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ReservationPage(action: action),
        ),
      );
      await tester.pumpAndSettle();
      final view = find.byType(UiKitView);
      Map<String, String> params() =>
          tester.widget<UiKitView>(view).creationParams as Map<String, String>;
      final first = params();
      expect(first['url'], url);
      await messenger.handlePlatformMessage(
        'ios_club_app/reservation/${first['id']}',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('failed'),
        ),
        null,
      );
      await tester.pumpAndSettle();
      expect(view, findsNothing);
      await tester.tap(find.byType(McButton));
      await tester.pumpAndSettle();
      expect(params()['id'], isNot(first['id']));
      AuthSessionGuard.invalidate();
      await tester.pumpAndSettle();
      expect(view, findsNothing);
      await tester.tap(find.byType(McButton));
      await tester.pumpAndSettle();
      expect(view, findsNothing);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );
}
