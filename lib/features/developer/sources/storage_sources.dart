import 'package:hive_ce/hive_ce.dart';
import 'package:ios_club_app/core/services/hive_manager.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_redactor.dart';
import 'package:ios_club_app/features/developer/sources/developer_source_utils.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

/// 存储数据源：枚举 Prefs、Hive box 元数据与请求缓存。
///
/// 全程只读：仅访问已初始化 Prefs 与已打开 Hive box，绝不 openBox 或写入。
List<DeveloperDataSource> buildStorageSources() {
  return <DeveloperDataSource>[
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'storage.prefs',
        section: DeveloperSection.storage,
        titleKey: 'developerSourcePrefs',
        location: 'SharedPreferences (all keys)',
        readApi: 'PrefsService.instance.getKeys() + get(key)',
        sensitivity: DeveloperSensitivity.personal,
        sideEffectNotes:
            '只读所有偏好键；凭据键与 secure_storage_fallback 前缀仅显示占位符；未知键默认隐藏；不写入、不迁移。',
      ),
      handler: (_) async {
        if (!PrefsService.isInitialized) {
          return const DeveloperRawSourceResult(
            status: DeveloperReadStatus.notLoaded,
            message: 'PrefsService is not initialized.',
          );
        }
        try {
          final prefs = PrefsService.instance;
          final keys = prefs.getKeys().toList()..sort();
          final entries = <DeveloperRawEntry>[];
          for (final key in keys) {
            try {
              entries.add(_prefEntryFor(key, rawPref(key)));
            } catch (error) {
              entries.add(
                failedEntry(
                  id: key,
                  name: key,
                  key: key,
                  type: 'preference',
                  error: error,
                ),
              );
            }
          }
          return DeveloperRawSourceResult(
            status: entries.isEmpty
                ? DeveloperReadStatus.empty
                : DeveloperReadStatus.success,
            entries: entries,
            originalCount: entries.length,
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
        id: 'storage.hive_boxes',
        section: DeveloperSection.storage,
        titleKey: 'developerSourceHiveBoxes',
        location: 'Hive boxes metadata',
        readApi: 'Hive.isBoxOpen + Hive.box(name) keys (no openBox)',
        sensitivity: DeveloperSensitivity.public,
        sideEffectNotes:
            '仅查询已打开的 courses/scores/request_cache 元数据，不 openBox、不迁移。',
      ),
      handler: (_) async {
        final boxes = <String>[
          HiveManager.courseBoxName,
          HiveManager.scoreBoxName,
          HiveManager.requestCacheBoxName,
        ];
        final entries = <DeveloperRawEntry>[];
        var anyOpen = false;
        for (final name in boxes) {
          try {
            if (!Hive.isBoxOpen(name)) {
              entries.add(
                DeveloperRawEntry(
                  id: name,
                  name: name,
                  key: name,
                  type: 'box',
                  rawValue: null,
                  status: DeveloperReadStatus.notLoaded,
                  errorMessage: 'Box is not open in this process.',
                ),
              );
              continue;
            }
            anyOpen = true;
            final box = Hive.box(name);
            final totalKeys = box.length;
            final keys = box.keys
                .map((key) => _safeBoxKey(name, key.toString()))
                .take(DeveloperCollectionLimits.maxCollectionItems)
                .toList(growable: false);
            entries.add(
              DeveloperRawEntry(
                id: name,
                name: name,
                key: name,
                type: 'box',
                rawValue: <String, Object?>{
                  'open': true,
                  'entryCount': totalKeys,
                  'keys': keys,
                  'truncated':
                      totalKeys > DeveloperCollectionLimits.maxCollectionItems,
                },
                truncated:
                    totalKeys > DeveloperCollectionLimits.maxCollectionItems,
                originalCount: totalKeys,
                allowUnknownFields: true,
              ),
            );
          } catch (error) {
            entries.add(
              failedEntry(
                id: name,
                name: name,
                key: name,
                type: 'box',
                error: error,
              ),
            );
          }
        }
        return DeveloperRawSourceResult(
          status: anyOpen
              ? DeveloperReadStatus.success
              : entries.any(
                  (entry) => entry.status == DeveloperReadStatus.failed,
                )
              ? DeveloperReadStatus.failed
              : DeveloperReadStatus.notLoaded,
          entries: entries,
        );
      },
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'storage.request_cache',
        section: DeveloperSection.storage,
        titleKey: 'developerSourceRequestCache',
        location: 'Hive/${HiveManager.requestCacheBoxName}',
        readApi: 'Hive.isBoxOpen + Hive.box(request_cache) values',
        sensitivity: DeveloperSensitivity.personal,
        sideEffectNotes: '仅读取已打开请求缓存；不初始化缓存、不清理过期条目、不迁移旧 prefs 缓存。',
      ),
      handler: (_) async {
        const name = HiveManager.requestCacheBoxName;
        if (!Hive.isBoxOpen(name)) {
          return const DeveloperRawSourceResult(
            status: DeveloperReadStatus.notLoaded,
            message: 'request_cache Hive box is not open in this process.',
          );
        }
        try {
          final box = Hive.box(name);
          final entries = <DeveloperRawEntry>[];
          var index = 0;
          for (final key in box.keys) {
            final keyText = key.toString();
            final safeKey = _safeBoxKey(name, keyText);
            try {
              final value = box.get(key);
              if (value is! Map) {
                entries.add(
                  DeveloperRawEntry(
                    id: '${safeKey}_$index',
                    name: safeKey,
                    key: safeKey,
                    type: 'cache_entry',
                    rawValue: null,
                    status: DeveloperReadStatus.failed,
                    errorMessage: 'Cache entry is not an object.',
                  ),
                );
                index++;
                continue;
              }
              final map = Map<String, dynamic>.from(value);
              entries.add(
                DeveloperRawEntry(
                  id: '${safeKey}_$index',
                  name: safeKey,
                  key: safeKey,
                  type: 'cache_entry',
                  rawValue: <String, Object?>{
                    'requestUrl': map['requestUrl'],
                    'expiryTime': map['expiryTime'],
                    'data': map['data'],
                  },
                ),
              );
            } catch (error) {
              entries.add(
                failedEntry(
                  id: '${safeKey}_$index',
                  name: safeKey,
                  key: safeKey,
                  type: 'cache_entry',
                  error: error,
                ),
              );
            }
            index++;
          }
          return DeveloperRawSourceResult(
            status: entries.isEmpty
                ? DeveloperReadStatus.empty
                : DeveloperReadStatus.success,
            entries: entries,
            originalCount: entries.length,
          );
        } catch (error) {
          return DeveloperRawSourceResult(
            status: DeveloperReadStatus.failed,
            message: 'Read failed: ${error.runtimeType}',
          );
        }
      },
    ),
  ];
}

