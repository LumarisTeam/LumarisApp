import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/apis/login_api.dart';
import 'package:ios_club_app/features/education/models/login_response.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/user_keys/key_expiry_reminders.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 按接口契约应答的假服务端，不发出真实请求。
class FakeUserKeyServer {
  final List<RequestOptions> requests = [];
  final List<Map<String, dynamic>> keys = [];

  /// 服务端认可的教务 Cookie；其余返回 401 school_session_expired。
  Set<String> validCookies = {'fresh-cookie'};

  /// 返回非空值时代替默认应答；可返回 [Response] 或 [DioException]。
  Object? Function(RequestOptions request)? intercept;

  /// 返回的 Future 完成后才应答，用于模拟较慢的请求。应答内容在此之前就已确定。
  Future<void>? Function(RequestOptions request)? hold;

  /// 每项数据的快照；[failing] 中的数据同步时报错。
  final Map<String, ({DateTime syncedAt, DateTime expiresAt})> snapshots = {};
  final Set<String> failing = {};

  /// 建立会话时能否一并返回列表。较早的服务端不支持，会忽略这个参数。
  bool supportsOverview = true;

  static const List<Map<String, Object?>> catalog = [
    {'scope': 'courses:read', 'name': '课程'},
    {'scope': 'exams:read', 'name': '考试安排'},
    {'scope': 'exams.seat:read', 'name': '考试座位号', 'requires': 'exams:read'},
    {'scope': 'calendar:read', 'name': '日历订阅', 'exclusive': true},
    {'scope': 'scores:read', 'name': '成绩', 'sensitive': true},
    {'scope': 'future:read', 'name': '以后新增的数据'},
  ];

  Iterable<String> get _activeScopes => {
    for (final key in keys)
      if (key['revokedAt'] == null)
        for (final scope in key['scopes'] as List)
          if (scope != 'exams.seat:read') scope as String,
  };

  Map<String, dynamic> get _status => {
    'scopes': [
      for (final scope in _activeScopes)
        {
          'scope': scope,
          'syncedAt': snapshots[scope]?.syncedAt.toIso8601String(),
          'expiresAt': snapshots[scope]?.expiresAt.toIso8601String(),
        },
    ],
  };

  // 请求挂起时，后续的 PATCH 或 DELETE 不能改变已经生成的响应。
  List<Map<String, dynamic>> get _listedKeys => [
    for (final key in keys) Map<String, dynamic>.of(key),
  ];

  Map<String, dynamic> get _overview => {
    'keys': _listedKeys,
    'sync': _status,
    'scopes': catalog,
  };

  int _sessions = 0;

