import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ios_club_app/features/system/widget_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), null);
  });

  for (final TargetPlatform platform in TargetPlatform.values.where(
    (TargetPlatform platform) =>
        platform != TargetPlatform.android && platform != TargetPlatform.iOS,
  )) {
    test(
      'should_skip_native_widgets_when_running_on_${platform.name}',
      () async {
        debugDefaultTargetPlatformOverride = platform;
        int nativeCalls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('home_widget'), (
              MethodCall call,
            ) async {
              nativeCalls += 1;
              throw MissingPluginException('Widgets are unavailable');
            });

        await WidgetService.updateTodayCourses(const []);
        await WidgetService.updateTodayAndTomorrowCourses(const {});

        expect(nativeCalls, 0);
      },
    );
  }
}