DeveloperRawEntry _prefEntryFor(String key, Object? raw) {
  if (key.startsWith(SecureStorageService.macOsFallbackPrefix) ||
      _credentialPrefKeys.contains(key)) {
    return DeveloperRawEntry(
      id: key,
      name: key,
      key: key,
      type: 'credential',
      rawValue: raw == null ? null : DeveloperRedactor.credentialMask,
      status: raw == null
          ? DeveloperReadStatus.notFound
          : DeveloperReadStatus.success,
      sensitivity: DeveloperSensitivity.credential,
      meta: const <String, Object?>{'valueHidden': true},
    );
  }
  final isDynamicPref = _isDynamicKnownPrefKey(key);
  if (!_knownPrefKeys.contains(key) && !isDynamicPref) {
    return DeveloperRawEntry(
      id: key,
      name: key,
      key: key,
      type: 'unknown',
      rawValue: raw == null ? null : DeveloperRedactor.hiddenMask,
      meta: const <String, Object?>{'valueHidden': true, 'unknownKey': true},
    );
  }
  final isPersonalPref =
      key == PrefsKeys.USER_DATA ||
      key == PrefsKeys.ELECTRICITY_SUBSCRIPTION_EMAIL ||
      key == PrefsKeys.THIS_SEMESTER_DATA;
  return DeveloperRawEntry(
    id: key,
    name: key,
    key: key,
    type: raw is String ? 'string' : raw.runtimeType.toString(),
    rawValue: raw,
    sensitivity: isPersonalPref
        ? DeveloperSensitivity.personal
        : DeveloperSensitivity.public,
    // 仅已知应用配置结构放行扩展字段；业务 JSON 与历史动态键走保守未知字段隐藏。
    allowUnknownFields:
        !isPersonalPref &&
        !isDynamicPref &&
        !_nestedBusinessPrefKeys.contains(key),
  );
}

