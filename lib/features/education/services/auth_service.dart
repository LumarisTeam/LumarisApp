import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/features/education/apis/login_api.dart';
import 'package:ios_club_app/features/education/models/login_method.dart';
import 'package:ios_club_app/features/education/models/login_mode.dart';
import 'package:ios_club_app/features/education/models/login_response.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/login_method_service.dart';
import 'package:ios_club_app/features/education/services/login_mode_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

class AuthService {
  static final Map<int, Future<bool>> _logins = {};

  static Future<void> migrateCredentials() async {
    final prefs = PrefsService.instance;
    final secureStorage = SecureStorageService.instance;
    final epoch = AuthSessionGuard.epoch;

    final username = prefs.getString(PrefsKeys.USERNAME);
    final password = prefs.getString(PrefsKeys.PASSWORD);

    if (username != null && username.isNotEmpty) {
      await _migrateCredential(
        key: PrefsKeys.USERNAME,
        value: username,
        storage: secureStorage,
        epoch: epoch,
      );
    }

    if (password != null && password.isNotEmpty) {
      await _migrateCredential(
        key: PrefsKeys.PASSWORD,
        value: password,
        storage: secureStorage,
        epoch: epoch,
      );
    }

    final paymentNum = prefs.getString(PrefsKeys.PAYMENT_NUM);
    if (paymentNum != null && paymentNum.isNotEmpty) {
      final saved = await secureStorage.write(
        key: PrefsKeys.PAYMENT_NUM,
        value: paymentNum,
      );
      if (saved) {
        await prefs.remove(PrefsKeys.PAYMENT_NUM);
      }
    }
  }

  /// 迁移单个凭证，并防止迁移期间用户登出后凭证被写回。
  static Future<void> _migrateCredential({
    required String key,
    required String value,
    required SecureStorageService storage,
    required int epoch,
  }) async {
    if (!AuthSessionGuard.isCurrent(epoch)) {
      return;
    }

    final saved = await storage.write(key: key, value: value);

    if (!AuthSessionGuard.isCurrent(epoch)) {
      // 迁移期间会话已被清空，撤销刚写入的凭证。
      await storage.delete(key: key);
      return;
    }

    if (saved) {
      await PrefsService.instance.remove(key);
    }
  }

  /// 使用表单里的账号密码登录。
  ///
  /// [mode] 由登录页传入；登录成功后记录，供后续请求的 `x-loginMode` 头使用。
  static Future<bool> loginFromData(
    String username,
    String password, {
    LoginMode? mode,
  }) async {
    if (username.isEmpty || password.isEmpty) {
      return false;
    }

    final epoch = AuthSessionGuard.epoch;
    final response = await LoginApi.login(username, password, mode: mode);
    if (response.success != true) {
      return false;
    }

    if (mode != null) {
      await LoginModeService.save(mode);
    }

    final persisted = await _persistUserData(
      jsonEncode(response.toJson()),
      epoch,
    );
    if (persisted) {
      await LoginMethodService.save(LoginMethod.password);
    }
    return persisted;
  }

  /// 用 WebView 统一身份认证换回的 Cookie 写入登录态。
  ///
  /// WebView 方案不保存密码：成功后清掉历史遗留的 `PASSWORD`，只保留学号
  /// 用于资料页/校园卡/侧边栏显示。
  static Future<bool> loginWithWebView({
    required String studentId,
    required String cookie,
  }) async {
    final normalizedStudentId = studentId.trim();
    final normalizedCookie = cookie.trim();
    if (normalizedStudentId.isEmpty || normalizedCookie.isEmpty) {
      return false;
    }

    final epoch = AuthSessionGuard.epoch;
    final response = LoginResponse(
      success: true,
      studentId: normalizedStudentId,
      cookie: normalizedCookie,
    );
    final persisted = await _persistUserData(
      jsonEncode(response.toJson()),
      epoch,
    );
    if (!persisted) {
      return false;
    }

    await LoginModeService.save(LoginMode.undergraduate);
    await LoginMethodService.save(LoginMethod.webview);
    await _saveWebViewIdentity(normalizedStudentId);
    return true;
  }

  static Future<void> _saveWebViewIdentity(String studentId) async {
    try {
      final prefs = PrefsService.instance;
      final secureStorage = SecureStorageService.instance;

      // 资料页 / macOS 侧边栏会优先读安全存储，两边都写避免显示旧账号。
      await prefs.setString(PrefsKeys.USERNAME, studentId);
      await secureStorage.write(key: PrefsKeys.USERNAME, value: studentId);

      // WebView 会话不需要密码，顺手清理旧版本遗留的密码。
      await prefs.remove(PrefsKeys.PASSWORD);
      await secureStorage.delete(key: PrefsKeys.PASSWORD);
    } catch (e, stackTrace) {
      // 学号展示失败不能影响登录本身。
      AppLogger.error('保存 WebView 登录账号信息失败', error: e, stackTrace: stackTrace);
    }
  }

