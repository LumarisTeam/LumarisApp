import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:dio/dio.dart';
import 'app_logger.dart';

/// 从本地文件路径加载图片字节
Future<Uint8List?> loadLocalImageBytes(String path) async {
  try {
    final File file = File(path);
    if (!file.existsSync()) return null;
    return await file.readAsBytes();
  } catch (e) {
    AppLogger.debug('loadLocalImageBytes error', error: e);
    return null;
  }
}

/// 从网络 URL 下载图片字节
Future<Uint8List?> loadNetworkImageBytes(String url) async {
  final Dio dio = Dio();
  try {
    final Response<List<int>> response = await dio.get<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );
    final List<int>? data = response.data;
    if (response.statusCode == 200 && data != null) {
      return data is Uint8List ? data : Uint8List.fromList(data);
    }
    return null;
  } catch (e) {
    AppLogger.debug('loadNetworkImageBytes error', error: e);
    return null;
  } finally {
    dio.close();
  }
}