const Set<String> _credentialPrefKeys = <String>{
  PrefsKeys.USERNAME,
  PrefsKeys.PASSWORD,
  PrefsKeys.PAYMENT_PASSWORD,
  PrefsKeys.PAYMENT_NUM,
};

const Set<String> _nestedBusinessPrefKeys = <String>{
  PrefsKeys.COURSE_DATA,
  PrefsKeys.IGNORE_DATA,
  PrefsKeys.CUSTOM_COURSE_DATA,
  PrefsKeys.GUEST_COURSE_DATA,
  PrefsKeys.WAREHOUSE_IMPORT_DATA,
  PrefsKeys.SEMESTER_DATA,
  PrefsKeys.TIME_DATA,
  PrefsKeys.SCHEDULE_TIME_DATA,
  PrefsKeys.ALL_SCORE_DATA,
  PrefsKeys.EXAM_DATA,
  PrefsKeys.INFO_DATA,
  PrefsKeys.SCHOOL_DATA,
};

bool _isDynamicKnownPrefKey(String key) {
  if (key.startsWith('request_cache_')) return true;
  if (key.startsWith('external_navigation')) return true;
  return false;
}

String _safeBoxKey(String boxName, String key) {
  if (boxName == HiveManager.requestCacheBoxName) {
    if (key.contains('%') ||
        key.contains('?') ||
        key.contains('/') ||
        key.contains(':') ||
        key.length > 80) {
      return 'request_cache_legacy_${key.hashCode.abs()}';
    }
  }
  return key;
}

