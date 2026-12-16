import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/basic/services/school_config_cache.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_app_info.dart';
import 'package:ios_club_app/features/developer/sources/developer_source_utils.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

/// 概览数据源：应用信息、当前会话摘要与本地偏好摘要。
List<DeveloperDataSource> buildOverviewSources({
  Future<DeveloperAppInfo> Function()? appInfoLoader,
}) {
  final loadAppInfo = appInfoLoader ?? loadDeveloperAppInfo;
  return <DeveloperDataSource>[
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'overview.app_info',
        section: DeveloperSection.overview,
        titleKey: 'developerSourceAppInfo',
        location: 'local package + runtime',
        readApi: 'PackageInfo.fromPlatform / Platform.operatingSystem',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes: '仅读取本机包信息与平台标识，不产生写入。',
        platformNotes: 'package_info_plus 在所有支持平台可用；测试环境可注入加载器。',
      ),
      handler: (context) async {
        final entries = <DeveloperRawEntry>[];
        try {
          final info = await loadAppInfo();
          entries.add(
            DeveloperRawEntry(
              id: 'app_info',
              name: 'App',
              key: 'app',
              type: 'object',
              rawValue: info.toJson(),
              status: info.error != null
                  ? DeveloperReadStatus.failed
                  : DeveloperReadStatus.success,
              errorMessage: info.error,
              allowUnknownFields: true,
            ),
          );
        } catch (error) {
          entries.add(
            DeveloperRawEntry(
              id: 'app_info',
              name: 'App',
              key: 'app',
              type: 'object',
              rawValue: null,
              status: DeveloperReadStatus.failed,
              errorMessage: error.runtimeType.toString(),
            ),
          );
        }

        final school =
            EduHttpClientManager.currentSchoolOrNull ?? _safeCachedSchool();
        entries.add(
          DeveloperRawEntry(
            id: 'runtime_summary',
            name: 'Runtime summary',
            key: 'runtime',
            type: 'object',
            rawValue: <String, Object?>{
              'platform': developerPlatformName(),
              'sessionEpoch': context.epoch,
              'loginMode': context.loginMode,
              'schoolKey': context.schoolKey,
              'schoolName': school?.name,
              'hasUserData': hasPref(PrefsKeys.USER_DATA),
              'hasSavedSchool': hasPref(PrefsKeys.SCHOOL_DATA),
              'hasSavedTimetable': hasPref(PrefsKeys.WAREHOUSE_IMPORT_DATA),
              'localeCode': prefString(PrefsKeys.LOCALE_CODE),
              'themeMode': prefString(PrefsKeys.THEME_MODE),
              'themeColor': prefString(PrefsKeys.THEME_COLOR),
              'fontFamily': prefString(PrefsKeys.FONT_FAMILY),
            },
            allowUnknownFields: true,
          ),
        );
        return DeveloperRawSourceResult(
          status: DeveloperReadStatus.success,
          entries: entries,
        );
      },
    ),
  ];
}

School? _safeCachedSchool() {
  if (!prefsReady) return null;
  try {
    return SchoolConfigCache.read();
  } catch (_) {
    return null;
  }
}
