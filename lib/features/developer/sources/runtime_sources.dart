import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/core/utils/request_cache.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_state_observer.dart';
import 'package:ios_club_app/features/developer/sources/developer_source_utils.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/education_write_guard.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/login_mode_service.dart';
import 'package:ios_club_app/features/education/services/warehouse_repo_service.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/features/system/widget_service.dart';

/// 运行时数据源：只读被动观察的 Store、进程内静态缓存与仓库加载状态。
List<DeveloperDataSource> buildRuntimeSources() {
  return <DeveloperDataSource>[
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'runtime.stores',
        section: DeveloperSection.runtime,
        titleKey: 'developerSourceStores',
        location: 'Riverpod ProviderContainer (observed)',
        readApi: 'DeveloperProviderObservation.snapshotObservedStores()',
        sensitivity: DeveloperSensitivity.personal,
        sideEffectNotes:
            '仅读取已挂载 ProviderObserver 记录的值；不读取/刷新 Provider，不触发网络或仓库加载。',
      ),
      handler: (_) async {
        final observed = DeveloperProviderObservation.instance
            .snapshotObservedStores();
        if (observed.isEmpty) {
          return const DeveloperRawSourceResult(
            status: DeveloperReadStatus.notLoaded,
            message: 'No observed provider state in this process yet.',
          );
        }
        final entries = observed
            .map(
              (store) => DeveloperRawEntry(
                id: store.key,
                name: store.title,
                key: store.key,
                type: 'object',
                rawValue: store.toJson(),
                updatedAt: store.observedAt,
                allowUnknownFields: true,
              ),
            )
            .toList(growable: false);
        return DeveloperRawSourceResult(
          status: DeveloperReadStatus.success,
          entries: entries,
          updatedAt: observed
              .map((store) => store.observedAt)
              .fold<DateTime?>(
                null,
                (latest, value) =>
                    latest == null || value.isAfter(latest) ? value : latest,
              ),
        );
      },
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'runtime.static_caches',
        section: DeveloperSection.runtime,
        titleKey: 'developerSourceStaticCaches',
        location: 'process singleton caches',
        readApi:
            'TimeService / TaskExecutor.diagnosticCacheSummary / guards / feature singletons',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes: '只读取进程内已存在的内存摘要，不调用任何初始化或刷新方法。',
      ),
      handler: (_) async {
        final tables = TimeService.tables
            .map(
              (table) => <String, Object?>{
                'campusName': table.campusName,
                'timeRange': table.timeRange,
                'start': table.start,
                'end': table.end,
              },
            )
            .toList(growable: false);
        final summary = TaskExecutor.diagnosticCacheSummary.toJson();
        final school = EduHttpClientManager.currentSchoolOrNull;
        final entries = <DeveloperRawEntry>[
          DeveloperRawEntry(
            id: 'time_service',
            name: 'TimeService',
            key: 'TimeService',
            type: 'object',
            rawValue: <String, Object?>{
              'tableCount': tables.length,
              'isUsingRemoteTables': TimeService.isUsingRemoteTables,
              'isUsingImportedTable': TimeService.isUsingImportedTable,
              'defaultCampusName': TimeService.defaultCampusName,
              'tables': tables,
            },
            allowUnknownFields: true,
          ),
          DeveloperRawEntry(
            id: 'task_executor',
            name: 'TaskExecutor cache summary',
            key: 'TaskExecutor',
            type: 'object',
            rawValue: summary,
            allowUnknownFields: true,
          ),
          DeveloperRawEntry(
            id: 'guards',
            name: 'Session and write guards',
            key: 'guards',
            type: 'object',
            rawValue: <String, Object?>{
              'authSessionEpoch': AuthSessionGuard.epoch,
              'educationDataVersion': EducationWriteGuard.dataVersion,
              'loginMode': LoginModeService.current.name,
              'loginModeHeader': LoginModeService.headerName,
              'schoolCode': school?.code,
              'schoolName': school?.name,
              'widgetServiceInitialized': WidgetService.isInitialized,
              'requestCacheInitialized': RequestCache.instance.isInitialized,
              'observedStores': DeveloperProviderObservation.instance
                  .snapshotObservedStores()
                  .map((store) => store.key)
                  .toList(growable: false),
            },
            allowUnknownFields: true,
          ),
        ];
        return DeveloperRawSourceResult(
          status: DeveloperReadStatus.success,
          entries: entries,
        );
      },
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'runtime.warehouse_repo',
        section: DeveloperSection.runtime,
        titleKey: 'developerSourceWarehouseRepo',
        location: 'WarehouseRepoService.instance.registry',
        readApi: 'WarehouseRepoService.instance.registry (no load)',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes: '只读取已加载的仓库索引概要，不调用 load/refresh、不下载资源。',
      ),
      handler: (_) async {
        final registry = WarehouseRepoService.instance.registry;
        if (registry == null) {
          return const DeveloperRawSourceResult(
            status: DeveloperReadStatus.notLoaded,
            message: 'Warehouse registry has not been loaded in this process.',
          );
        }
        final entry = DeveloperRawEntry(
          id: 'registry',
          name: 'Warehouse registry',
          key: 'registry',
          type: 'object',
          rawValue: <String, Object?>{
            'adapterCount': registry.adapterCount,
            'schoolCount': registry.schools.length,
            'visibleSchoolCount': registry.visibleSchools.length,
          },
          allowUnknownFields: true,
        );
        return DeveloperRawSourceResult(
          status: DeveloperReadStatus.success,
          entries: <DeveloperRawEntry>[entry],
        );
      },
    ),
  ];
}
