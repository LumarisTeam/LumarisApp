import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/basic/services/school_config_cache.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/sources/developer_source_utils.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/system/notifications/notification_service.dart';
import 'package:ios_club_app/features/system/widget_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:path_provider/path_provider.dart';

/// 系统数据源：通知、小组件、学校配置、适配仓库文件与应用文件元数据。
List<DeveloperDataSource> buildSystemSources({
  Future<Directory> Function()? documentsDirectoryResolver,
  Future<Directory> Function()? supportDirectoryResolver,
  Future<Directory> Function()? tempDirectoryResolver,
  Future<List<String>> Function()? widgetDataKeysLoader,
}) {
  final docs = documentsDirectoryResolver ?? getApplicationDocumentsDirectory;
  final support = supportDirectoryResolver ?? getApplicationSupportDirectory;
  final temp = tempDirectoryResolver ?? getTemporaryDirectory;

  return <DeveloperDataSource>[
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'system.notifications',
        section: DeveloperSection.system,
        titleKey: 'developerSourceNotifications',
        location:
            'Prefs reminder keys + flutter_local_notifications pending requests',
        readApi:
            'PrefsService + NotificationService.instance.notifications.pendingNotificationRequests',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes:
            '只读提醒配置；仅在 NotificationService 已初始化时查询待触发通知，绝不调用 initialize/ensureInitialized/调度方法。',
        platformNotes: '通知插件仅在移动端可用；未初始化时以 notLoaded 呈现。',
      ),
      handler: (_) async {
        final entries = <DeveloperRawEntry>[];
        entries.add(
          prefJsonEntry(
            id: 'course_reminder_plan',
            name: 'Course reminder plan',
            prefKey: PrefsKeys.COURSE_REMINDER_PLAN,
            transform: decodeJsonMap,
            allowUnknownFields: true,
            type: 'object',
          ),
        );
        for (final item in <(String, String, String, DeveloperReadStatus)>[
          (
            'course_reminder_schema',
            'Course reminder schema',
            PrefsKeys.COURSE_REMINDER_SCHEMA,
            DeveloperReadStatus.success,
          ),
          (
            'is_remind',
            'Reminder enabled',
            PrefsKeys.IS_REMIND,
            DeveloperReadStatus.success,
          ),
          (
            'notification_time',
            'Notification time',
            PrefsKeys.NOTIFICATION_TIME,
            DeveloperReadStatus.success,
          ),
          (
            'is_show_tomorrow',
            'Show tomorrow',
            PrefsKeys.IS_SHOW_TOMORROW,
            DeveloperReadStatus.success,
          ),
        ]) {
          final value = rawPref(item.$3);
          entries.add(
            DeveloperRawEntry(
              id: item.$1,
              name: item.$2,
              key: item.$3,
              type: 'preference',
              rawValue: value,
              status: value == null
                  ? DeveloperReadStatus.notFound
                  : DeveloperReadStatus.success,
            ),
          );
        }
        final lastRemind = prefString(PrefsKeys.LAST_REMIND_DATE);
        entries.add(
          DeveloperRawEntry(
            id: 'last_remind_date',
            name: 'Last reminder date',
            key: PrefsKeys.LAST_REMIND_DATE,
            type: 'string',
            rawValue: lastRemind,
            status: lastRemind == null
                ? DeveloperReadStatus.notFound
                : DeveloperReadStatus.success,
          ),
        );

        final service = NotificationService.instance;
        if (!service.isInit) {
          entries.add(
            const DeveloperRawEntry(
              id: 'pending_requests',
              name: 'Pending OS notifications',
              key: 'pending_notifications',
              type: 'list',
              rawValue: null,
              status: DeveloperReadStatus.notLoaded,
              errorMessage: 'NotificationService is not initialized.',
            ),
          );
        } else {
          try {
            final pending = await service.notifications
                .pendingNotificationRequests();
            final limited =
                pending.length > DeveloperCollectionLimits.maxCollectionItems;
            entries.add(
              DeveloperRawEntry(
                id: 'pending_requests',
                name: 'Pending OS notifications',
                key: 'pending_notifications',
                type: 'array',
                rawValue: <String, Object?>{
                  'count': pending.length,
                  'ids': pending
                      .map((item) => item.id)
                      .take(DeveloperCollectionLimits.maxCollectionItems)
                      .toList(growable: false),
                  'truncated': limited,
                },
                truncated: limited,
                originalCount: pending.length,
                allowUnknownFields: true,
              ),
            );
          } catch (error) {
            entries.add(
              failedEntry(
                id: 'pending_requests',
                name: 'Pending OS notifications',
                key: 'pending_notifications',
                type: 'array',
                error: error,
              ),
            );
          }
        }
        return DeveloperRawSourceResult(
          status: entries.any((entry) => entry.status.isAvailable)
              ? DeveloperReadStatus.success
              : entries.first.status,
          entries: entries,
        );
      },
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'system.widget',
        section: DeveloperSection.system,
        titleKey: 'developerSourceWidget',
        location: 'HomeWidget App Group / shared preferences keys',
        readApi:
            'HomeWidget.getWidgetData<String> for WidgetService.knownWidgetKeys',
        sensitivity: DeveloperSensitivity.personal,
        sideEffectNotes:
            '仅读取小组件数据键；不调用 WidgetService.initialize/更新/清理，不写入 App Group。',
        platformNotes: '仅 iOS/Android 小组件实现；其他平台返回 unsupported。',
      ),
      handler: (_) async {
        if (widgetDataKeysLoader == null) {
          if (kIsWeb || (!Platform.isIOS && !Platform.isAndroid)) {
            return const DeveloperRawSourceResult(
              status: DeveloperReadStatus.unsupported,
              message: 'Home widget data is only available on iOS/Android.',
            );
          }
        }
        final entries = <DeveloperRawEntry>[];
        for (final key in WidgetService.knownWidgetKeys) {
          try {
            final value = widgetDataKeysLoader != null
                ? (await widgetDataKeysLoader()).contains(key)
                      ? '<present>'
                      : null
                : await HomeWidget.getWidgetData<String>(
                    key,
                    appGroupId: Platform.isIOS
                        ? WidgetService.iOSWidgetGroupId
                        : null,
                  );
            if (value == null || value.isEmpty) {
              entries.add(
                DeveloperRawEntry(
                  id: key,
                  name: key,
                  key: key,
                  type: 'widget_data',
                  rawValue: null,
                  status: DeveloperReadStatus.notFound,
                ),
              );
            } else {
              entries.add(
                DeveloperRawEntry(
                  id: key,
                  name: key,
                  key: key,
                  type: 'widget_data',
                  rawValue: value,
                ),
              );
            }
          } catch (error) {
            entries.add(
              failedEntry(
                id: key,
                name: key,
                key: key,
                type: 'widget_data',
                error: error,
              ),
            );
          }
        }
        return DeveloperRawSourceResult(
          status: entries.any((entry) => entry.status.isAvailable)
              ? DeveloperReadStatus.success
              : entries.every(
                  (entry) => entry.status == DeveloperReadStatus.notFound,
                )
              ? DeveloperReadStatus.empty
              : entries.first.status,
          entries: entries,
        );
      },
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'system.school_config',
        section: DeveloperSection.system,
        titleKey: 'developerSourceSchoolConfig',
        location:
            'Prefs ${PrefsKeys.SCHOOL_ID}/${PrefsKeys.SCHOOL_DATA} + EduHttpClientManager',
        readApi: 'Prefs + SchoolConfigCache.read() + currentSchoolOrNull',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes: '只读学校配置与缓存，不刷新学校目录或修改客户端配置。',
      ),
      handler: (_) async {
        final entries = <DeveloperRawEntry>[];
        final schoolId = prefString(PrefsKeys.SCHOOL_ID);
        entries.add(
          DeveloperRawEntry(
            id: 'school_id',
            name: 'School id',
            key: PrefsKeys.SCHOOL_ID,
            type: 'string',
            rawValue: schoolId,
            status: schoolId == null
                ? DeveloperReadStatus.notFound
                : DeveloperReadStatus.success,
          ),
        );
        entries.add(
          prefJsonEntry(
            id: 'school_data',
            name: 'Cached school config',
            prefKey: PrefsKeys.SCHOOL_DATA,
            transform: (decoded) {
              final map = decodeJsonMap(decoded);
              try {
                return School.fromJson(map).toJson();
              } catch (_) {
                return map;
              }
            },
            type: 'object',
          ),
        );
        final active = EduHttpClientManager.currentSchoolOrNull;
        entries.add(
          DeveloperRawEntry(
            id: 'active_school',
            name: 'Active HTTP client school',
            key: 'active_school',
            type: 'object',
            rawValue: active?.toJson(),
            status: active == null
                ? DeveloperReadStatus.notLoaded
                : DeveloperReadStatus.success,
            allowUnknownFields: true,
          ),
        );
        School? cached;
        if (PrefsService.isInitialized) {
          try {
            cached = SchoolConfigCache.read();
          } catch (_) {
            cached = null;
          }
        }
        entries.add(
          DeveloperRawEntry(
            id: 'resolved_week_start_day',
            name: 'Resolved week start day',
            key: 'week_start_day',
            type: 'int',
            rawValue: cached?.weekStartDay ?? School.defaultWeekStartDay,
            allowUnknownFields: true,
          ),
        );
        return DeveloperRawSourceResult(
          status: entries.any((entry) => entry.status.isAvailable)
              ? DeveloperReadStatus.success
              : DeveloperReadStatus.empty,
          entries: entries,
        );
      },
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'system.warehouse_files',
        section: DeveloperSection.system,
        titleKey: 'developerSourceWarehouseFiles',
        location: 'Application support /warehouse/index + /warehouse/repo',
        readApi: 'File.stat + Directory.list (read-only, no downloads)',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes: '只读取本地适配仓库缓存文件元数据，不下载、不解压、不创建目录。',
        platformNotes: 'iOS 使用应用内打包资源；此处展示本地缓存路径存在性。',
      ),
      handler: (_) async {
        try {
          final base = await support();
          final index = File('${base.path}/warehouse/index/school_index.pb');
          final repoDir = Directory('${base.path}/warehouse/repo');
          final entries = <DeveloperRawEntry>[];
          entries.add(
            await _fileMetadataEntry(
              id: 'school_index',
              name: 'Warehouse index file',
              file: index,
            ),
          );
          if (await repoDir.exists()) {
            var fileCount = 0;
            var totalBytes = 0;
            await for (final entity in repoDir.list(
              recursive: true,
              followLinks: false,
            )) {
              if (entity is File) {
                fileCount++;
                if (fileCount > DeveloperCollectionLimits.maxCollectionItems) {
                  continue;
                }
                try {
                  final stat = await entity.stat();
                  totalBytes += stat.size;
                } catch (_) {
                  // 单个文件元数据读取失败不影响其他条目。
                }
              }
            }
            final truncated =
                fileCount > DeveloperCollectionLimits.maxCollectionItems;
            entries.add(
              DeveloperRawEntry(
                id: 'repository_dir',
                name: 'Warehouse repository directory',
                key: 'repository_dir',
                type: 'directory',
                rawValue: <String, Object?>{
                  'exists': true,
                  'fileCount': fileCount,
                  'totalBytes': totalBytes,
                  'truncated': truncated,
                  'countedBytesLimit': truncated
                      ? DeveloperCollectionLimits.maxCollectionItems
                      : null,
                },
                truncated: truncated,
                originalCount: fileCount,
                allowUnknownFields: true,
              ),
            );
          } else {
            entries.add(
              const DeveloperRawEntry(
                id: 'repository_dir',
                name: 'Warehouse repository directory',
                key: 'repository_dir',
                type: 'directory',
                rawValue: null,
                status: DeveloperReadStatus.notFound,
              ),
            );
          }
          return DeveloperRawSourceResult(
            status: entries.any((entry) => entry.status.isAvailable)
                ? DeveloperReadStatus.success
                : DeveloperReadStatus.notFound,
            entries: entries,
          );
        } catch (error) {
          return DeveloperRawSourceResult(
            status: DeveloperReadStatus.failed,
            message: 'Read failed: ${error.runtimeType}',
          );
        }
      },
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'system.files',
        section: DeveloperSection.system,
        titleKey: 'developerSourceFiles',
        location:
            'App documents / application support / temp directories + configured background images',
        readApi: 'path_provider + Directory.list/stat (read-only)',
        sensitivity: DeveloperSensitivity.personal,
        sideEffectNotes: '仅统计目录内文件名/大小/修改时间，不读取文件内容、不创建目录、不清理文件。',
      ),
      handler: (_) async {
        final entries = <DeveloperRawEntry>[];
        final directories = <String, Future<Directory> Function()>{
          'documents': docs,
          'support': support,
          'temp': temp,
        };
        for (final item in directories.entries) {
          try {
            final dir = await item.value();
            entries.add(await _directoryMetadataEntry(item.key, dir));
          } catch (error) {
            entries.add(
              failedEntry(
                id: item.key,
                name: item.key,
                key: item.key,
                type: 'directory',
                error: error,
              ),
            );
          }
        }
        final customBackgrounds = <String, String?>{
          'custom_background_light': prefString(
            PrefsKeys.CUSTOM_BACKGROUND_IMAGE_LIGHT,
          ),
          'custom_background_dark': prefString(
            PrefsKeys.CUSTOM_BACKGROUND_IMAGE_DARK,
          ),
          'custom_background': prefString(PrefsKeys.CUSTOM_BACKGROUND_IMAGE),
        };
        for (final item in customBackgrounds.entries) {
          final path = item.value;
          if (path == null || path.isEmpty) {
            entries.add(
              DeveloperRawEntry(
                id: item.key,
                name: item.key,
                key: item.key,
                type: 'file',
                rawValue: null,
                status: DeveloperReadStatus.notFound,
              ),
            );
            continue;
          }
          try {
            final file = File(path);
            entries.add(
              await _fileMetadataEntry(
                id: item.key,
                name: item.key,
                file: file,
              ),
            );
          } catch (error) {
            entries.add(
              failedEntry(
                id: item.key,
                name: item.key,
                key: item.key,
                type: 'file',
                error: error,
              ),
            );
          }
        }
        return DeveloperRawSourceResult(
          status: entries.any((entry) => entry.status.isAvailable)
              ? DeveloperReadStatus.success
              : DeveloperReadStatus.notFound,
          entries: entries,
        );
      },
    ),
  ];
}