  static Future<bool> login() async {
    // WebView 会话没有保存密码，无法静默重登；由 401 的会话过期提示引导用户
    // 重新完成学校认证。
    if (LoginMethodService.current == LoginMethod.webview) {
      return false;
    }

    final epoch = AuthSessionGuard.epoch;
    final existing = _logins[epoch];
    if (existing != null) return existing;

    final login = _login(epoch);
    _logins[epoch] = login;
    try {
      return await login;
    } finally {
      _logins.remove(epoch);
    }
  }

  static Future<bool> _login(int epoch) async {
    try {
      final secureStorage = SecureStorageService.instance;

      await migrateCredentials();
      if (!AuthSessionGuard.isCurrent(epoch)) {
        return false;
      }

      final String? username = await secureStorage.read(
        key: PrefsKeys.USERNAME,
      );
      final String? password = await secureStorage.read(
        key: PrefsKeys.PASSWORD,
      );

      if (username == null || password == null) {
        return false;
      }
      if (username.isEmpty || password.isEmpty) {
        return false;
      }
      if (!AuthSessionGuard.isCurrent(epoch)) {
        return false;
      }

      final response = await LoginApi.login(
        username,
        password,
        renewSession: true,
      );
      if (response.success != true) {
        return false;
      }
      if (!await _credentialsStillMatch(
        secureStorage: secureStorage,
        username: username,
        password: password,
        epoch: epoch,
      )) {
        return false;
      }

      return await _persistUserData(jsonEncode(response.toJson()), epoch);
    } catch (e, stackTrace) {
      AppLogger.error('登录失败', error: e, stackTrace: stackTrace);
    }

    return false;
  }

  /// 校验登录期间凭证是否仍存在。
  ///
  /// 后台任务运行在独立 isolate 中，静态代际号不共享；登出会删除
  /// SecureStorage 凭证，因此读取 Keychain 可以跨 isolate 识别登出。
  static Future<bool> _credentialsStillMatch({
    required SecureStorageService secureStorage,
    required String username,
    required String password,
    required int epoch,
  }) async {
    if (!AuthSessionGuard.isCurrent(epoch)) {
      return false;
    }

    final currentUsername = await secureStorage.read(key: PrefsKeys.USERNAME);
    final currentPassword = await secureStorage.read(key: PrefsKeys.PASSWORD);

    if (currentUsername == username && currentPassword == password) {
      return true;
    }

    AppLogger.info('登录期间凭证已被清除，丢弃过期的登录结果');
    return false;
  }

  /// 写入登录态。
  ///
  /// 写入前后都校验代际：登出发生在网络请求期间时丢弃结果；发生在写入
  /// 期间时回滚刚写入的 key。
  static Future<bool> _persistUserData(String json, int epoch) async {
    if (!AuthSessionGuard.isCurrent(epoch)) {
      AppLogger.info('登录会话已失效，丢弃过期的登录结果');
      return false;
    }

    final prefs = PrefsService.instance;
    await prefs.setString(PrefsKeys.USER_DATA, json);
    await prefs.setInt(
      PrefsKeys.LAST_FETCH_TIME,
      DateTime.now().millisecondsSinceEpoch,
    );

    if (!AuthSessionGuard.isCurrent(epoch)) {
      await prefs.remove(PrefsKeys.USER_DATA);
      await prefs.remove(PrefsKeys.LAST_FETCH_TIME);
      AppLogger.info('登录会话在写入期间失效，已回滚登录态');
      return false;
    }

    return true;
  }

  static Future<UserData?> getUserData() async {
    // WebView 会话的 Cookie 是否有效交给服务端 401 判断，不再使用
    // 「20 分钟后强制密码重登」的门槛。
    if (LoginMethodService.current == LoginMethod.webview) {
      return _readStoredUserData();
    }

    final cachedData = await getCookie();
    if (cachedData is UserData) {
      return cachedData;
    }

    final loginSuccess = await login();
    if (!loginSuccess) {
      return null;
    }

    final freshData = await getCookie();
    if (freshData is UserData) {
      return freshData;
    }

    throw const FormatException(
      'Cookie data is invalid after successful login',
    );
  }

  /// 直接读取本地保存的 WebView 会话，不做时间门槛。
  static Future<UserData?> _readStoredUserData() async {
    try {
      final jsonString = PrefsService.instance.getString(PrefsKeys.USER_DATA);
      if (jsonString == null || jsonString.isEmpty) {
        return null;
      }

      final data = UserData.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonString) as Map),
      );
      if (data.studentId.isEmpty ||
          data.studentId == '/student/login' ||
          data.cookie.isEmpty) {
        return null;
      }
      return data;
    } catch (e, stackTrace) {
      AppLogger.error('读取本地登录态失败', error: e, stackTrace: stackTrace);
      return null;
    }
  }

  static Future<UserData?> getCookie() async {
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final prefs = PrefsService.instance;
      final lastFetchTime = prefs.getInt(PrefsKeys.LAST_FETCH_TIME);
      if (lastFetchTime == null || now - lastFetchTime > 1000 * 60 * 20) {
        return null;
      }

      final String? jsonString = prefs.getString(PrefsKeys.USER_DATA);
      if (jsonString != null) {
        return UserData.fromJson(jsonDecode(jsonString));
      }
    } catch (e, stackTrace) {
      AppLogger.error('读取本地数据失败', error: e, stackTrace: stackTrace);
    }

    return null;
  }
}
