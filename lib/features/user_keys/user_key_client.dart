import 'package:dio/dio.dart';

import '../education/models/user_data.dart';
import '../education/services/auth_service.dart';
import '../education/services/auth_session_guard.dart';
import '../education/services/edu_http_client_manager.dart';
import '../education/services/login_mode_service.dart';

/// 等待期间账号或学校已变化，结果必须丢弃。
class UserKeyAccountChanged implements Exception {
  const UserKeyAccountChanged();
}

/// 没有可用的教务会话，需要用户重新登录。
class SchoolSessionUnavailable implements Exception {
  const SchoolSessionUnavailable();
}

/// 最近一次共享数据快照的时间；两项都为空表示没有可用快照。
class UserKeySyncStatus {
  const UserKeySyncStatus({this.syncedAt, this.expiresAt});

  final DateTime? syncedAt;
  final DateTime? expiresAt;

  bool usableAt(DateTime now) => expiresAt?.isAfter(now) ?? false;
}

/// 用户密钥管理接口。
///
/// 实例绑定创建时的账号：账号或学校变化后，所有调用都会抛出
/// [UserKeyAccountChanged]，不会把旧账号的结果交给新账号。
class UserKeyClient {
  UserKeyClient._(this._dio, this.origin)
    : _revision = AuthSessionGuard.revision.value;

  /// 按当前学校配置创建；调用前应先确认 [isSupportedAccount]。
  factory UserKeyClient.create({Dio Function(String origin)? dioFactory}) {
    final origin = Uri.parse(
      EduHttpClientManager.currentSchoolOrNull!.website,
    ).origin;
    return UserKeyClient._(
      dioFactory?.call(origin) ??
          Dio(
            BaseOptions(
              baseUrl: origin,
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 60),
              followRedirects: false,
            ),
          ),
      origin,
    );
  }

  /// 当前学校与登录方式是否支持用户密钥（目前仅西建大本科）。
  static bool get isSupportedAccount {
    final school = EduHttpClientManager.currentSchoolOrNull;
    return school?.code.toUpperCase() == 'XAUAT' &&
        LoginModeService.currentHeaderValue == '0' &&
        Uri.tryParse(school!.website)?.scheme == 'https';
  }

  /// 与服务端一致的账号主体标识。
  static String subjectOf(String studentId) =>
      'xauat:undergraduate:${(studentId.split(',')..sort()).join(',')}';

  /// 服务端返回的错误代码；没有时为 null。
  static String? errorCode(Object error) {
    final body = error is DioException ? error.response?.data : null;
    final code = body is Map ? body['error'] : null;
    return code is String ? code : null;
  }

  final Dio _dio;
  final String origin;
  final int _revision;
  String? _token;
  String? _subject;
  DateTime? _expiresAt;
  bool _renewalFailed = false;

  /// 服务端确认的账号主体，建立管理会话后才有值。
  String? get subject => _subject;

  bool get isCurrent => _revision == AuthSessionGuard.revision.value;

  void close() => _dio.close(force: true);

  /// 用户主动重试前调用，允许再次尝试续登。
  ///
  /// 续登失败后，同一次操作里的后续请求不会反复提交账号密码。
  void allowRenewal() => _renewalFailed = false;

  Future<List<Map<String, dynamic>>> keys() async {
    final response = await _authorized(
      () => _dio.get<List<dynamic>>('/v1/me/keys'),
    );
    return [
      for (final item in response.data!) Map<String, dynamic>.from(item as Map),
    ];
  }

  Future<void> sync() => _withSchoolCookie(
    (cookie) => _authorized(
      () => _dio.post<dynamic>(
        '/v1/me/sync',
        data: {'cookie': cookie},
        options: Options(headers: {'xauat': cookie}),
      ),
    ),
  );

  /// 快照状态；旧服务端没有这个接口，或暂时读取失败时返回 null。
  Future<UserKeySyncStatus?> syncStatus() async {
    try {
      final response = await _authorized(
        () => _dio.get<Map<String, dynamic>>('/v1/me/sync'),
      );
      DateTime? time(String key) =>
          DateTime.tryParse(response.data![key] as String? ?? '');
      return UserKeySyncStatus(
        syncedAt: time('syncedAt'),
        expiresAt: time('expiresAt'),
      );
    } on UserKeyAccountChanged {
      rethrow;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> createKey(Map<String, dynamic> request) async {
    final response = await _authorized(
      () => _dio.post<Map<String, dynamic>>('/v1/me/keys', data: request),
    );
    return response.data!;
  }

  Future<String> reveal(String id) async {
    final response = await _authorized(
      () => _dio.post<Map<String, dynamic>>('/v1/me/keys/$id/reveal'),
    );
    return response.data!['token'] as String;
  }

  Future<void> restore(String id, String token) => _authorized(
    () => _dio.post<dynamic>('/v1/me/keys/$id/restore', data: {'token': token}),
  );

  Future<void> revoke(String id) =>
      _authorized(() => _dio.delete<dynamic>('/v1/me/keys/$id'));

  /// 用管理会话发送请求；会话失效时重建一次再试。
  Future<T> _authorized<T>(Future<T> Function() send) async {
    await _ensureSession();
    try {
      return await _guard(send());
    } on DioException catch (error) {
      if (error.response?.statusCode != 401 ||
          errorCode(error) == 'school_session_expired') {
        rethrow;
      }
      _token = null;
      await _ensureSession();
      return _guard(send());
    }
  }

  Future<void> _ensureSession() async {
    if (!isCurrent) throw const UserKeyAccountChanged();
    if (_token != null && DateTime.now().isBefore(_expiresAt!)) return;

    final response = await _withSchoolCookie(
      (cookie) => _guard(
        _dio.post<Map<String, dynamic>>(
          '/v1/me/keys/session',
          data: {'cookie': cookie},
          options: Options(headers: {'xauat': cookie}),
        ),
      ),
    );
    final data = response.data!;
    final token = data['token'] as String;
    _subject = data['subject'] as String;
    _expiresAt = DateTime.parse(
      data['expiresAt'] as String,
    ).subtract(const Duration(seconds: 10));
    _dio.options.headers['Authorization'] = 'Bearer $token';
    _token = token;
  }

  /// 取得可用的教务 Cookie 后执行 [send]；教务会话失效时强制续登并重试一次。
  Future<T> _withSchoolCookie<T>(Future<T> Function(String cookie) send) async {
    final UserData? fresh = await _guard(
      _renewalFailed ? AuthService.getCookie() : AuthService.getUserData(),
    );
    if (fresh == null) _renewalFailed = true;
    // 续登失败时，本机保存的会话可能仍然有效。
    final user = fresh ?? AuthService.readStoredUserData();
    if (user == null) throw const SchoolSessionUnavailable();
    try {
      return await send(user.cookie);
    } on DioException catch (error) {
      if (error.response?.statusCode != 401 ||
          errorCode(error) == 'management_session_expired') {
        rethrow;
      }
      // fresh 为空说明刚刚续登失败，不再重复登录。
      if (fresh == null || !await _guard(AuthService.login())) {
        _renewalFailed = true;
        throw const SchoolSessionUnavailable();
      }
      final renewed = AuthService.readStoredUserData();
      if (renewed == null) throw const SchoolSessionUnavailable();
      return send(renewed.cookie);
    }
  }

  Future<T> _guard<T>(Future<T> pending) async {
    try {
      final result = await pending;
      if (!isCurrent) throw const UserKeyAccountChanged();
      return result;
    } catch (_) {
      if (!isCurrent) throw const UserKeyAccountChanged();
      rethrow;
    }
  }
}
