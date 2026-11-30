import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/services/network_exception.dart';
import '../../../core/services/retry_policy.dart';
import '../models/edu_api_codes.dart';
import '../models/web_view_login_info.dart';

/// WebView 登录相关的两个公开接口。
///
/// 注意：这里刻意不复用 [EduHttpClient]。它的请求拦截器会把本地 `USER_DATA`
/// 里的旧 Cookie 覆盖到 `Cookie` / `xauat` 头上，并在 401 时尝试密码重登；
/// 而 `/login/webview/status` 校验的正是 WebView 刚刚产生的新 Cookie。
class WebViewLoginApi {
  const WebViewLoginApi._();

  static Dio? _clientForTest;

  /// 获取 WebView 应打开的学校统一身份认证地址。
  static Future<WebViewLoginInfo> getLoginUrl({required String baseUrl}) async {
    final response = await _get(
      _buildUrl(baseUrl, '/login/webview/url'),
      receiveTimeout: const Duration(seconds: 10),
    );
    final data = _requireDataMap(response);
    final info = WebViewLoginInfo.fromJson(data);
    if (!info.isValid) {
      throw NetworkException(
        '登录地址返回格式错误',
        response.statusCode,
        NetworkException.readApiCode(response.data),
      );
    }
    return info;
  }

  /// 用 WebView 读到的 Cookie 换回学号。
  static Future<String> validateCookie({
    required String baseUrl,
    required String cookie,
  }) async {
    if (cookie.trim().isEmpty) {
      throw NetworkException('缺少教务系统 cookie', 400, EduApiCodes.paramError);
    }

    final response = await _get(
      _buildUrl(baseUrl, '/login/webview/status'),
      receiveTimeout: const Duration(seconds: 40),
      headers: <String, String>{'xauat': cookie},
    );
    final data = _requireDataMap(response);
    final studentId = data['studentId']?.toString().trim() ?? '';
    if (studentId.isEmpty) {
      throw NetworkException(
        '登录返回数据不完整',
        response.statusCode,
        NetworkException.readApiCode(response.data),
      );
    }
    return studentId;
  }

  static Future<Response<dynamic>> _get(
    String url, {
    required Duration receiveTimeout,
    Map<String, String>? headers,
  }) async {
    final dio = _clientForTest ?? Dio();
    try {
      return await dio.get<dynamic>(
        url,
        options: Options(
          receiveTimeout: receiveTimeout,
          connectTimeout: const Duration(seconds: 10),
          headers: headers,
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (e) {
      // 只可能是连接/超时错误；4xx/5xx 已由 validateStatus 放行。
      DioErrorHandler.handleError(e);
    }
  }

  static String _buildUrl(String baseUrl, String path) {
    final normalized = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return '$normalized$path';
  }

  static Map<String, dynamic> _requireDataMap(Response<dynamic> response) {
    final body = _decodeBody(response.data);
    final apiCode = NetworkException.readApiCode(body);
    final isSuccess =
        apiCode == null || apiCode == EduApiCodes.success || apiCode == 200;

    if (response.statusCode != 200 || !isSuccess) {
      final message = body?['message']?.toString() ?? '';
      throw NetworkException(
        message.isNotEmpty ? message : '请求失败',
        response.statusCode,
        apiCode,
      );
    }

    final data = body?['data'];
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    throw NetworkException('登录返回数据格式错误', response.statusCode, apiCode);
  }

  static Map<String, dynamic>? _decodeBody(Object? body) {
    if (body is Map) {
      return Map<String, dynamic>.from(body);
    }
    if (body is String && body.isNotEmpty) {
      try {
        final decoded = jsonDecode(body);
        return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      } on FormatException {
        return null;
      }
    }
    return null;
  }

  @visibleForTesting
  static void setClientForTest(Dio? client) {
    _clientForTest = client;
  }

  @visibleForTesting
  static void resetForTest() {
    _clientForTest = null;
  }
}
