import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/auth_service.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/education_cache_service.dart';
import 'package:ios_club_app/features/education/services/education_logout_service.dart';
import 'package:ios_club_app/features/education/services/user_key_sync_service.dart';
import 'package:ios_club_app/features/education/services/warehouse_import_store.dart';
import 'package:ios_club_app/features/user_keys/key_expiry_reminders.dart';
import 'package:ios_club_app/features/user_keys/user_key_client.dart';
import 'package:ios_club_app/features/user_keys/user_key_copy_store.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

final userStoreProvider = NotifierProvider<UserStore, UserState>(UserStore.new);

class UserStore extends Notifier<UserState> {
  @override
  UserState build() {
    AuthSessionGuard.renewal.addListener(_refreshRenewedSession);
    ref.onDispose(
      () => AuthSessionGuard.renewal.removeListener(_refreshRenewedSession),
    );
    Future<void>.microtask(_loadUserData);
    return const UserState();
  }

  bool get isLogin => state.isLogin;
  UserData? get userData => state.userData;

  Future<void> _loadUserData() async {
    final prefs = PrefsService.instance;
    final String? userDataString = prefs.getString(PrefsKeys.USER_DATA);

    if (userDataString != null) {
      try {
        final userDataMap = Map<String, dynamic>.from(
          jsonDecode(userDataString) as Map,
        );
        final userData = UserData.fromJson(userDataMap);
        if (userData.studentId.isEmpty ||
            userData.studentId == '/student/login') {
          await prefs.remove(PrefsKeys.USER_DATA);
        } else {
          state = state.copyWith(userData: userData, isLogin: true);
          await _clearImportedTimetable();
        }
      } catch (_) {
        await _clearUserData();
      }
    }
  }

  /// 静默续登后更新内存中的会话。
  ///
  /// 同一学生只替换数据，不当作身份变化；学籍标识变了才通知各页面重新加载。
  void _refreshRenewedSession() {
    final current = state.userData;
    if (!state.isLogin || current == null) return;
    final renewed = AuthService.readStoredUserData();
    if (renewed == null) return;

    state = state.copyWith(userData: renewed);
    if (!_isSameStudent(current, renewed)) {
      AuthSessionGuard.notifyIdentityChanged();
    }
  }

  static bool _isSameStudent(UserData a, UserData b) =>
      UserKeyClient.subjectOf(a.studentId) ==
      UserKeyClient.subjectOf(b.studentId);

  Future<void> setUserData(UserData userData) async {
    final previous = state.userData;
    state = state.copyWith(userData: userData, isLogin: true);
    AuthSessionGuard.notifyIdentityChanged();
    unawaited(
      _syncUserKeys(
        userData,
        switchedAccount:
            previous != null && !_isSameStudent(previous, userData),
      ),
    );
    await _clearImportedTimetable();
  }

  Future<void> _syncUserKeys(
    UserData userData, {
    required bool switchedAccount,
  }) async {
    final service = ref.read(userKeySyncServiceProvider);
    final revision = AuthSessionGuard.revision.value;
    if (switchedAccount) await _cancelKeyReminders();
    if (revision != AuthSessionGuard.revision.value) return;
    await service.syncIfAuthorized(userData, force: true);
  }

  Future<void> _cancelKeyReminders() async {
    try {
      await KeyExpiryReminderService.device.cancelAll();
    } catch (e) {
      AppLogger.warning('取消密钥到期提醒失败', error: e);
    }
  }

  /// 登录后改用学校服务端的作息/学期数据，清理游客的适配仓库导入状态。
  Future<void> _clearImportedTimetable() async {
    TimeService.clearImportedTable();
    await WarehouseImportStore.clear();
  }

  Future<void> _clearUserData() async {
    // 先让所有在途登录结果失效，再删除本地数据，避免竞态下被重新写回。
    AuthSessionGuard.invalidate();
    state = state.copyWith(userData: null, isLogin: false);

    final prefs = PrefsService.instance;

    await prefs.remove(PrefsKeys.USER_DATA);
    await prefs.remove(PrefsKeys.USERNAME);
    await prefs.remove(PrefsKeys.PASSWORD);
    await prefs.remove(PrefsKeys.COURSE_LAST_FETCH_TIME);
    await prefs.remove(PrefsKeys.EXAM_DATA);
    await prefs.remove(PrefsKeys.INFO_DATA);
    await prefs.remove(PrefsKeys.COURSE_DATA);

    await _deleteCredential(PrefsKeys.USERNAME);
    await _deleteCredential(PrefsKeys.PASSWORD);

    await EducationCacheService.clearEduCache();
    await EducationLogoutService.clearAccountArtifacts();
  }

  /// 删除安全存储凭证。
  ///
  /// 失败时重试一次并明确记录，避免登出后残留凭证让后台任务静默重登。
  Future<void> _deleteCredential(String key) async {
    final storage = SecureStorageService.instance;

    if (await storage.delete(key: key)) {
      return;
    }
    if (await storage.delete(key: key)) {
      return;
    }

    AppLogger.warning('登出时删除安全存储凭证失败: $key');
  }

  Future<void> logout({bool removeKeyCopies = false}) async {
    final user = state.userData;
    final school = EduHttpClientManager.currentSchoolOrNull;
    AuthSessionGuard.invalidate();
    if (removeKeyCopies && user != null && school != null) {
      await UserKeyCopyStore.removeAccount(
        Uri.parse(school.website).origin,
        UserKeyClient.subjectOf(user.studentId),
      );
    }
    await _cancelKeyReminders();
    await _clearUserData();
  }
}
