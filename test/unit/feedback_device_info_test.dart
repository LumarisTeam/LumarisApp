import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedback_sdk/feedback_sdk.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: '光序',
      packageName: 'com.example.iosClubApp',
      version: '1.2.3',
      buildNumber: '42',
      buildSignature: '',
    );
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/device_info'),
          null,
        );
  });

  // 用名称查找，让该测试也能在没有 ohos 枚举的标准 Flutter 上编译。
  final Iterable<TargetPlatform> unsupportedPlatforms = TargetPlatform.values
      .where(
        (TargetPlatform platform) =>
            platform.name == 'ohos' || platform == TargetPlatform.fuchsia,
      );

  for (final TargetPlatform platform in unsupportedPlatforms) {
    test(
      'should_keep_app_info_without_native_calls_when_${platform.name}',
      () async {
        debugDefaultTargetPlatformOverride = platform;
        int nativeCalls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('dev.fluttercommunity.plus/device_info'),
              (MethodCall call) async {
                nativeCalls += 1;
                throw MissingPluginException('Unsupported platform');
              },
            );

        final Map<String, dynamic> info = await DeviceInfoHelper().collect(
          page: '/feedback',
        );

        expect(info, <String, dynamic>{
          'app_version': '1.2.3',
          'app_build': '42',
          'platform': platform.name.toLowerCase(),
          'page': '/feedback',
        });
        expect(nativeCalls, 0);
      },
    );
  }
}
