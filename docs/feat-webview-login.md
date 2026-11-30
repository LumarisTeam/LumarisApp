# Flutter App WebView 登录对接指南

## 版本信息

| 版本 | 日期 | 更新内容 | 作者 |
|------|------|----------|------|
| 1.0 | 2026-11-30 | 初始创建 | XAUAT EduApi |

## 文档概述

本文面向 Flutter 客户端开发者，说明如何把学校的统一身份认证交给 **WebView** 完成：
用户在 WebView 里自行登录（密码、MFA、改密、扫码都在学校页面上完成），App 读取
`swjw.xauat.edu.cn` 的教务 cookie，交给 EduApi 校验并换回学号；之后所有业务接口继续带
同一个 cookie。

适用接口：

- `GET /v1/login/webview/url` —— 返回 WebView 应打开的登录地址；
- `GET /v1/login/webview/status` —— 校验 cookie 并反解学号。

> 仅支持**本科生**教务系统（`swjw.xauat.edu.cn`）。研究生系统（`gmis`）不支持。
> 服务端不保存 cookie、不写 Redis、不建立会话，只做一次校验。

## 目录

- [1. 流程总览](#1-流程总览)
- [2. 前置条件](#2-前置条件)
- [3. 接口契约](#3-接口契约)
  - [3.1 获取登录地址](#31-获取登录地址)
  - [3.2 校验 cookie](#32-校验-cookie)
- [4. Flutter 实现](#4-flutter-实现)
  - [4.1 数据模型与 API 客户端](#41-数据模型与-api-客户端)
  - [4.2 WebView 登录页](#42-webview-登录页)
  - [4.3 读取 cookie 的关键规则](#43-读取-cookie-的关键规则)
  - [4.4 保存与后续业务请求](#44-保存与后续业务请求)
- [5. 错误处理与会话失效](#5-错误处理与会话失效)
- [6. 安全与注意事项](#6-安全与注意事项)
- [7. 调试技巧](#7-调试技巧)
- [8. 接入检查清单](#8-接入检查清单)
- [9. 常见问题](#9-常见问题)

## 1. 流程总览

```text
App                         EduApi                          学校系统
 |  GET /v1/login/webview/url  |                               |
 |--------------------------->|                               |
 |<--- { url, serviceUrl,     |                               |
 |       cookieHost }         |                               |
 |                            |                               |
 |  WebView.load(url) ---------------------------------------->|
 |                            |       CAS 登录页 / MFA / 改密   |
 |                            |<------------------------------|
 |  用户完成登录，CAS 302 回 swjw，种下 __pstsid__ / SESSION     |
 |<-----------------------------------------------------------|
 |                            |                               |
 |  原生 cookie API 读取 /student 路径下的 cookie               |
 |  GET /v1/login/webview/status（xauat: cookie）              |
 |--------------------------->|-- GET swjw/student/... ------->|
 |<--- { studentId } ---------|                               |
 |                            |                               |
 |  保存 cookie + studentId    |                               |
 |  GET /v1/course?studentId=...（xauat: cookie）              |
 |--------------------------->|                               |
```

要点：

1. **登录动作完全发生在学校页面**，App 不接触密码，也不要把密码提交给 EduApi；
2. EduApi 只校验 cookie 并返回学号；
3. 后续业务请求继续用 `xauat` 头带同一个 cookie。

## 2. 前置条件

### 2.1 依赖

官方 `webview_flutter` **没有读取 cookie 的 API**，无法直接完成本流程。本示例使用
**`flutter_inappwebview`**（也可以自写平台通道，或换用其它暴露 `CookieManager` 的插件）。

```yaml
dependencies:
  flutter_inappwebview: ^6.0.0
  http: ^1.2.0
  flutter_secure_storage: ^9.0.0   # 建议：cookie 是登录凭据，别放 SharedPreferences
```

> `flutter_inappwebview` 不同大版本的 `CookieManager.getCookies` 参数类型有差异
> （v6 使用 `WebUri`，更早版本使用 `String`），升级时注意对应文档。

### 2.2 API 地址

```dart
const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://xauatapi.xauat.site',
);
```

本地联调：

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5216   # Android 模拟器
flutter run --dart-define=API_BASE_URL=http://localhost:5216  # iOS 模拟器
```

> Android 9+ 默认禁止明文 HTTP。本地用 `http://` 联调时，需要在 `AndroidManifest.xml`
> 开启 `android:usesCleartextTraffic="true"`（仅 debug 配置）；生产使用 HTTPS 不受影响。

## 3. 接口契约

### 3.1 获取登录地址

```http
GET /v1/login/webview/url
```

请求头：

| 头 | 必填 | 说明 |
|---|---|---|
| `x-loginMode` | 否 | 缺失 / `0` 表示本科生；`1` 会返回 400（本接口不支持研究生） |

响应：

```json
{
  "data": {
    "url": "https://authserver.xauat.edu.cn/authserver/login?service=https%3A%2F%2Fswjw.xauat.edu.cn%2Fstudent%2Fsso%2Flogin",
    "serviceUrl": "https://swjw.xauat.edu.cn/student/sso/login",
    "cookieHost": "swjw.xauat.edu.cn"
  },
  "code": 0,
  "message": "ok"
}
```

| 字段 | 用途 |
|---|---|
| `url` | 直接在 WebView 中打开 |
| `serviceUrl` | CAS 登录成功后的回跳地址，可用于判断登录阶段 |
| `cookieHost` | 登录成功后要读取 cookie 的 host |

### 3.2 校验 cookie

```http
GET /v1/login/webview/status
xauat: __pstsid__=...; SESSION=...
```

也可以用标准 `Cookie` 头（只要字符串里包含 `__pstsid__`）：

```http
Cookie: __pstsid__=...; SESSION=...
```

成功：

```json
{ "data": { "studentId": "73990" }, "code": 0, "message": "ok" }
```

错误：

| HTTP | `code` | 含义 | 客户端处理 |
|---|---:|---|---|
| 400 | 10001 | 缺 cookie / `x-loginMode` 非法或为 `1` | 检查请求头；不要带 `x-loginMode: 1` |
| 401 | 20001 | cookie 无效或过期 | 清掉本地 cookie，重新打开 WebView |
| 429 | 40001 | 上游限流，响应带 `Retry-After` | 按 `Retry-After` 退避后重试 |
| 502 | 50002 | 上游不可达 / 超时 | 稍后重试 |
| 500 | 50001 | 服务端内部错误 | 上报日志 |

响应带 `Cache-Control: no-store`，客户端也不要缓存校验结果。

## 4. Flutter 实现

### 4.1 数据模型与 API 客户端

```dart
import 'dart:convert';
import 'package:http/http.dart' as http;

class WebViewLoginUrl {
  final String url;
  final String serviceUrl;
  final String cookieHost;

  const WebViewLoginUrl({
    required this.url,
    required this.serviceUrl,
    required this.cookieHost,
  });

  factory WebViewLoginUrl.fromJson(Map<String, dynamic> json) => WebViewLoginUrl(
        url: json['url'] as String? ?? '',
        serviceUrl: json['serviceUrl'] as String? ?? '',
        cookieHost: json['cookieHost'] as String? ?? '',
      );
}

class WebViewLoginStatus {
  final String studentId;

  const WebViewLoginStatus({required this.studentId});

  factory WebViewLoginStatus.fromJson(Map<String, dynamic> json) =>
      WebViewLoginStatus(studentId: json['studentId'] as String? ?? '');
}

class ApiException implements Exception {
  final int? statusCode;
  final int code;
  final String message;

  const ApiException({this.statusCode, required this.code, required this.message});

  @override
  String toString() => 'ApiException($statusCode/$code): $message';
}

class EduApiClient {
  final String baseUrl;

  const EduApiClient({this.baseUrl = apiBaseUrl});

  Future<WebViewLoginUrl> getWebViewLoginUrl() async {
    final res = await http
        .get(Uri.parse('$baseUrl/v1/login/webview/url'))
        .timeout(const Duration(seconds: 10));

    final body = _decode(res);
    if (res.statusCode == 200 && body.code == 0 && body.data is Map<String, dynamic>) {
      return WebViewLoginUrl.fromJson(body.data as Map<String, dynamic>);
    }
    throw ApiException(
      statusCode: res.statusCode,
      code: body.code,
      message: body.message,
    );
  }

  Future<WebViewLoginStatus> validateCookie(String cookie) async {
    final res = await http.get(
      Uri.parse('$baseUrl/v1/login/webview/status'),
      headers: {'xauat': cookie},
    ).timeout(const Duration(seconds: 40)); // 上游校验可能较慢

    final body = _decode(res);
    if (res.statusCode == 200 && body.code == 0 && body.data is Map<String, dynamic>) {
      return WebViewLoginStatus.fromJson(body.data as Map<String, dynamic>);
    }
    throw ApiException(
      statusCode: res.statusCode,
      code: body.code,
      message: body.message,
    );
  }

  _Envelope _decode(http.Response res) {
    try {
      // 显式按 UTF-8 解码，避免 Content-Type 缺 charset 时中文 message 乱码
      final map = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      return _Envelope(
        data: map['data'],
        code: map['code'] as int? ?? -1,
        message: map['message'] as String? ?? '',
      );
    } catch (_) {
      return _Envelope(data: null, code: -1, message: '响应解析失败');
    }
  }
}

class _Envelope {
  final dynamic data;
  final int code;
  final String message;

  const _Envelope({required this.data, required this.code, required this.message});
}
```

> `http` 的 GET 不带 body，不需要 `Content-Type`。**不要**把 cookie 放到 query 或 body 里，
> 也不要打印到日志。

### 4.2 WebView 登录页

```dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

class WebViewLoginPage extends StatefulWidget {
  final EduApiClient api;
  final WebViewLoginUrl loginUrl;

  const WebViewLoginPage({super.key, required this.api, required this.loginUrl});

  @override
  State<WebViewLoginPage> createState() => _WebViewLoginPageState();
}

class _WebViewLoginPageState extends State<WebViewLoginPage> {
  InAppWebViewController? _webView;
  bool _validating = false;
  String _hint = '请在学校页面完成登录';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('统一身份认证')),
      body: Stack(
        children: [
          InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri(widget.loginUrl.url)),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              domStorageEnabled: true,
              // iOS 16.4+ 允许 Safari 调试；上线可去掉
              isInspectable: true,
            ),
            onWebViewCreated: (controller) => _webView = controller,
            onLoadStop: (controller, url) => _onPageChanged(url),
            onUpdateVisitedHistory: (controller, url, _) => _onPageChanged(url),
          ),
          if (_validating)
            const ColoredBox(
              color: Colors.black45,
              child: Center(child: CircularProgressIndicator()),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 16,
            child: Text(_hint, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }

  Future<void> _onPageChanged(WebUri? url) async {
    if (url == null || _validating) return;
    if (url.host != widget.loginUrl.cookieHost) return;
    if (!url.path.startsWith('/student')) return;

    _validating = true;
    setState(() => _hint = '登录成功，正在校验会话…');

    try {
      final cookie = await _waitForEduCookie(url);
      if (cookie == null) {
        // 还没种全（例如仍在跳转中），继续等下一次页面事件
        return;
      }

      final status = await widget.api.validateCookie(cookie);
      if (!mounted) return;
      Navigator.of(context).pop(LoginResult(
        studentId: status.studentId,
        cookie: cookie,
      ));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401) {
        // cookie 不被上游接受：留在 WebView，让用户重新登录
        setState(() => _hint = '会话无效，请重新登录');
      } else {
        setState(() => _hint = e.message.isEmpty ? '校验失败，请重试' : e.message);
      }
    } catch (_) {
      if (mounted) setState(() => _hint = '网络异常，请重试');
    } finally {
      _validating = false;
    }
  }

  Future<String?> _waitForEduCookie(WebUri currentUrl) async {
    for (var i = 0; i < 10; i++) {
      final cookie = await readEduCookie(currentUrl.toString());
      if (cookie != null) return cookie;
      await Future.delayed(const Duration(milliseconds: 300));
    }
    return null;
  }
}

class LoginResult {
  final String studentId;
  final String cookie;

  const LoginResult({required this.studentId, required this.cookie});
}
```

### 4.3 读取 cookie 的关键规则

```dart
/// 只读取 swjw 下 Path=/student 的 __pstsid__ 与 SESSION。
/// 两个都要有；缺一个就不要提交给 API。
Future<String?> readEduCookie(String currentUrl) async {
  final all = await CookieManager.instance().getCookies(url: WebUri(currentUrl));

  final edu = all
      .where((c) => _isStudentPath(c.path ?? '')) // ① 只认 /student 路径
      .where((c) => c.name == '__pstsid__' || c.name == 'SESSION') // ② 只要这两个
      .toList();

  final hasPstsid = edu.any((c) => c.name == '__pstsid__');
  final hasSession = edu.any((c) => c.name == 'SESSION');
  if (!hasPstsid || !hasSession) return null;

  return edu.map((c) => '${c.name}=${c.value}').join('; ');
}

bool _isStudentPath(String path) =>
    path == '/student' || path.startsWith('/student/');
```

规则说明：

1. **只能使用 `Path=/student` 的 cookie**。教务会话的 `__pstsid__` / `SESSION` 属于
   `/student` 路径；根路径或其它系统下的同名 cookie 不是这套教务会话，提交后必然 401。
2. **必须同时有 `__pstsid__` 和 `SESSION`**，只给一个会 401。
3. **用当前落地页 URL 读取**。`CookieManager.getCookies(url:)` 只返回会发给该 URL 的
   cookie；登录成功后当前页通常已经是 `/student/...`，直接用 `url.toString()` 即可。
4. **不要用 `document.cookie`**：`__pstsid__` 是 HttpOnly，JS 读不到。
5. 拼出来的格式必须是 `name=value; name=value`，不要带 `Path`、`Domain`、`Expires` 等属性。

### 4.4 保存与后续业务请求

```dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _storage = FlutterSecureStorage();

Future<void> saveLogin(LoginResult result) async {
  await _storage.write(key: 'edu_cookie', value: result.cookie);
  await _storage.write(key: 'student_id', value: result.studentId);
}

Future<Map<String, String>> authHeaders() async {
  final cookie = await _storage.read(key: 'edu_cookie') ?? '';
  return {'xauat': cookie};
}
```

业务接口示例：

```dart
Future<void> loadCourses(String studentId) async {
  final headers = await authHeaders();
  final uri = Uri.parse('$apiBaseUrl/v1/course')
      .replace(queryParameters: {'studentId': studentId});

  final res = await http.get(uri, headers: headers);
  // 200 → 正常解析；401 + code=20001 → 会话失效，走重新登录
}
```

需要 `studentId` 的接口（课表、成绩、考试、培养方案、学业进度等）用校验接口返回的
`studentId`；cookie 始终通过 `xauat` 头传递。

## 5. 错误处理与会话失效

- **校验接口 401（20001）**：cookie 无效或过期。清掉本地 `edu_cookie`，重新打开 WebView；
  如果浏览器里 `CASTGC` 还有效，打开登录地址会自动跳回 `swjw` 并刷新 cookie。
- **业务接口 401（20001）**：同上。建议封装一个统一拦截器：发现 401/20001 就清 cookie 并
  跳转登录页。
- **429（40001）**：读 `Retry-After`（秒）后重试，不要立即循环。
- **502（50002）**：上游或网络问题，提示用户稍后再试。
- **400（10001）**：通常是没带 cookie，或误带了 `x-loginMode: 1`；检查请求头。
- 部分业务接口在 cookie 缺失时可能返回 500 而不是 401（历史行为），所以**优先以 401/20001
  作为重新登录信号**，其余错误按普通失败处理。

退出登录时：

```dart
await CookieManager.instance().deleteAllCookies(); // 清 WebView cookie
await _storage.delete(key: 'edu_cookie');
await _storage.delete(key: 'student_id');
```

## 6. 安全与注意事项

- cookie 是**登录凭据**，等同于密码：不要写入日志、不要拼进 URL、不要发给第三方；
  客户端存 `flutter_secure_storage`。
- 不要为了“自动登录”在客户端保存学校密码；WebView 方案本身就不需要密码。
- API 必须走 HTTPS；WebView 打开的登录地址也是 HTTPS。
- 不要从 WebView 页面里用 `fetch` 调 EduApi：页面 origin 是 `swjw.xauat.edu.cn`，
  不在 API 的 CORS 白名单里，必须由 App 原生 HTTP 客户端发起。
- `x-loginMode: 1`（研究生）会返回 400；本流程只支持本科生。
- 学校页面上的 MFA / 改密 / 扫码都由用户在学校页面完成，App 不需要也不应该介入。

## 7. 调试技巧

1. **Android**：调试构建下用 Chrome 打开 `chrome://inspect`，inspect 当前 WebView，
   在 `Application → Cookies` 里核对 `__pstsid__` / `SESSION` 的 `Path` 是否为 `/student`。
2. **iOS**：`InAppWebViewSettings(isInspectable: true)`（iOS 16.4+），Safari →
   开发 → 设备 → 当前 WebView。
3. 调试期可以打印 cookie 的**名称和 path**（不要打印值）：

   ```dart
   final cookies = await CookieManager.instance().getCookies(url: WebUri(url));
   for (final c in cookies) {
     debugPrint('${c.name} path=${c.path} httpOnly=${c.isHttpOnly}');
   }
   ```

4. 用 curl 手工验证（从浏览器 Network 面板复制 `/student/...` 请求的 `Cookie` 头）：

   ```bash
   curl http://localhost:5216/v1/login/webview/status \
     -H 'xauat: __pstsid__=...; SESSION=...'
   ```

## 8. 接入检查清单

- [ ] 使用 `flutter_inappwebview`（不是 `webview_flutter`）
- [ ] 调 `/v1/login/webview/url` 拿地址，WebView 打开
- [ ] 只在校验接口上带 `xauat` 头，不带 `x-loginMode: 1`
- [ ] cookie 只取 `Path=/student` 的 `__pstsid__` + `SESSION`，两个都要
- [ ] 用当前 `/student/...` 落地页 URL 读取 cookie，并有短暂重试
- [ ] 不用 `document.cookie`；不从 WebView 页面 `fetch` API
- [ ] 校验成功后保存 `studentId` 与 cookie（安全存储）
- [ ] 业务请求统一带 `xauat` 头
- [ ] 401/20001 统一清 cookie 并重新登录
- [ ] 退出登录清 WebView cookie + 本地存储
- [ ] 全程不记录 cookie 原文

## 9. 常见问题

**Q：能用 `webview_flutter` 吗？**
不能。它没有读取 cookie 的 API，本流程必须用 `flutter_inappwebview`（或自写平台通道）。

**Q：`document.cookie` 读不到 `__pstsid__`？**
`__pstsid__` 是 HttpOnly，JS 读不到。用原生 `CookieManager`。

**Q：拼好的 cookie 提交后 401？**
依次检查：① 两个 cookie 是否都有；② `Path` 是否是 `/student`；③ 是否是当前这次登录的
`__pstsid__`（不能拿旧的去配新的 `SESSION`）；④ 格式是否为 `name=value; name=value`。

**Q：登录后 WebView 一直跳转 / 停在白屏？**
CAS 登录成功后会 302 到 `swjw/student/sso/login?ticket=...` 再进门户，等 URL host 变成
`swjw.xauat.edu.cn` 且 path 以 `/student` 开头后再读 cookie；读取失败时我们示例里有 10 次
重试。

**Q：cookie 多久过期？**
由学校会话策略决定（退出登录、长时间不活动、上游吊销都会失效）。业务接口返回 401 时重新
打开 WebView 即可；如果 `CASTGC` 还有效，不会再次要求输密码。

**Q：需要保存密码吗？**
不需要。WebView 登录不经过 EduApi 的密码登录接口，App 不应保存或上传学校密码。

## 相关资源

- 服务端接口源码：`XAUAT.EduApi/Controllers/V1/WebViewLoginController.cs`
- 服务端实现：`XAUAT.EduApi/Services/WebViewLoginService.cs`
- API 文档（运行后）：`/scalar/v1`、`/openapi/v1.json`
- 项目说明：仓库根目录 `README.md` 的「WebView 登录」小节