  Dio client([String? origin]) {
    final dio = Dio(BaseOptions(baseUrl: origin ?? 'https://example.test'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          requests.add(request);
          final answer = intercept?.call(request) ?? _answer(request);
          if (hold?.call(request) case final pending?) await pending;
          if (answer is DioException) return handler.reject(answer);
          handler.resolve(answer as Response);
        },
      ),
    );
    return dio;
  }

  Iterable<RequestOptions> calls(String method, String path) =>
      requests.where((r) => r.method == method && r.path == path);

  void addKey(
    String id, {
    List<String> scopes = const ['courses:read'],
    String purpose = '',
    String? name,
    Duration expiresIn = const Duration(days: 90),
    DateTime? lastUsedAt,
  }) => keys.add({
    'id': id,
    'name': name ?? id,
    'purpose': purpose,
    'scopes': scopes,
    'revokedAt': null,
    'expiresAt': DateTime.now().toUtc().add(expiresIn).toIso8601String(),
    'lastUsedAt': lastUsedAt?.toUtc().toIso8601String(),
  });

  static Response<dynamic> ok(RequestOptions request, Object? data) =>
      Response(requestOptions: request, statusCode: 200, data: data);

  static DioException fail(
    RequestOptions request,
    int status, [
    String? error,
  ]) => DioException(
    requestOptions: request,
    type: DioExceptionType.badResponse,
    response: Response(
      requestOptions: request,
      statusCode: status,
      data: error == null ? null : {'error': error},
    ),
  );

  static DioException timeout(RequestOptions request) => DioException(
    requestOptions: request,
    type: DioExceptionType.receiveTimeout,
  );

  Object _answer(RequestOptions request) {
    final path = request.path;
    final needsCookie =
        path == '/v1/me/keys/session' ||
        (path == '/v1/me/sync' && request.method == 'POST');
    if (needsCookie) {
      final cookie = (request.data as Map)['cookie'];
      if (cookie != request.headers['xauat']) return fail(request, 400);
      if (!validCookies.contains(cookie)) {
        return fail(request, 401, 'school_session_expired');
      }
    }
    if (path == '/v1/me/keys/session') {
      return ok(request, <String, dynamic>{
        'token': 'session-${++_sessions}',
        'subject': 'xauat:undergraduate:123',
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 10))
            .toIso8601String(),
        if (supportsOverview && (request.data as Map)['overview'] == true)
          'overview': _overview,
      });
    }
    if (path == '/v1/me/sync') {
      if (request.method == 'POST') {
        final now = DateTime.now().toUtc();
        final requested = (request.data as Map)['scopes'] as List? ?? const [];
        final only = (request.data as Map)['only'] as List?;
        final scopes = {
          ..._activeScopes.where((scope) => only?.contains(scope) ?? true),
          ...requested.cast<String>(),
        };
        for (final scope in scopes.difference(failing)) {
          snapshots[scope] = (
            syncedAt: now,
            expiresAt: now.add(const Duration(days: 30)),
          );
        }
        return ok(request, <String, dynamic>{
          'scopes': [
            for (final scope in scopes)
              {
                'scope': scope,
                'error': failing.contains(scope)
                    ? 'upstream_unavailable'
                    : null,
              },
          ],
        });
      }
      return ok(request, _status);
    }
    if (path == '/v1/me/keys/scopes') {
      return ok(request, <dynamic>[...catalog]);
    }
    if (path == '/v1/me/keys' && request.method == 'POST') {
      final data = request.data as Map;
      addKey(
        'created',
        name: data['name'] as String,
        purpose: data['purpose'] as String,
        scopes: data['scopes'] as List<String>,
      );
      return ok(request, <String, dynamic>{
        'key': Map<String, dynamic>.of(keys.last),
        'token': 'lum_key_XAUAT.created.fake',
        'replayed': false,
      });
    }
    if (path == '/v1/me/keys') {
      final overview = request.queryParameters['overview'] == true;
      return ok(
        request,
        supportsOverview && overview ? _overview : _listedKeys,
      );
    }
    final id = path.split('/')[4];
    final key = keys.where((key) => key['id'] == id).firstOrNull;
    if (key == null) return fail(request, 404);
    if (request.method == 'PATCH') {
      key.addAll(Map<String, dynamic>.from(request.data as Map));
      return ok(request, Map<String, dynamic>.of(key));
    }
    if (request.method == 'DELETE') {
      key['revokedAt'] = DateTime.now().toUtc().toIso8601String();
      return ok(request, null);
    }
    return ok(request, <String, dynamic>{'token': 'lum_key_XAUAT.$id.fake'});
  }
}

/// 不接触系统通知的到期提醒存储。
class FakeExpiryTransport implements KeyExpiryTransport {
  final Map<int, String> values = {};

  /// 排期写入后等待它完成，用于模拟等待期间发生的变化。
  Future<void> Function()? afterSchedule;

  @override
  Future<Map<int, String>> pending() async => Map.of(values);

  @override
  Future<void> schedule(int id, DateTime at, String payload) async {
    values[id] = payload;
    await afterSchedule?.call();
  }

  @override
  Future<void> cancel(int id) async => values.remove(id);
}

/// 准备一个已登录的西建大本科账号。
///
/// [renewedCookie] 为空时静默续登失败，否则续登返回该 Cookie。
Future<void> signInForTest({
  String cookie = 'fresh-cookie',
  String studentId = '123',
  String? renewedCookie,
  String? renewedStudentId,
  Duration age = Duration.zero,
}) async {
  SharedPreferences.setMockInitialValues({});
  await PrefsService.init();
  await PrefsService.instance.clear();
  await PrefsService.instance.setString(
    PrefsKeys.USER_DATA,
    jsonEncode(UserData(studentId: studentId, cookie: cookie).toJson()),
  );
  await PrefsService.instance.setInt(
    PrefsKeys.LAST_FETCH_TIME,
    DateTime.now().subtract(age).millisecondsSinceEpoch,
  );
  FlutterSecureStorage.setMockInitialValues({
    PrefsKeys.USERNAME: 'test-user',
    PrefsKeys.PASSWORD: 'test-only',
  });
  EduHttpClientManager.initialize(school: School.fallbackList.first);
  loginAttempts = 0;
  LoginApi.setLoginOverrideForTest((_, _) async {
    loginAttempts++;
    return LoginResponse(
      success: renewedCookie != null,
      studentId: renewedStudentId ?? studentId,
      cookie: renewedCookie,
    );
  });
}

int loginAttempts = 0;

void resetSignInForTest() {
  LoginApi.setLoginOverrideForTest(null);
  EduHttpClientManager.resetForTest();
}
