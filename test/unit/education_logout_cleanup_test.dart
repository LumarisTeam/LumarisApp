import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/services/education_logout_service.dart';
import 'package:ios_club_app/features/system/widget_service.dart';
import 'package:ios_club_app/features/system/widget_settings_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PrefsService.init();
  });

  test(
    'should_remove_widget_data_through_native_channel_when_ios_logs_out',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      const MethodChannel settingsChannel = MethodChannel(
        WidgetSettingsService.channelName,
      );
      const MethodChannel homeWidgetChannel = MethodChannel('home_widget');
      final TestDefaultBinaryMessenger messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(settingsChannel, null);
        messenger.setMockMethodCallHandler(homeWidgetChannel, null);
      });

      final List<MethodCall> calls = [];
      messenger.setMockMethodCallHandler(settingsChannel, (
        MethodCall call,
      ) async {
        calls.add(call);
        return null;
      });
      messenger.setMockMethodCallHandler(homeWidgetChannel, (
        MethodCall call,
      ) async {
        calls.add(call);
        return true;
      });

      await WidgetService.clear();

      expect(calls.map((MethodCall call) => call.method), [
        'setAppGroupId',
        'removeWidgetData',
        'updateWidget',
      ]);
      expect(calls[1].arguments, {
        'appGroupId': WidgetService.iOSWidgetGroupId,
        'keys': [
          WidgetService.iOSScheduleSnapshotKey,
          'flutter.date',
          'flutter.courses',
          'flutter.tomorrow.courses',
          'flutter.tomorrow.tomorrowCourses',
          'flutter.tomorrow.date',
          'flutter.tomorrow.tomorrowDate',
        ],
      });
      expect(calls[2].arguments['ios'], 'ScheduleWidget');
    },
  );

  test('should clear account artifacts and keep tile layout', () async {
    final prefs = PrefsService.instance;

    await prefs.setString(PrefsKeys.CUSTOM_COURSE_DATA, '[]');
    await prefs.setString(PrefsKeys.GUEST_COURSE_DATA, '[]');
    await prefs.setString(PrefsKeys.ELECTRICITY_URL, 'https://example.com');
    await prefs.setString(
      PrefsKeys.ELECTRICITY_SUBSCRIPTION_EMAIL,
      'user@example.com',
    );
    await prefs.setString(PrefsKeys.PAYMENT_PASSWORD, '123456');
    await prefs.setString(PrefsKeys.COURSE_REMINDER_PLAN, '{}');
    await prefs.setString(PrefsKeys.LAST_REMIND_DATE, '2026-01-01');
    await prefs.setString(
      PrefsKeys.TILE_CONFIGURATIONS,
      '{"configurations":[]}',
    );

    await EducationLogoutService.clearAccountArtifacts();

    expect(prefs.getString(PrefsKeys.CUSTOM_COURSE_DATA), isNull);
    expect(prefs.getString(PrefsKeys.GUEST_COURSE_DATA), isNull);
    expect(prefs.getString(PrefsKeys.ELECTRICITY_URL), isNull);
    expect(prefs.getString(PrefsKeys.ELECTRICITY_SUBSCRIPTION_EMAIL), isNull);
    expect(prefs.getString(PrefsKeys.PAYMENT_PASSWORD), isNull);
    expect(prefs.getString(PrefsKeys.COURSE_REMINDER_PLAN), isNull);
    expect(prefs.getString(PrefsKeys.LAST_REMIND_DATE), isNull);

    // 磁贴布局按产品要求保留。
    expect(prefs.getString(PrefsKeys.TILE_CONFIGURATIONS), isNotNull);
  });
}
