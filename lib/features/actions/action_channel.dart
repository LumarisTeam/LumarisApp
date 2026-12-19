import 'package:flutter/services.dart';

import '../../core/utils/app_logger.dart';

class ActionChannel {
  static const channel = MethodChannel('lumaris/actions');

  static Future<void> background() async {
    try {
      await channel.invokeMethod<bool>('background');
    } on PlatformException catch (error) {
      AppLogger.warning('快捷入口返回失败: $error');
    }
  }

  static Future<Map<String, String>?> initialPayment() async {
    try {
      return await channel.invokeMapMethod<String, String>('initialPayment');
    } on PlatformException catch (error) {
      AppLogger.warning('读取支付码入口失败: $error');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> request(String operation, String id, String title) async {
    try {
      return await channel.invokeMethod<bool>(operation, {
            'id': id,
            'title': title,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
