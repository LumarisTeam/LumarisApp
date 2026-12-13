import 'dart:async';
import 'dart:convert';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/login_mode_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

/// 教务持久化写入与请求合并使用的会话上下文快照。
///
/// 将登录代次、学号、学校、登录模式打包为不可变值，在异步请求开始时捕获、
/// 临写前与返回后重新核对，阻止超时晚到、登出或切学校后的过期数据回写。
class EducationSessionContext {
  const EducationSessionContext({
    required this.epoch,
    required this.studentId,
    required this.persistedStudentId,
    required this.schoolKey,
    required this.loginMode,
  });

  final int epoch;
  final String studentId;
  final String persistedStudentId;
  final String schoolKey;
  final String loginMode;

  /// 用于并发请求合并的隔离键。
  String get cacheKey => '$epoch|$studentId|$schoolKey|$loginMode';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EducationSessionContext &&
        other.epoch == epoch &&
        other.studentId == studentId &&
        other.persistedStudentId == persistedStudentId &&
        other.schoolKey == schoolKey &&
        other.loginMode == loginMode;
  }

  @override
  int get hashCode =>
      Object.hash(epoch, studentId, persistedStudentId, schoolKey, loginMode);
}

/// 教务存储写入串行锁与上下文守卫。
///
/// 1. 串行化课程/忽略/时间写入与登出清理，避免写入与清场交错。
/// 2. 维护单调递增的数据版本号 [dataVersion]，用于请求合并键与缓存失效。
class EducationWriteGuard {
  EducationWriteGuard._();

  static Future<void> _serialTail = Future<void>.value();
  static int _dataVersion = 0;

  /// 当前数据版本（课程、自定义、忽略、作息或清理变化时递增）。
  static int get dataVersion => _dataVersion;

  /// 递增数据版本，使旧版本的并发合并与缓存自然失效。
  static int bumpDataVersion() {
    _dataVersion++;
    return _dataVersion;
  }

  /// 捕获当前会话上下文。
  static EducationSessionContext capture({String? studentIdOverride}) {
    final school = EduHttpClientManager.currentSchoolOrNull;
    final schoolKey = school == null ? '' : '${school.code}@${school.website}';
    final persistedId = _readPersistedStudentId();
    return EducationSessionContext(
      epoch: AuthSessionGuard.epoch,
      studentId: studentIdOverride ?? persistedId,
      persistedStudentId: persistedId,
      schoolKey: schoolKey,
      loginMode: LoginModeService.current.name,
    );
  }

  /// 校验 [captured] 是否仍对应当前活跃会话、学校与登录模式。
  static bool isCurrent(EducationSessionContext captured) {
    if (!AuthSessionGuard.isCurrent(captured.epoch)) {
      return false;
    }

    final school = EduHttpClientManager.currentSchoolOrNull;
    final currentSchoolKey = school == null
        ? ''
        : '${school.code}@${school.website}';
    if (currentSchoolKey != captured.schoolKey) {
      return false;
    }

    if (LoginModeService.current.name != captured.loginMode) {
      return false;
    }

    final currentPersistedId = _readPersistedStudentId();
    if (currentPersistedId != captured.persistedStudentId) {
      return false;
    }

    return true;
  }

  /// 在串行锁内执行存储写入或清理操作，防止并发写入与登出清理交错。
  static Future<T> runSerialized<T>(Future<T> Function() action) {
    final previous = _serialTail;
    final completer = Completer<void>();
    _serialTail = completer.future;

    return previous.then((_) => action()).whenComplete(() {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
  }

  /// 在串行锁内带上下文校验执行写入；若上下文已过期则跳过写入并返回 false。
  static Future<bool> runGuardedWrite(
    EducationSessionContext captured,
    Future<void> Function() writeAction,
  ) {
    return runSerialized<bool>(() async {
      if (!isCurrent(captured)) {
        return false;
      }
      await writeAction();
      return true;
    });
  }

  static String _readPersistedStudentId() {
    final raw = PrefsService.instance.getString(PrefsKeys.USER_DATA);
    if (raw == null || raw.isEmpty) return '';
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final id = decoded['studentId'];
        if (id is String) return id;
      }
    } catch (_) {
      // 忽略损坏的本地会话文本，由上层按空身份处理
    }
    return '';
  }
}
