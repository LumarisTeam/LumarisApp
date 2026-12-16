import 'dart:convert';
import 'dart:io';

import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_app_info.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:path_provider/path_provider.dart';

/// 导出文件生成结果。
class DeveloperExportResult {
  const DeveloperExportResult({
    required this.filePath,
    required this.jsonString,
    required this.exportedAt,
  });

  final String filePath;
  final String jsonString;
  final DateTime exportedAt;
}

/// 导出服务：生成带版本与来源状态的脱敏 JSON，并管理受控临时文件生命周期。
class DeveloperExportService {
  DeveloperExportService({
    Future<Directory> Function()? tempDirectoryResolver,
    Future<DeveloperAppInfo> Function()? appInfoLoader,
    DateTime Function()? now,
  }) : _tempDirectoryResolver = tempDirectoryResolver ?? getTemporaryDirectory,
       _appInfoLoader = appInfoLoader ?? loadDeveloperAppInfo,
       _now = now ?? DateTime.now;

  final Future<Directory> Function() _tempDirectoryResolver;
  final Future<DeveloperAppInfo> Function() _appInfoLoader;
  final DateTime Function() _now;

  static const int exportSchemaVersion = 1;
  static const String managedDirectoryName = 'developer_mode_exports';

  /// 获取受管理临时导出目录（不自动创建）。
  Future<Directory> managedDirectory() async {
    final base = await _tempDirectoryResolver();
    return Directory('${base.path}/$managedDirectoryName');
  }

  /// 构建脱敏导出 JSON 结构。
  ///
  /// 始终排除：
  /// - 开发者模式开关本身（`developer_mode` 偏好键）；
  /// - 个人字段临时查看原值（仅存在于内存 vault，本服务不接触）；
  /// - 凭据原文（快照中始终只有存在状态元数据）。
  Map<String, Object?> buildExport({
    required DeveloperSnapshot snapshot,
    required DeveloperAppInfo appInfo,
    DateTime? exportedAt,
  }) {
    final exported = exportedAt ?? _now();
    final sources = <Map<String, Object?>>[];
    var anyTruncated = false;

    for (final source in snapshot.sources) {
      final entries = <Map<String, Object?>>[];
      for (final entry in source.entries) {
        if (source.descriptor.id == 'storage.prefs' &&
            entry.key == PrefsKeys.DEVELOPER_MODE) {
          continue;
        }
        if (entry.key == PrefsKeys.DEVELOPER_MODE) continue;
        if (entry.truncated) anyTruncated = true;
        entries.add(<String, Object?>{
          'id': entry.id,
          'name': entry.name,
          'key': entry.key,
          'type': entry.type,
          'status': entry.status.name,
          'sensitivity': entry.sensitivity.name,
          'collectedAt': entry.collectedAt.toIso8601String(),
          'updatedAt': entry.updatedAt?.toIso8601String(),
          'truncated': entry.truncated,
          'originalSize': entry.originalSize,
          'originalCount': entry.originalCount,
          'sizeBytes': entry.sizeBytes,
          'credentialKey': entry.credentialKey,
          'errorMessage': entry.errorMessage,
          'value': entry.value,
        });
      }
      if (source.truncated) anyTruncated = true;
      sources.add(<String, Object?>{
        'id': source.descriptor.id,
        'section': source.descriptor.section.name,
        'titleKey': source.descriptor.titleKey,
        'location': source.descriptor.location,
        'readApi': source.descriptor.readApi,
        'sensitivity': source.descriptor.sensitivity.name,
        'status': source.status.name,
        'collectedAt': source.collectedAt.toIso8601String(),
        'updatedAt': source.updatedAt?.toIso8601String(),
        'truncated': source.truncated,
        'originalCount': source.originalCount,
        'originalSize': source.originalSize,
        'failedEntryCount': source.failedEntryCount,
        'message': source.message,
        'entries': entries,
      });
    }

    return <String, Object?>{
      'schemaVersion': exportSchemaVersion,
      'exportedAt': exported.toIso8601String(),
      'app': <String, Object?>{
        'name': appInfo.appName,
        'version': appInfo.version,
        'buildNumber': appInfo.buildNumber,
        'platform': appInfo.platform,
      },
      'snapshot': <String, Object?>{
        'schemaVersion': snapshot.schemaVersion,
        'collectedAt': snapshot.collectedAt.toIso8601String(),
        'sessionEpoch': snapshot.sessionEpoch,
        'loginMode': snapshot.loginMode,
        'schoolKey': snapshot.schoolKey,
      },
      'truncation': <String, Object?>{
        'truncated': anyTruncated,
        'note': anyTruncated
            ? '部分条目因大小或数量超过上限被截断，originalSize/originalCount 记录原始规模。'
            : '无截断。',
      },
      'sources': sources,
    };
  }

  /// 校验上下文与模式开关后写入受管理临时文件；失败清理半成品。
  Future<DeveloperExportResult> exportToFile({
    required DeveloperSnapshot snapshot,
    required bool Function() isEnabled,
  }) async {
    _validateContext(snapshot, isEnabled);
    final appInfo = await _appInfoLoader();
    _validateContext(snapshot, isEnabled);

    final exportedAt = _now();
    final payload = buildExport(
      snapshot: snapshot,
      appInfo: appInfo,
      exportedAt: exportedAt,
    );
    final jsonString = const JsonEncoder.withIndent('  ').convert(payload);

    final directory = await managedDirectory();
    await directory.create(recursive: true);
    final fileName =
        'developer_export_${exportedAt.millisecondsSinceEpoch}.json';
    final target = File('${directory.path}/$fileName');
    final temp = File('${target.path}.tmp');

    try {
      _validateContext(snapshot, isEnabled);
      await temp.writeAsString(jsonString, flush: true);
      _validateContext(snapshot, isEnabled);
      await temp.rename(target.path);
    } catch (_) {
      try {
        if (await temp.exists()) {
          await temp.delete();
        }
      } catch (_) {
        // 清理失败不覆盖原始错误。
      }
      rethrow;
    }

    return DeveloperExportResult(
      filePath: target.path,
      jsonString: jsonString,
      exportedAt: exportedAt,
    );
  }

  void _validateContext(DeveloperSnapshot snapshot, bool Function() isEnabled) {
    if (!isEnabled()) {
      throw StateError('developer_mode_disabled');
    }
    final current = DeveloperCollectionContext.capture();
    if (current.contextKey != snapshot.contextKey) {
      throw StateError('context_changed');
    }
  }

  /// 清理受管理临时目录中的导出文件（关闭模式或下次启动时调用）。
  ///
  /// 仅删除受管理目录内的文件；用户另行保存到其他位置的文件不受影响。
  Future<void> cleanupManagedFiles({Directory? directoryOverride}) async {
    try {
      final directory = directoryOverride ?? await managedDirectory();
      if (!await directory.exists()) return;
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File) {
          try {
            await entity.delete();
          } catch (_) {
            // 单个文件删除失败不阻断其他文件清理。
          }
        }
      }
    } catch (_) {
      // 目录不可用时静默跳过，不影响启动或关闭流程。
    }
  }
}
