import 'dart:convert';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/login_mode_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

/// 开发者模式数据分区。
enum DeveloperSection {
  overview,
  business,
  runtime,
  storage,
  session,
  system,
  logs,
}

/// 数据敏感级别。
enum DeveloperSensitivity { public, personal, credential }

/// 数据源读取状态，区分成功、合法空集合、未加载、不存在、失败与平台不支持。
enum DeveloperReadStatus {
  success,
  empty,
  notLoaded,
  notFound,
  failed,
  unsupported,
}

extension DeveloperReadStatusX on DeveloperReadStatus {
  bool get isAvailable =>
      this == DeveloperReadStatus.success || this == DeveloperReadStatus.empty;
}

/// 数据源静态描述（用于覆盖清单与列表展示）。
class DeveloperSourceDescriptor {
  const DeveloperSourceDescriptor({
    required this.id,
    required this.section,
    required this.titleKey,
    required this.location,
    required this.readApi,
    required this.sensitivity,
    this.sideEffectNotes = '',
    this.platformNotes = '',
  });

  final String id;
  final DeveloperSection section;
  final String titleKey;
  final String location;
  final String readApi;
  final DeveloperSensitivity sensitivity;
  final String sideEffectNotes;
  final String platformNotes;
}

/// 来源层采集出的原始条目，必须经统一脱敏服务后才能发布到快照。
class DeveloperRawEntry {
  const DeveloperRawEntry({
    required this.id,
    required this.name,
    this.key,
    this.type,
    required this.rawValue,
    this.status = DeveloperReadStatus.success,
    this.sensitivity = DeveloperSensitivity.public,
    this.updatedAt,
    this.errorMessage,
    this.truncated = false,
    this.originalSize,
    this.originalCount,
    this.credentialKey,
    this.meta = const <String, Object?>{},
    this.allowUnknownFields = false,
  });

  final String id;
  final String name;
  final String? key;
  final String? type;
  final Object? rawValue;
  final DeveloperReadStatus status;
  final DeveloperSensitivity sensitivity;
  final DateTime? updatedAt;
  final String? errorMessage;
  final bool truncated;
  final int? originalSize;
  final int? originalCount;

  /// 非空时表示该条目为凭据存在状态元数据，单项查看通过只读凭据读取器按需读取。
  final String? credentialKey;

  final Map<String, Object?> meta;

  /// 仅用于应用自身受信任的已知结构（运行时摘要/已知设置 JSON），允许未知键透传。
  /// 凭据与敏感字段规则仍然优先执行。
  final bool allowUnknownFields;
}

/// 来源层采集结果。
class DeveloperRawSourceResult {
  const DeveloperRawSourceResult({
    required this.status,
    this.entries = const <DeveloperRawEntry>[],
    this.message,
    this.updatedAt,
    this.truncated = false,
    this.originalCount,
    this.originalSize,
  });

  final DeveloperReadStatus status;
  final List<DeveloperRawEntry> entries;
  final String? message;
  final DateTime? updatedAt;
  final bool truncated;
  final int? originalCount;
  final int? originalSize;
}

/// 数据源接口：实现必须是同步本地读取或只读异步接口，禁止触发业务请求/迁移/写入。
abstract class DeveloperDataSource {
  DeveloperSourceDescriptor get descriptor;

  Future<DeveloperRawSourceResult> collect(DeveloperCollectionContext context);
}

/// 采集会话上下文（登录代际、学号、学校、登录方式）。
class DeveloperCollectionContext {
  const DeveloperCollectionContext({
    required this.epoch,
    required this.studentId,
    required this.persistedStudentId,
    required this.schoolKey,
    required this.loginMode,
  });

  static DeveloperCollectionContext capture() {
    final school = EduHttpClientManager.currentSchoolOrNull;
    String schoolKey;
    if (school != null) {
      schoolKey = '${school.code}@${school.website}';
    } else {
      final schoolId = _readPersistedSchoolId();
      schoolKey = schoolId.isEmpty ? '' : 'school_id:$schoolId';
    }
    final persistedId = _readPersistedStudentId();
    return DeveloperCollectionContext(
      epoch: AuthSessionGuard.epoch,
      studentId: persistedId,
      persistedStudentId: persistedId,
      schoolKey: schoolKey,
      loginMode: LoginModeService.current.name,
    );
  }

  final int epoch;
  final String studentId;
  final String persistedStudentId;
  final String schoolKey;
  final String loginMode;

  String get contextKey =>
      '$epoch|${_stableDigest(studentId)}|$schoolKey|$loginMode';

  bool get isCurrent {
    final current = capture();
    return current.contextKey == contextKey &&
        current.persistedStudentId == persistedStudentId;
  }

  static String _stableDigest(String input) {
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    for (final byte in utf8.encode(input)) {
      h1 = ((h1 ^ byte) * 0x01000193) & 0xffffffff;
      h2 = ((h2 ^ byte) * 0x85ebca6b) & 0xffffffff;
    }
    return h1.toRadixString(16).padLeft(8, '0') +
        h2.toRadixString(16).padLeft(8, '0');
  }

