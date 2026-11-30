import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/utils/app_logger.dart';
import '../../../core/utils/platform_utils.dart';

/// 一条教务系统 Cookie。
class EduCookie {
  const EduCookie({
    required this.name,
    required this.value,
    required this.path,
  });

  final String name;
  final String value;
  final String path;
}

/// 从 WebView 原生 Cookie 存储读取教务会话。
///
/// - Android：`CookieManagerCompat.getCookieInfo`（原生通道），能拿到真实 Path；
/// - iOS / macOS：`WebViewCookieManager.getCookies`，`WebViewCookie.path` 真实；
/// - 其余平台：不支持 WebView 登录。
///
/// 只接受 `Path=/student` 或 `/student/...` 下的 `__pstsid__` + `SESSION`，
/// 两者缺一返回 null。Cookie 值不写日志。
class EduCookieService {
  const EduCookieService._();

  static const String _channelName = 'ios_club_app/edu_cookie';
  static const MethodChannel _channel = MethodChannel(_channelName);

  static const String _pstsidCookieName = '__pstsid__';
  static const String _sessionCookieName = 'SESSION';

  @visibleForTesting
  static bool? isAndroidForTest;

  @visibleForTesting
  static bool? isAppleForTest;

  @visibleForTesting
  static Future<bool> Function()? supportsOverrideForTest;

  @visibleForTesting
  static Future<List<EduCookie>> Function(String url)? readerForTest;

  @visibleForTesting
  static Future<void> Function()? clearOverrideForTest;

  static bool get _isAndroid => isAndroidForTest ?? PlatformUtils.isAndroid;

  static bool get _isApple =>
      isAppleForTest ?? (PlatformUtils.isIOS || PlatformUtils.isMacOS);

  static bool get _isSupportedPlatform => _isAndroid || _isApple;

  /// iOS / macOS 恒为 true；Android 需要系统 WebView 支持
  /// `WebViewFeature.GET_COOKIE_INFO`；其余平台 false。
  static Future<bool> supportsWebViewLogin() async {
    final override = supportsOverrideForTest;
    if (override != null) {
      return override();
    }
    if (_isApple) return true;
    if (!_isAndroid) return false;

    try {
      return await _channel
              .invokeMethod<bool>('isSupported')
              .timeout(const Duration(seconds: 3), onTimeout: () => false) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      AppLogger.debug('检查 Android Cookie 能力失败: $e');
      return false;
    }
  }

  /// 读取当前落地页的教务 Cookie。
  ///
  /// 调用方负责在页面跳转后做短暂重试（Cookie 可能还在写入）。
  static Future<String?> readEduCookie({required String currentUrl}) async {
    final reader = readerForTest;
    if (reader != null) {
      return buildEduCookie(await reader(currentUrl));
    }

    try {
      final List<EduCookie> cookies;
      if (_isAndroid) {
        cookies = await _readAndroidCookies(currentUrl);
      } else if (_isApple) {
        cookies = await _readAppleCookies(currentUrl);
      } else {
        return null;
      }
      return buildEduCookie(cookies);
    } on MissingPluginException {
      return null;
    } catch (e) {
      // 只记录异常类型/信息，绝不打印 Cookie 值。
      AppLogger.debug('读取 WebView Cookie 失败: $e');
      return null;
    }
  }

  /// 纯函数：按 Path 与名称过滤，两个 Cookie 都必须存在。
  ///
  /// 返回格式严格为 `name=value; name=value`，不带 Path/Domain/Expires。
  static String? buildEduCookie(Iterable<EduCookie> cookies) {
    EduCookie? pstsid;
    EduCookie? session;

    for (final cookie in cookies) {
      if (!_isStudentPath(cookie.path)) continue;
      if (cookie.name.isEmpty || cookie.value.isEmpty) continue;

      if (cookie.name == _pstsidCookieName) {
        pstsid ??= cookie;
      } else if (cookie.name == _sessionCookieName) {
        session ??= cookie;
      }
    }

    if (pstsid == null || session == null) return null;

    return '${pstsid.name}=${pstsid.value}; '
        '${session.name}=${session.value}';
  }

  /// 登出时清空 WebView Cookie（含 CASTGC），下次登录重新输入学校密码。
  static Future<void> clearAllCookies() async {
    final override = clearOverrideForTest;
    if (override != null) {
      await override();
      return;
    }
    if (!_isSupportedPlatform) return;

    try {
      await WebViewCookieManager().clearCookies();
    } catch (e) {
      AppLogger.debug('清除 WebView Cookie 失败: $e');
    }
  }

  static Future<List<EduCookie>> _readAndroidCookies(String url) async {
    final raw = await _channel
        .invokeMethod<List<dynamic>>('getCookies', <String, String>{'url': url})
        .timeout(const Duration(seconds: 5), onTimeout: () => null);
    if (raw == null) return const <EduCookie>[];

    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(
          (item) => EduCookie(
            name: item['name']?.toString() ?? '',
            value: item['value']?.toString() ?? '',
            path: item['path']?.toString() ?? '/',
          ),
        )
        .toList(growable: false);
  }

  static Future<List<EduCookie>> _readAppleCookies(String url) async {
    final cookies = await WebViewCookieManager().getCookies(
      domain: Uri.parse(url),
    );
    return cookies
        .map(
          (cookie) => EduCookie(
            name: cookie.name,
            value: cookie.value,
            path: cookie.path,
          ),
        )
        .toList(growable: false);
  }

  static bool _isStudentPath(String path) =>
      path == '/student' || path.startsWith('/student/');

  @visibleForTesting
  static void resetForTest() {
    isAndroidForTest = null;
    isAppleForTest = null;
    supportsOverrideForTest = null;
    readerForTest = null;
    clearOverrideForTest = null;
  }
}
