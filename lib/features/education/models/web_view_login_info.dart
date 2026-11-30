/// `GET /v1/login/webview/url` 的返回数据。
class WebViewLoginInfo {
  const WebViewLoginInfo({
    required this.url,
    required this.serviceUrl,
    required this.cookieHost,
  });

  /// WebView 应直接打开的学校统一身份认证地址。
  final String url;

  /// CAS 登录成功后的回跳地址，用于调试与阶段判断。
  final String serviceUrl;

  /// 登录成功后读取 Cookie 的 host（通常是 `swjw.xauat.edu.cn`）。
  final String cookieHost;

  factory WebViewLoginInfo.fromJson(Map<String, dynamic> json) {
    return WebViewLoginInfo(
      url: json['url']?.toString() ?? '',
      serviceUrl: json['serviceUrl']?.toString() ?? '',
      cookieHost: json['cookieHost']?.toString() ?? '',
    );
  }

  bool get isValid =>
      url.startsWith('https://') && cookieHost.trim().isNotEmpty;
}

/// WebView 登录校验成功后返回给登录页的结果。
class WebViewLoginResult {
  const WebViewLoginResult({required this.studentId, required this.cookie});

  final String studentId;

  /// `__pstsid__=...; SESSION=...`
  final String cookie;
}