  static String _readPersistedSchoolId() {
    if (!PrefsService.isInitialized) return '';
    final raw = PrefsService.instance.getString(PrefsKeys.SCHOOL_ID);
    return raw ?? '';
  }

  static String _readPersistedStudentId() {
    if (!PrefsService.isInitialized) return '';
    final raw = PrefsService.instance.getString(PrefsKeys.USER_DATA);
    if (raw == null || raw.isEmpty) return '';
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final id = decoded['studentId'];
        if (id is String) return id;
      }
    } catch (_) {
      // 损坏的本地会话文本按空身份处理，不影响上下文比较。
    }
    return '';
  }
}

/// 已脱敏条目：值可直接用于列表、详情、搜索、复制与导出。
class DeveloperDataEntry {
  const DeveloperDataEntry({
    required this.id,
    required this.sourceId,
    required this.name,
    this.key,
    this.type,
    required this.value,
    this.status = DeveloperReadStatus.success,
    this.sensitivity = DeveloperSensitivity.public,
    required this.collectedAt,
    this.updatedAt,
    this.errorMessage,
    this.truncated = false,
    this.originalSize,
    this.originalCount,
    this.sizeBytes = 0,
    this.revealablePaths = const <String>[],
    this.credentialKey,
    this.meta = const <String, Object?>{},
  });

  final String id;
  final String sourceId;
  final String name;
  final String? key;
  final String? type;
  final Object? value;
  final DeveloperReadStatus status;
  final DeveloperSensitivity sensitivity;
  final DateTime collectedAt;
  final DateTime? updatedAt;
  final String? errorMessage;
  final bool truncated;
  final int? originalSize;
  final int? originalCount;
  final int sizeBytes;
  final List<String> revealablePaths;
  final String? credentialKey;
  final Map<String, Object?> meta;

  bool get isCredentialMetadata => credentialKey != null;

  int? get itemCount {
    final current = value;
    if (current is List) return current.length;
    if (current is Map) return current.length;
    return null;
  }
}

/// 单个数据源采集结果（已脱敏）。
class DeveloperSourceResult {
  DeveloperSourceResult({
    required this.descriptor,
    required this.status,
    List<DeveloperDataEntry> entries = const <DeveloperDataEntry>[],
    required this.collectedAt,
    this.message,
    this.updatedAt,
    this.truncated = false,
    this.originalCount,
    this.originalSize,
  }) : entries = List<DeveloperDataEntry>.unmodifiable(entries);

  final DeveloperSourceDescriptor descriptor;
  final DeveloperReadStatus status;
  final List<DeveloperDataEntry> entries;
  final DateTime collectedAt;
  final String? message;
  final DateTime? updatedAt;
  final bool truncated;
  final int? originalCount;
  final int? originalSize;

  int get failedEntryCount => entries
      .where((entry) => entry.status == DeveloperReadStatus.failed)
      .length;

  bool get hasFailure =>
      status == DeveloperReadStatus.failed || failedEntryCount > 0;
}

/// 不可变诊断快照。
class DeveloperSnapshot {
  DeveloperSnapshot({
    required this.schemaVersion,
    required this.contextKey,
    required this.collectedAt,
    required this.sessionEpoch,
    required this.schoolKey,
    required this.loginMode,
    List<DeveloperSourceResult> sources = const <DeveloperSourceResult>[],
  }) : sources = List<DeveloperSourceResult>.unmodifiable(sources);

  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String contextKey;
  final DateTime collectedAt;
  final int sessionEpoch;
  final String schoolKey;
  final String loginMode;
  final List<DeveloperSourceResult> sources;

  Iterable<DeveloperDataEntry> get allEntries =>
      sources.expand((source) => source.entries);

  DeveloperSourceResult? sourceById(String id) {
    for (final source in sources) {
      if (source.descriptor.id == id) return source;
    }
    return null;
  }

  bool get hasTruncation => sources.any(
    (source) =>
        source.truncated || source.entries.any((entry) => entry.truncated),
  );
}

/// 采集限制：大集合与长文本明确截断并记录原始规模。
class DeveloperCollectionLimits {
  const DeveloperCollectionLimits._();

  static const int maxEntriesPerSource = 500;
  static const int maxCollectionItems = 200;
  static const int maxMapEntries = 200;
  static const int maxDepth = 12;
  static const int maxStringLength = 16384;
  static const int maxJsonParseLength = 262144;
  static const int maxLogBytes = 32768;
}

/// 采集输出：包含发布后的快照，或本轮因上下文变化/乱序被丢弃的标记。
class DeveloperCollectionOutcome {
  const DeveloperCollectionOutcome({
    required this.snapshot,
    required this.discarded,
  });

  const DeveloperCollectionOutcome.discarded()
    : snapshot = null,
      discarded = true;

  final DeveloperSnapshot? snapshot;
  final bool discarded;
}
