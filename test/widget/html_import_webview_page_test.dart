import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/ui/pages/schedule_list_page/html_import_webview_page.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

const _timetable = '''
<table id="kbTable" class="timetable">
  <tr><th>节次</th><th>星期</th></tr>
  <tr><th></th><th>星期一</th></tr>
  <tr>
    <td>第1-2节</td>
    <td>高等数学<br>张伟,李娜<br>1-16周<br>凌云楼101</td>
  </tr>
</table>
''';

/// 与 Android WebView 一致：返回 JSON 编码后的字符串，`<` 转义成 `\u003C`。
String _androidResult(String html) =>
    jsonEncode(html).replaceAll('<', r'\u003C');

class _FakeWebViewPlatform extends WebViewPlatform {
  _FakeWebViewPlatform(this.result);

  final String result;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => _FakeController(params, result);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => _FakeNavigationDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _FakeWebViewWidget(params);
}

class _FakeController extends PlatformWebViewController {
  _FakeController(super.params, this.result) : super.implementation();

  final String result;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}

  @override
  Future<void> loadRequest(LoadRequestParams params) async {}

  @override
  Future<Object> runJavaScriptReturningResult(String javaScript) async =>
      result;
}

class _FakeNavigationDelegate extends PlatformNavigationDelegate {
  _FakeNavigationDelegate(super.params) : super.implementation();

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {}
}

class _FakeWebViewWidget extends PlatformWebViewWidget {
  _FakeWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

Future<GoRouter> _openPage(WidgetTester tester, String html) async {
  SharedPreferences.setMockInitialValues({});
  await PrefsService.init();
  await PrefsService.instance.remove(PrefsKeys.GUEST_COURSE_DATA);
  WebViewPlatform.instance = _FakeWebViewPlatform(_androidResult(html));

  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('首页')),
      ),
      GoRoute(
        path: '/import',
        builder: (_, _) =>
            const HtmlImportWebViewPage(url: 'https://example.com'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp.router(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: McThemeData.materialTheme(McColors.light),
        routerConfig: router,
      ),
    ),
  );
  router.push('/import');
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('should_import_courses_when_android_returns_encoded_html', (
    tester,
  ) async {
    await _openPage(tester, _timetable);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(seconds: 1));

    final saved = PrefsService.instance.getString(PrefsKeys.GUEST_COURSE_DATA);
    expect(saved, contains('高等数学'));
    expect(find.text('首页'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('should_allow_retry_when_no_course_is_parsed', (tester) async {
    await _openPage(tester, '<html><body>没有课表</body></html>');

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final button = tester.widget<FloatingActionButton>(
      find.byType(FloatingActionButton),
    );
    expect(button.onPressed, isNotNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