Future<DeveloperRawEntry> _fileMetadataEntry({
  required String id,
  required String name,
  required File file,
}) async {
  if (!await file.exists()) {
    return DeveloperRawEntry(
      id: id,
      name: name,
      key: id,
      type: 'file',
      rawValue: <String, Object?>{'path': file.path, 'exists': false},
      status: DeveloperReadStatus.notFound,
      allowUnknownFields: true,
    );
  }
  final stat = await file.stat();
  return DeveloperRawEntry(
    id: id,
    name: name,
    key: id,
    type: 'file',
    rawValue: <String, Object?>{
      'path': file.path,
      'exists': true,
      'sizeBytes': stat.size,
      'modifiedAt': stat.modified.toIso8601String(),
    },
    updatedAt: stat.modified,
    allowUnknownFields: true,
  );
}

Future<DeveloperRawEntry> _directoryMetadataEntry(
  String id,
  Directory dir,
) async {
  if (!await dir.exists()) {
    return DeveloperRawEntry(
      id: id,
      name: id,
      key: id,
      type: 'directory',
      rawValue: <String, Object?>{'exists': false},
      status: DeveloperReadStatus.notFound,
      allowUnknownFields: true,
    );
  }
  const maxFiles = 50;
  final files = <Map<String, Object?>>[];
  var directFileCount = 0;
  var totalBytes = 0;
  await for (final entity in dir.list(followLinks: false)) {
    if (entity is File) {
      directFileCount++;
      try {
        final stat = await entity.stat();
        totalBytes += stat.size;
        if (files.length < maxFiles) {
          files.add(<String, Object?>{
            'name': entity.uri.pathSegments.last,
            'sizeBytes': stat.size,
            'modifiedAt': stat.modified.toIso8601String(),
          });
        }
      } catch (_) {
        // 单个文件元数据读取失败不影响其他条目。
      }
    }
  }
  final truncated = directFileCount > maxFiles;
  return DeveloperRawEntry(
    id: id,
    name: id,
    key: id,
    type: 'directory',
    rawValue: <String, Object?>{
      'exists': true,
      'directFileCount': directFileCount,
      'totalBytes': totalBytes,
      'files': files,
      'truncated': truncated,
      'listedFileLimit': maxFiles,
    },
    truncated: truncated,
    originalCount: directFileCount,
    allowUnknownFields: true,
  );
}
