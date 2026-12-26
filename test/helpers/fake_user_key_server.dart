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

  Object? syncStatus = {'syncedAt': null, 'expiresAt': null};
  int _sessions = 0;

  Dio client([String? origin]) {
    final dio = Dio(BaseOptions(baseUrl: origin ?? 'https://example.test'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          final answer = intercept?.call(request) ?? _answer(request);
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
    String purpose = 'mcp',
    String? name,
    Duration expiresIn = const Duration(days: 90),
    DateTime? lastUsedAt,
  }) => keys.add({
    'id': id,
    'name': name ?? id,
    'purpose': purpose,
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
      });
    }
    if (path == '/v1/me/sync') {
      if (request.method == 'POST') {
        final now = DateTime.now().toUtc();
        syncStatus = {
          'syncedAt': now.toIso8601String(),
          'expiresAt': now.add(const Duration(days: 30)).toIso8601String(),
        };
      }
      return ok(request, Map<String, dynamic>.from(syncStatus! as Map));
    }
    if (path == '/v1/me/keys' && request.method == 'POST') {
      final purpose = (request.data as Map)['purpose'] as String;
      addKey('created', purpose: purpose);
      return ok(request, <String, dynamic>{
        'key': {'id': 'created'},
        'token': 'lum_${purpose}_created.fake',
        'replayed': false,
      });
    }
    if (path == '/v1/me/keys') return ok(request, <dynamic>[...keys]);
    final id = path.split('/')[4];
    final key = keys.where((key) => key['id'] == id).firstOrNull;
    if (key == null) return fail(request, 404);
    if (request.method == 'DELETE') {
      key['revokedAt'] = DateTime.now().toUtc().toIso8601String();
      return ok(request, null);
    }
    return ok(request, <String, dynamic>{
      'token': 'lum_${key['purpose']}_$id.fake',
    });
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
