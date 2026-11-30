import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hive/hive.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 从测试目录通过应用的包入口加载，保持现有依赖图中的类型身份一致。
import 'package:ios_club_app/main.dart' as app;

void main() {
  // 此绑定已注册集成测试使用的 Driver 扩展，勿重复启用 legacy 扩展。
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('should_persist_native_data_when_running_on_ohos', (
    WidgetTester tester,
  ) async {
    expect(Platform.operatingSystem, 'ohos');
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final String probe =
        'ohos_integration_${DateTime.now().microsecondsSinceEpoch}';
    const String value = '鸿蒙持久化验证';
    final Directory directory = await getApplicationDocumentsDirectory();
    Hive.init(directory.path);
    final File file = File('${directory.path}/$probe.txt');
    const FlutterSecureStorage secureStorage = FlutterSecureStorage();

    // 只清理本次运行生成的测试键、文件与 Box，保留已有账号和课表。
    addTearDown(() async {
      await prefs.remove(probe);
      await secureStorage.delete(key: probe);
      if (await file.exists()) {
        await file.delete();
      }
      if (Hive.isBoxOpen(probe)) {
        await Hive.box<String>(probe).close();
      }
      await Hive.deleteBoxFromDisk(probe);
    });

    expect(await prefs.setString(probe, value), isTrue);
    await prefs.reload();
    expect(prefs.getString(probe), value);

    await file.writeAsString(value, flush: true);
    expect(await file.readAsString(), value);

    final Box<String> box = await Hive.openBox<String>(probe);
    await box.put('value', value);
    await box.close();
    final Box<String> reopened = await Hive.openBox<String>(probe);
    expect(reopened.get('value'), value);

    await secureStorage.write(key: probe, value: value);
    expect(await secureStorage.read(key: probe), value);
    await secureStorage.delete(key: probe);
    expect(await secureStorage.read(key: probe), isNull);

    final PackageInfo info = await PackageInfo.fromPlatform();
    expect(info.packageName, 'com.example.ios_club_app');
    expect(info.version, isNotEmpty);
    expect(info.buildNumber, isNotEmpty);
  });

  testWidgets('should_navigate_main_tabs_when_app_starts_on_ohos', (
    WidgetTester tester,
  ) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final int? previousPage = prefs.getInt('page_data');
    addTearDown(() async {
      if (previousPage == null) {
        await prefs.remove('page_data');
      } else {
        await prefs.setInt('page_data', previousPage);
      }
    });

    await app.main();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('main_navigation_0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('home_page')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('main_navigation_3')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('profile_page')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('main_navigation_0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('home_page')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