const Set<String> _knownPrefKeys = <String>{
  PrefsKeys.USERNAME,
  PrefsKeys.PASSWORD,
  PrefsKeys.USER_DATA,
  PrefsKeys.LAST_FETCH_TIME,
  PrefsKeys.LOGIN_MODE,
  PrefsKeys.COURSE_DATA,
  PrefsKeys.IGNORE_DATA,
  PrefsKeys.COURSE_LAST_FETCH_TIME,
  PrefsKeys.SEMESTER_DATA,
  PrefsKeys.SEMESTER_TIME,
  PrefsKeys.ALL_SCORE_DATA,
  PrefsKeys.LAST_SCORE_TIME,
  PrefsKeys.THIS_SEMESTER_DATA,
  PrefsKeys.EXAM_DATA,
  PrefsKeys.EXAM_TIME,
  PrefsKeys.TIME_DATA,
  PrefsKeys.TIME_LAST_UPDATED,
  PrefsKeys.SCHEDULE_TIME_DATA,
  PrefsKeys.WAREHOUSE_IMPORT_DATA,
  PrefsKeys.INFO_DATA,
  PrefsKeys.INFO_DATA_TIME,
  PrefsKeys.NOTIFICATION_TIME,
  PrefsKeys.IS_REMIND,
  PrefsKeys.LAST_REMIND_DATE,
  PrefsKeys.IS_SHOW_TOMORROW,
  PrefsKeys.COURSE_REMINDER_PLAN,
  PrefsKeys.COURSE_REMINDER_SCHEMA,
  PrefsKeys.ELECTRICITY_URL,
  PrefsKeys.ELECTRICITY_SUBSCRIPTION_EMAIL,
  PrefsKeys.TILES,
  PrefsKeys.TILE_CONFIGURATIONS,
  PrefsKeys.PAYMENT_NUM,
  PrefsKeys.PAYMENT_PASSWORD,
  PrefsKeys.PAYMENT_TILE_OPEN_QR_CODE,
  PrefsKeys.UPDATE_IGNORED,
  PrefsKeys.PAGE_DATA,
  PrefsKeys.ENABLE_HAPTIC_FEEDBACK,
  PrefsKeys.LIQUID_GLASS,
  PrefsKeys.FONT_FAMILY,
  PrefsKeys.LOCALE_CODE,
  PrefsKeys.SHOW_COURSE_GRID,
  PrefsKeys.THEME_MODE,
  PrefsKeys.THEME_COLOR,
  PrefsKeys.SCHEDULE_BACKGROUND,
  PrefsKeys.CUSTOM_BACKGROUND_IMAGE,
  PrefsKeys.CUSTOM_BACKGROUND_IS_DARK,
  PrefsKeys.COURSE_SIZE,
  PrefsKeys.SCHEDULE_HEADER_HEIGHT,
  PrefsKeys.SCHEDULE_HIDE_SECTION_TIME,
  PrefsKeys.SCHEDULE_HIDE_DATE_UNDER_DAY,
  PrefsKeys.SCHEDULE_TIME_COLUMN_WIDTH,
  PrefsKeys.SCHEDULE_SHOW_START_TIME,
  PrefsKeys.SCHEDULE_HIDE_LOCATION,
  PrefsKeys.SCHEDULE_PAGE_TEXT_COLOR,
  PrefsKeys.SCHEDULE_COURSE_TEXT_COLOR,
  PrefsKeys.SCHEDULE_HIDE_TEACHER,
  PrefsKeys.SCHEDULE_TEXT_CENTER_H,
  PrefsKeys.SCHEDULE_TEXT_CENTER_V,
  PrefsKeys.SCHEDULE_BORDER_STYLE,
  PrefsKeys.SCHEDULE_FONT_SCALE,
  PrefsKeys.SCHEDULE_CORNER_RADIUS,
  PrefsKeys.SCHEDULE_INNER_PADDING,
  PrefsKeys.SCHEDULE_OUTER_PADDING,
  PrefsKeys.SCHEDULE_OPACITY,
  PrefsKeys.SCHEDULE_LIGHT_COLOR_POOL,
  PrefsKeys.SCHEDULE_DARK_COLOR_POOL,
  PrefsKeys.SCHEDULE_LIGHT_COLOR_POOL_THEME_ID,
  PrefsKeys.SCHEDULE_DARK_COLOR_POOL_THEME_ID,
  PrefsKeys.SCHEDULE_CUSTOM_COLOR_POOL_THEMES,
  PrefsKeys.SCHEDULE_COURSE_COLOR_OVERRIDES,
  PrefsKeys.SCHEDULE_COLOR_POOL_SCHEMA,
  PrefsKeys.SCHEDULE_LAYOUT_SCHEMA,
  PrefsKeys.CUSTOM_BACKGROUND_IMAGE_LIGHT,
  PrefsKeys.CUSTOM_BACKGROUND_IMAGE_DARK,
  PrefsKeys.CUSTOM_BACKGROUND_IS_DARK_LIGHT,
  PrefsKeys.CUSTOM_BACKGROUND_IS_DARK_DARK,
  PrefsKeys.SCHOOL_ID,
  PrefsKeys.SCHOOL_DATA,
  PrefsKeys.GUEST_COURSE_DATA,
  PrefsKeys.CUSTOM_COURSE_DATA,
  PrefsKeys.AGREEMENT_ACCEPTED,
  PrefsKeys.scoreCalendarLabels,
  PrefsKeys.DEVELOPER_MODE,
};
