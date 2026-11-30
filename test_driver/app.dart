import 'package:flutter_driver/driver_extension.dart';

import 'package:ios_club_app/main.dart' as app;

// 供交互式 Flutter Driver 调试使用，不修改生产入口。
Future<void> main() async {
  enableFlutterDriverExtension();
  await app.main();
}
