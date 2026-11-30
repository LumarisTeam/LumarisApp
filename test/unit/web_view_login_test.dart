import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/network_exception.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/apis/web_view_login_api.dart';
import 'package:ios_club_app/features/education/models/login_method.dart';
import 'package:ios_club_app/features/education/services/edu_cookie_service.dart';
import 'package:ios_club_app/features/education/services/login_method_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _QueueAdapter implements HttpClientAdapter {
  _QueueAdapter(this._responses, this._requests);

  final List<ResponseBody Function(RequestOptions)> _responses;
  final List<RequestOptions> _requests;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    _requests.add(options);
    if (_responses.isEmpty) {
      throw StateError('No queued response for ${options.uri}');
    }
    return _responses.removeAt(0)(options);
  }
}

ResponseBody _jsonResponse(Object body, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json; charset=utf-8'],
    },
  );
}

Dio _dioWith(
  List<ResponseBody Function(RequestOptions)> responses,
  List<RequestOptions> requests,
) {
  return Dio()..httpClientAdapter = _QueueAdapter(responses, requests);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WebViewLoginApi', () {
    tearDown(WebViewLoginApi.resetForTest);

    test('getLoginUrl parses url/serviceUrl/cookieHost and sends no '
        'x-loginMode', () async {
      final requests = <RequestOptions>[];
      final dio = _dioWith(<ResponseBody Function(RequestOptions)>[
        (_) => _jsonResponse(<String, dynamic>{
          'data': <String, dynamic>{
            'url': 'https://authserver.xauat.edu.cn/authserver/login?service=x',
            'serviceUrl': 'https://swjw.xauat.edu.cn/student/sso/login',
            'cookieHost': 'swjw.xauat.edu.cn',
          },
          'code': 0,
          'message': 'ok',
        }, 200),
      ], requests);
      WebViewLoginApi.setClientForTest(dio);

      final info = await WebViewLoginApi.getLoginUrl(
        baseUrl: 'https://xauatapi.xauat.site/v1/',
      );

      expect(info.url, startsWith('https://authserver.xauat.edu.cn/'));
      expect(info.cookieHost, 'swjw.xauat.edu.cn');
      expect(requests, hasLength(1));
      expect(requests.single.method, 'GET');
      expect(
        requests.single.uri.toString(),
        'https://xauatapi.xauat.site/v1/login/webview/url',
      );
      expect(requests.single.headers.containsKey('x-loginMode'), isFalse);
    });

    test(
      'getLoginUrl throws NetworkException with api code 10001 on 400',
      () async {
        final dio = _dioWith(<ResponseBody Function(RequestOptions)>[
          (_) => _jsonResponse(<String, dynamic>{
            'data': null,
            'code': 10001,
            'message': 'WebView 登录仅支持本科生教务系统',
          }, 400),
        ], <RequestOptions>[]);
        WebViewLoginApi.setClientForTest(dio);

        await expectLater(
          () => WebViewLoginApi.getLoginUrl(
            baseUrl: 'https://xauatapi.xauat.site/v1',
          ),
          throwsA(
            isA<NetworkException>()
                .having((e) => e.statusCode, 'statusCode', 400)
                .having((e) => e.apiCode, 'apiCode', 10001),
          ),
        );
      },
    );

    test('validateCookie sends xauat header and returns studentId', () async {
      final requests = <RequestOptions>[];
      final dio = _dioWith(<ResponseBody Function(RequestOptions)>[
        (_) => _jsonResponse(<String, dynamic>{
          'data': <String, dynamic>{'studentId': '73990'},
          'code': 0,
          'message': 'ok',
        }, 200),
      ], requests);
      WebViewLoginApi.setClientForTest(dio);

      final studentId = await WebViewLoginApi.validateCookie(
        baseUrl: 'https://xauatapi.xauat.site/v1',
        cookie: '__pstsid__=a; SESSION=b',
      );

      expect(studentId, '73990');
      expect(requests.single.headers['xauat'], '__pstsid__=a; SESSION=b');
      expect(requests.single.headers.containsKey('x-loginMode'), isFalse);
      expect(
        requests.single.uri.toString(),
        'https://xauatapi.xauat.site/v1/login/webview/status',
      );
    });

    test('validateCookie maps 401/20001 to NetworkException', () async {
      final dio = _dioWith(<ResponseBody Function(RequestOptions)>[
        (_) => _jsonResponse(<String, dynamic>{
          'data': null,
          'code': 20001,
          'message': '认证失败，请重新登录',
        }, 401),
      ], <RequestOptions>[]);
      WebViewLoginApi.setClientForTest(dio);

      await expectLater(
        () => WebViewLoginApi.validateCookie(
          baseUrl: 'https://xauatapi.xauat.site/v1',
          cookie: '__pstsid__=a; SESSION=b',
        ),
        throwsA(
          isA<NetworkException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.apiCode, 'apiCode', 20001),
        ),
      );
    });

    test('validateCookie rejects a 200 response without studentId', () async {
      final dio = _dioWith(<ResponseBody Function(RequestOptions)>[
        (_) => _jsonResponse(<String, dynamic>{
          'data': <String, dynamic>{'studentId': ''},
          'code': 0,
          'message': 'ok',
        }, 200),
      ], <RequestOptions>[]);
      WebViewLoginApi.setClientForTest(dio);

      await expectLater(
        () => WebViewLoginApi.validateCookie(
          baseUrl: 'https://xauatapi.xauat.site/v1',
          cookie: '__pstsid__=a; SESSION=b',
        ),
        throwsA(isA<NetworkException>()),
      );
    });

    test('non-JSON response maps to NetworkException', () async {
      final dio = _dioWith(<ResponseBody Function(RequestOptions)>[
        (_) => ResponseBody.fromString(
          '<html>bad gateway</html>',
          502,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['text/html'],
          },
        ),
      ], <RequestOptions>[]);
      WebViewLoginApi.setClientForTest(dio);

      await expectLater(
        () => WebViewLoginApi.getLoginUrl(
          baseUrl: 'https://xauatapi.xauat.site/v1',
        ),
        throwsA(
          isA<NetworkException>().having(
            (e) => e.statusCode,
            'statusCode',
            502,
          ),
        ),
      );
    });
  });

  group('EduCookieService.buildEduCookie', () {
    test('keeps __pstsid__ and SESSION under /student', () {
      final cookie = EduCookieService.buildEduCookie(const <EduCookie>[
        EduCookie(name: '__pstsid__', value: 'a', path: '/student'),
        EduCookie(name: 'SESSION', value: 'b', path: '/student'),
        EduCookie(name: 'OTHER', value: 'c', path: '/student'),
      ]);

      expect(cookie, '__pstsid__=a; SESSION=b');
    });

    test('accepts /student/... paths', () {
      final cookie = EduCookieService.buildEduCookie(const <EduCookie>[
        EduCookie(name: '__pstsid__', value: 'a', path: '/student/home'),
        EduCookie(name: 'SESSION', value: 'b', path: '/student/sso'),
      ]);

      expect(cookie, '__pstsid__=a; SESSION=b');
    });

    test('rejects root-path cookies', () {
      final cookie = EduCookieService.buildEduCookie(const <EduCookie>[
        EduCookie(name: '__pstsid__', value: 'a', path: '/'),
        EduCookie(name: 'SESSION', value: 'b', path: '/'),
      ]);

      expect(cookie, isNull);
    });

    test('requires both cookies', () {
      expect(
        EduCookieService.buildEduCookie(const <EduCookie>[
          EduCookie(name: '__pstsid__', value: 'a', path: '/student'),
        ]),
        isNull,
      );
      expect(
        EduCookieService.buildEduCookie(const <EduCookie>[
          EduCookie(name: 'SESSION', value: 'b', path: '/student'),
        ]),
        isNull,
      );
    });

    test('ignores empty values', () {
      final cookie = EduCookieService.buildEduCookie(const <EduCookie>[
        EduCookie(name: '__pstsid__', value: '', path: '/student'),
        EduCookie(name: 'SESSION', value: 'b', path: '/student'),
      ]);

      expect(cookie, isNull);
    });
  });

  group('EduCookieService platform branches', () {
    const channel = MethodChannel('ios_club_app/edu_cookie');

    setUp(() {
      EduCookieService.resetForTest();
    });

    tearDown(() {
      EduCookieService.resetForTest();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('Android reads cookies from the native channel', () async {
      EduCookieService.isAndroidForTest = true;
      EduCookieService.isAppleForTest = false;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'isSupported':
                return true;
              case 'getCookies':
                expect(
                  call.arguments['url'],
                  'https://swjw.xauat.edu.cn/student',
                );
                return <Map<String, dynamic>>[
                  <String, dynamic>{
                    'name': '__pstsid__',
                    'value': 'a=b',
                    'path': '/student',
                  },
                  <String, dynamic>{
                    'name': 'SESSION',
                    'value': 'c',
                    'path': '/student',
                  },
                  <String, dynamic>{
                    'name': 'SESSION',
                    'value': 'root',
                    'path': '/',
                  },
                ];
              default:
                return null;
            }
          });

      expect(await EduCookieService.supportsWebViewLogin(), isTrue);
      expect(
        await EduCookieService.readEduCookie(
          currentUrl: 'https://swjw.xauat.edu.cn/student',
        ),
        '__pstsid__=a=b; SESSION=c',
      );
    });

    test(
      'Android falls back to password when GET_COOKIE_INFO is missing',
      () async {
        EduCookieService.isAndroidForTest = true;
        EduCookieService.isAppleForTest = false;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method == 'isSupported') return false;
              return null;
            });

        expect(await EduCookieService.supportsWebViewLogin(), isFalse);
      },
    );

    test('Apple uses the injected reader and filters by path', () async {
      EduCookieService.isAndroidForTest = false;
      EduCookieService.isAppleForTest = true;
      EduCookieService.readerForTest = (_) async => const <EduCookie>[
        EduCookie(name: '__pstsid__', value: 'a', path: '/student'),
        EduCookie(name: 'SESSION', value: 'b', path: '/student'),
        EduCookie(name: 'SESSION', value: 'root', path: '/'),
      ];

      expect(await EduCookieService.supportsWebViewLogin(), isTrue);
      expect(
        await EduCookieService.readEduCookie(
          currentUrl: 'https://swjw.xauat.edu.cn/student/home',
        ),
        '__pstsid__=a; SESSION=b',
      );
    });

    test('clearAllCookies uses the override', () async {
      var cleared = false;
      EduCookieService.isAndroidForTest = true;
      EduCookieService.clearOverrideForTest = () async {
        cleared = true;
      };

      await EduCookieService.clearAllCookies();

      expect(cleared, isTrue);
    });
  });

  group('LoginMethodService', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await PrefsService.init();
    });

    test('defaults to password when the preference is missing', () {
      expect(LoginMethodService.current, LoginMethod.password);
    });

    test('persists webview and password', () async {
      await LoginMethodService.save(LoginMethod.webview);
      expect(LoginMethodService.current, LoginMethod.webview);

      await LoginMethodService.save(LoginMethod.password);
      expect(LoginMethodService.current, LoginMethod.password);
    });
  });
}
