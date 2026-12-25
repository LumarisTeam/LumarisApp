import 'dart:convert';

import 'package:hive_ce/hive_ce.dart';
import 'package:ios_club_app/core/services/hive_manager.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/sources/developer_source_utils.dart';
import 'package:ios_club_app/features/education/models/bus_model.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/models/map_model.dart';
import 'package:ios_club_app/features/education/models/payment_model.dart';
import 'package:ios_club_app/features/education/models/plan_course.dart';
import 'package:ios_club_app/features/education/models/score_model.dart';
import 'package:ios_club_app/features/education/models/time_info.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

/// 业务域数据源：只直接读取 Prefs/Hive 原始值和请求缓存，不调用会写入或
/// 触发迁移的仓库/服务方法。
List<DeveloperDataSource> buildBusinessSources() {
  return <DeveloperDataSource>[
    _prefSource(
      id: 'business.user_profile',
      titleKey: 'developerSourceUserProfile',
      location: 'SharedPreferences/${PrefsKeys.USER_DATA}',
      readApi: 'PrefsService.instance.getString(USER_DATA)',
      sensitivity: DeveloperSensitivity.personal,
      sideEffectNotes: '仅解码本地用户缓存；学号脱敏可临时查看，Cookie 始终隐藏。',
      entry: () => prefJsonEntry(
        id: 'user_data',
        name: 'User data',
        prefKey: PrefsKeys.USER_DATA,
        transform: (decoded) {
          final map = decodeJsonMap(decoded);
          return <String, Object?>{
            if (map.containsKey('studentId')) 'studentId': map['studentId'],
            if (map.containsKey('cookie')) 'cookie': map['cookie'],
          };
        },
        type: 'object',
      ),
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'business.courses',
        section: DeveloperSection.business,
        titleKey: 'developerSourceCourses',
        location: 'Hive/courses',
        readApi: 'Hive.isBoxOpen + Hive.box(courses)',
        sensitivity: DeveloperSensitivity.personal,
        sideEffectNotes: '仅读取已打开的 courses box，不 openBox、不执行仓库迁移或网络请求。',
      ),
      handler: (_) async => _readCoursesBox(),
    ),
    _prefSource(
      id: 'business.courses_legacy',
      titleKey: 'developerSourceCoursesLegacy',
      location: 'SharedPreferences/${PrefsKeys.COURSE_DATA}',
      readApi: 'PrefsService.instance.get(COURSE_DATA)',
      sensitivity: DeveloperSensitivity.personal,
      sideEffectNotes: '旧版课程缓存只读；不触发向 Hive 的迁移。',
      entry: () => prefJsonEntry(
        id: 'course_data',
        name: 'Legacy courses',
        prefKey: PrefsKeys.COURSE_DATA,
        type: 'array',
      ),
    ),
    _prefSource(
      id: 'business.ignore_courses',
      titleKey: 'developerSourceIgnoreCourses',
      location: 'SharedPreferences/${PrefsKeys.IGNORE_DATA}',
      readApi: 'PrefsService.instance.getString(IGNORE_DATA)',
      sensitivity: DeveloperSensitivity.public,
      sideEffectNotes: '只读；忽略课程名单可能包含课程名。',
      entry: () => prefJsonEntry(
        id: 'ignore_data',
        name: 'Ignored courses',
        prefKey: PrefsKeys.IGNORE_DATA,
        transform: decodeJsonMap,
        type: 'object',
      ),
    ),
    _prefSource(
      id: 'business.custom_courses',
      titleKey: 'developerSourceCustomCourses',
      location: 'SharedPreferences/${PrefsKeys.CUSTOM_COURSE_DATA}',
      readApi: 'PrefsService.instance.getString(CUSTOM_COURSE_DATA)',
      sensitivity: DeveloperSensitivity.personal,
      sideEffectNotes: '只读自定义课程列表，不写入课程仓库。',
      entry: () => prefJsonEntry(
        id: 'custom_courses',
        name: 'Custom courses',
        prefKey: PrefsKeys.CUSTOM_COURSE_DATA,
        transform: decodeJsonList,
        type: 'array',
      ),
    ),
    _prefSource(
      id: 'business.guest_courses',
      titleKey: 'developerSourceGuestCourses',
      location: 'SharedPreferences/${PrefsKeys.GUEST_COURSE_DATA}',
      readApi: 'PrefsService.instance.getString(GUEST_COURSE_DATA)',
      sensitivity: DeveloperSensitivity.personal,
      sideEffectNotes: '只读游客/导入课表，不触发作息表安装。',
      entry: () => prefJsonEntry(
        id: 'guest_courses',
        name: 'Guest courses',
        prefKey: PrefsKeys.GUEST_COURSE_DATA,
        transform: decodeJsonList,
        type: 'array',
      ),
    ),
    _prefSource(
      id: 'business.warehouse_import',
      titleKey: 'developerSourceWarehouseImport',
      location: 'SharedPreferences/${PrefsKeys.WAREHOUSE_IMPORT_DATA}',
      readApi: 'PrefsService.instance.getString(WAREHOUSE_IMPORT_DATA)',
      sensitivity: DeveloperSensitivity.public,
      sideEffectNotes: '只解码导入元数据，不重新装载作息/课程。',
      entry: () => prefJsonEntry(
        id: 'warehouse_import',
        name: 'Warehouse import metadata',
        prefKey: PrefsKeys.WAREHOUSE_IMPORT_DATA,
        transform: decodeJsonMap,
        type: 'object',
      ),
    ),
    _prefSource(
      id: 'business.semester',
      titleKey: 'developerSourceSemester',
      location: 'SharedPreferences/${PrefsKeys.SEMESTER_DATA}',
      readApi: 'PrefsService.instance.getString(SEMESTER_DATA)',
      sensitivity: DeveloperSensitivity.public,
      sideEffectNotes: '只读学期列表。',
      entry: () => prefJsonEntry(
        id: 'semester_data',
        name: 'Semester list',
        prefKey: PrefsKeys.SEMESTER_DATA,
        transform: decodeJsonMap,
        type: 'object',
      ),
    ),
    _prefSource(
      id: 'business.time_info',
      titleKey: 'developerSourceTimeInfo',
      location: 'SharedPreferences/${PrefsKeys.TIME_DATA}',
      readApi: 'PrefsService.instance.getString(TIME_DATA)',
      sensitivity: DeveloperSensitivity.public,
      sideEffectNotes: '只读学期起止时间，不触发小组件/通知更新。',
      entry: () => prefJsonEntry(
        id: 'time_data',
        name: 'Semester time info',
        prefKey: PrefsKeys.TIME_DATA,
        transform: (decoded) {
          final map = decodeJsonMap(decoded);
          try {
            return TimeInfo.fromJson(Map<String, dynamic>.from(map)).toJson();
          } catch (_) {
            return map;
          }
        },
        type: 'object',
      ),
    ),
    _prefSource(
      id: 'business.schedule_time',
      titleKey: 'developerSourceScheduleTime',
      location: 'SharedPreferences/${PrefsKeys.SCHEDULE_TIME_DATA}',
      readApi: 'PrefsService.instance.getString(SCHEDULE_TIME_DATA)',
      sensitivity: DeveloperSensitivity.public,
      sideEffectNotes: '只读作息时间缓存，不安装 TimeService 表。',
      entry: () => prefJsonEntry(
        id: 'schedule_time_data',
        name: 'Schedule time tables',
        prefKey: PrefsKeys.SCHEDULE_TIME_DATA,
        transform: decodeJsonList,
        type: 'array',
      ),
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'business.scores',
        section: DeveloperSection.business,
        titleKey: 'developerSourceScores',
        location: 'Hive/scores',
        readApi: 'Hive.isBoxOpen + Hive.box(scores)',
        sensitivity: DeveloperSensitivity.personal,
        sideEffectNotes: '仅读取已打开的 scores box，不 openBox、不迁移 prefs。',
      ),
      handler: (_) async => _readScoresBox(),
    ),
    _prefSource(
      id: 'business.scores_legacy',
      titleKey: 'developerSourceScoresLegacy',
      location: 'SharedPreferences/${PrefsKeys.ALL_SCORE_DATA}',
      readApi: 'PrefsService.instance.get(ALL_SCORE_DATA)',
      sensitivity: DeveloperSensitivity.personal,
      sideEffectNotes: '旧版成绩缓存只读；不触发迁移。',
      entry: () => prefJsonEntry(
        id: 'all_score_data',
        name: 'Legacy scores',
        prefKey: PrefsKeys.ALL_SCORE_DATA,
        type: 'array',
      ),
    ),
    _prefSource(
      id: 'business.exams',
      titleKey: 'developerSourceExams',
      location: 'SharedPreferences/${PrefsKeys.EXAM_DATA}',
      readApi: 'PrefsService.instance.getString(EXAM_DATA)',
      sensitivity: DeveloperSensitivity.personal,
      sideEffectNotes: '只读考试安排缓存；不触发刷新。',
      updatedAt: () => dateFromMicros(rawPref(PrefsKeys.EXAM_TIME)),
      entry: () => prefJsonEntry(
        id: 'exam_data',
        name: 'Exams',
        prefKey: PrefsKeys.EXAM_DATA,
        transform: decodeJsonMap,
        updatedAt: dateFromMicros(rawPref(PrefsKeys.EXAM_TIME)),
        type: 'object',
      ),
    ),
    _prefSource(
      id: 'business.info',
      titleKey: 'developerSourceInfo',
      location: 'SharedPreferences/${PrefsKeys.INFO_DATA}',
      readApi: 'PrefsService.instance.getString(INFO_DATA)',
      sensitivity: DeveloperSensitivity.public,
      sideEffectNotes: '只读学分/学习进度缓存。',
      updatedAt: () => dateFromMillis(rawPref(PrefsKeys.INFO_DATA_TIME)),
      entry: () => prefJsonEntry(
        id: 'info_data',
        name: 'Study progress',
        prefKey: PrefsKeys.INFO_DATA,
        transform: decodeJsonList,
        updatedAt: dateFromMillis(rawPref(PrefsKeys.INFO_DATA_TIME)),
        type: 'array',
      ),
    ),
    ..._cacheSources(),
    _prefSource(
      id: 'business.electricity_prefs',
      titleKey: 'developerSourceElectricityPrefs',
      location:
          'SharedPreferences/${PrefsKeys.ELECTRICITY_URL}, ${PrefsKeys.ELECTRICITY_SUBSCRIPTION_EMAIL}',
      readApi: 'PrefsService.instance.get(ELECTRICITY_URL/subscription email)',
      sensitivity: DeveloperSensitivity.personal,
      sideEffectNotes: '只读电费来源配置，不发起查询；邮箱默认脱敏。',
      entries: () => <DeveloperRawEntry>[
        if (hasPref(PrefsKeys.ELECTRICITY_URL))
          DeveloperRawEntry(
            id: 'electricity_url',
            name: 'Electricity URL',
            key: PrefsKeys.ELECTRICITY_URL,
            type: 'url',
            rawValue: prefString(PrefsKeys.ELECTRICITY_URL),
            updatedAt: null,
          )
        else
          missingEntry(
            id: 'electricity_url',
            name: 'Electricity URL',
            key: PrefsKeys.ELECTRICITY_URL,
            type: 'url',
          ),
        if (hasPref(PrefsKeys.ELECTRICITY_SUBSCRIPTION_EMAIL))
          DeveloperRawEntry(
            id: 'electricity_subscription_email',
            name: 'Subscription email',
            key: PrefsKeys.ELECTRICITY_SUBSCRIPTION_EMAIL,
            type: 'string',
            rawValue: prefString(PrefsKeys.ELECTRICITY_SUBSCRIPTION_EMAIL),
            sensitivity: DeveloperSensitivity.personal,
          )
        else
          missingEntry(
            id: 'electricity_subscription_email',
            name: 'Subscription email',
            key: PrefsKeys.ELECTRICITY_SUBSCRIPTION_EMAIL,
            type: 'string',
            sensitivity: DeveloperSensitivity.personal,
          ),
      ],
    ),
  ];
}

DeveloperDataSource _prefSource({
  required String id,
  required String titleKey,
  required String location,
  required String readApi,
  required DeveloperSensitivity sensitivity,
  required String sideEffectNotes,
  DeveloperRawEntry Function()? entry,
  List<DeveloperRawEntry> Function()? entries,
  DateTime? Function()? updatedAt,
}) {
  return DeveloperFunctionSource(
    descriptor: DeveloperSourceDescriptor(
      id: id,
      section: DeveloperSection.business,
      titleKey: titleKey,
      location: location,
      readApi: readApi,
      sensitivity: sensitivity,
      sideEffectNotes: sideEffectNotes,
    ),
    handler: (_) async {
      final list = entries != null ? entries() : <DeveloperRawEntry>[entry!()];
      final status = _statusForEntries(list, updatedAt: updatedAt?.call());
      return DeveloperRawSourceResult(
        status: status,
        entries: list,
        updatedAt: updatedAt?.call(),
      );
    },
  );
}

DeveloperReadStatus _statusForEntries(
  List<DeveloperRawEntry> entries, {
  DateTime? updatedAt,
}) {
  if (entries.isEmpty) return DeveloperReadStatus.empty;
  if (entries.any((entry) => entry.status == DeveloperReadStatus.success)) {
    return DeveloperReadStatus.success;
  }
  if (entries.any((entry) => entry.status == DeveloperReadStatus.empty)) {
    return DeveloperReadStatus.empty;
  }
  if (entries.every((entry) => entry.status == DeveloperReadStatus.notFound)) {
    return DeveloperReadStatus.notFound;
  }
  return entries.first.status;
}

Object? _courseToJson(Object? value) {
  if (value is CourseModel) return value.toJson();
  if (value is List) return value.map(_courseToJson).toList(growable: false);
  if (value is Map) return Map<String, dynamic>.from(value);
  return value;
}

DeveloperRawSourceResult _readCoursesBox() {
  const boxName = HiveManager.courseBoxName;
  if (!Hive.isBoxOpen(boxName)) {
    return const DeveloperRawSourceResult(
      status: DeveloperReadStatus.notLoaded,
      message: 'courses Hive box is not open in this process.',
    );
  }
  final entries = <DeveloperRawEntry>[];
  try {
    final box = Hive.box(boxName);
    for (final key in box.keys) {
      final keyText = key.toString();
      try {
        final value = box.get(key);
        final converted = _courseToJson(value);
        entries.add(
          DeveloperRawEntry(
            id: keyText,
            name: keyText,
            key: keyText,
            type: converted is List ? 'array' : 'object',
            rawValue: converted,
          ),
        );
      } catch (error) {
        entries.add(
          failedEntry(
            id: keyText,
            name: keyText,
            key: keyText,
            type: 'object',
            error: error,
          ),
        );
      }
    }
  } catch (error) {
    return DeveloperRawSourceResult(
      status: DeveloperReadStatus.failed,
      message: 'Read failed: ${error.runtimeType}',
    );
  }
  return DeveloperRawSourceResult(
    status: entries.isEmpty
        ? DeveloperReadStatus.empty
        : DeveloperReadStatus.success,
    entries: entries,
  );
}

Object? _scoreToJson(Object? value) {
  if (value is ScoreList) return value.toJson();
  if (value is ScoreModel) return value.toJson();
  if (value is List) return value.map(_scoreToJson).toList(growable: false);
  if (value is Map) return Map<String, dynamic>.from(value);
  return value;
}

DeveloperRawSourceResult _readScoresBox() {
  const boxName = HiveManager.scoreBoxName;
  if (!Hive.isBoxOpen(boxName)) {
    return const DeveloperRawSourceResult(
      status: DeveloperReadStatus.notLoaded,
      message: 'scores Hive box is not open in this process.',
    );
  }
  final entries = <DeveloperRawEntry>[];
  try {
    final box = Hive.box(boxName);
    for (final key in box.keys) {
      final keyText = key.toString();
      try {
        final value = _scoreToJson(box.get(key));
        entries.add(
          DeveloperRawEntry(
            id: keyText,
            name: keyText,
            key: keyText,
            type: value is List ? 'array' : 'object',
            rawValue: value,
          ),
        );
      } catch (error) {
        entries.add(
          failedEntry(
            id: keyText,
            name: keyText,
            key: keyText,
            type: 'object',
            error: error,
          ),
        );
      }
    }
  } catch (error) {
    return DeveloperRawSourceResult(
      status: DeveloperReadStatus.failed,
      message: 'Read failed: ${error.runtimeType}',
    );
  }
  return DeveloperRawSourceResult(
    status: entries.isEmpty
        ? DeveloperReadStatus.empty
        : DeveloperReadStatus.success,
    entries: entries,
  );
}

List<DeveloperDataSource> _cacheSources() {
  return <DeveloperDataSource>[
    _cacheSource(
      id: 'business.program',
      titleKey: 'developerSourceProgram',
      location: 'Hive/${HiveManager.requestCacheBoxName} (/Program)',
      readApi: 'Hive.isBoxOpen + Hive.box(request_cache)',
      pathPrefix: '/Program',
      sideEffectNotes: '只读已打开请求缓存，不初始化缓存、不刷新网络、不迁移旧 prefs 缓存。',
      parser: _parseProgramData,
    ),
    _cacheSource(
      id: 'business.bus',
      titleKey: 'developerSourceBus',
      location: 'Hive/${HiveManager.requestCacheBoxName} (/Bus)',
      readApi: 'Hive.isBoxOpen + Hive.box(request_cache)',
      pathPrefix: '/Bus',
      sideEffectNotes: '只读已打开请求缓存，不刷新校车时刻表。',
      parser: _parseBusData,
    ),
    _cacheSource(
      id: 'business.electricity',
      titleKey: 'developerSourceElectricity',
      location: 'Hive/${HiveManager.requestCacheBoxName} (/Electricity)',
      readApi: 'Hive.isBoxOpen + Hive.box(request_cache)',
      pathPrefix: '/Electricity',
      sideEffectNotes: '只读已打开请求缓存，不查询电费服务。',
      parser: (data) => data,
    ),
    _cacheSource(
      id: 'business.payment',
      titleKey: 'developerSourcePayment',
      location: 'Hive/${HiveManager.requestCacheBoxName} (/Payment)',
      readApi: 'Hive.isBoxOpen + Hive.box(request_cache)',
      pathPrefix: '/Payment',
      sideEffectNotes: '只读已打开请求缓存，不查询校园卡或二维码接口。',
      parser: _parsePaymentData,
    ),
    _cacheSource(
      id: 'business.map',
      titleKey: 'developerSourceMap',
      location: 'Hive/${HiveManager.requestCacheBoxName} (/Map)',
      readApi: 'Hive.isBoxOpen + Hive.box(request_cache)',
      pathPrefix: '/Map',
      sideEffectNotes: '只读已打开请求缓存，不刷新校园地图。',
      parser: _parseMapData,
    ),
  ];
}

DeveloperDataSource _cacheSource({
  required String id,
  required String titleKey,
  required String location,
  required String readApi,
  required String pathPrefix,
  required String sideEffectNotes,
  required Object? Function(Object? data) parser,
}) {
  return DeveloperFunctionSource(
    descriptor: DeveloperSourceDescriptor(
      id: id,
      section: DeveloperSection.business,
      titleKey: titleKey,
      location: location,
      readApi: readApi,
      sensitivity: DeveloperSensitivity.public,
      sideEffectNotes: sideEffectNotes,
    ),
    handler: (_) async {
      const boxName = HiveManager.requestCacheBoxName;
      if (!Hive.isBoxOpen(boxName)) {
        return const DeveloperRawSourceResult(
          status: DeveloperReadStatus.notLoaded,
          message: 'request_cache Hive box is not open in this process.',
        );
      }
      final entries = <DeveloperRawEntry>[];
      try {
        final box = Hive.box(boxName);
        var index = 0;
        for (final key in box.keys) {
          final raw = box.get(key);
          if (raw is! Map) continue;
          final map = Map<String, dynamic>.from(raw);
          final url = map['requestUrl'];
          final urlText = url is String ? url : '';
          final path = _cachePath(urlText);
          if (!path.startsWith(pathPrefix)) continue;
          final keyText = key.toString();
          final safeKey = _safeCacheKey(keyText, index++);
          try {
            final data = map['data'];
            final parsed = _decodeMaybeJson(data);
            entries.add(
              DeveloperRawEntry(
                id: safeKey,
                name: path,
                key: safeKey,
                type: 'object',
                rawValue: <String, Object?>{
                  'requestUrl': urlText,
                  'expiryTime': map['expiryTime'],
                  'data': parser(parsed),
                },
                meta: <String, Object?>{'path': path},
              ),
            );
          } catch (error) {
            entries.add(
              failedEntry(
                id: safeKey,
                name: path,
                key: safeKey,
                type: 'object',
                error: error,
              ),
            );
          }
        }
      } catch (error) {
        return DeveloperRawSourceResult(
          status: DeveloperReadStatus.failed,
          message: 'Read failed: ${error.runtimeType}',
        );
      }
      final status = entries.isEmpty
          ? DeveloperReadStatus.empty
          : entries.any((entry) => entry.status.isAvailable)
          ? DeveloperReadStatus.success
          : entries.first.status;
      return DeveloperRawSourceResult(status: status, entries: entries);
    },
  );
}

String _cachePath(String url) {
  if (url.isEmpty) return '';
  try {
    final uri = Uri.parse(url);
    return uri.path;
  } catch (_) {
    return '';
  }
}

String _safeCacheKey(String key, int index) {
  if (key.contains('%') ||
      key.contains('?') ||
      key.contains('/') ||
      key.contains(':') ||
      key.length > 80) {
    return 'request_cache_legacy_$index';
  }
  return key;
}

Object? _decodeMaybeJson(Object? data) {
  if (data is String && data.isNotEmpty) {
    try {
      return jsonDecode(data);
    } catch (_) {
      return data;
    }
  }
  return data;
}

Object? _parseProgramData(Object? data) {
  try {
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      if (map.length == 1 && map.values.first is List) {
        return PlanCourseList.fromJson(map).toJson();
      }
      return map;
    }
    if (data is List) {
      return data
          .whereType<Map>()
          .map(
            (item) =>
                PlanCourse.fromJson(Map<String, dynamic>.from(item)).toJson(),
          )
          .toList(growable: false);
    }
  } catch (_) {
    // 解析失败时保留已脱敏的原始结构。
  }
  return data;
}

Object? _parseBusData(Object? data) {
  try {
    if (data is Map) {
      return BusModel.fromJson(Map<String, dynamic>.from(data)).toJson();
    }
    if (data is List) {
      return data
          .whereType<Map>()
          .map(
            (item) =>
                BusItem.fromJson(Map<String, dynamic>.from(item)).toJson(),
          )
          .toList(growable: false);
    }
  } catch (_) {
    // 回退到原始结构。
  }
  return data;
}

Object? _parsePaymentData(Object? data) {
  try {
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      if (map.containsKey('records') && map.containsKey('balance')) {
        return PaymentData.fromJson(map).toJson();
      }
      return map;
    }
  } catch (_) {
    // 回退到原始结构。
  }
  return data;
}

Object? _parseMapData(Object? data) {
  try {
    if (data is List) {
      return data
          .whereType<Map>()
          .map(
            (item) => MapModel.toJson(
              MapModel.fromJson(Map<String, dynamic>.from(item)),
            ),
          )
          .toList(growable: false);
    }
  } catch (_) {
    // 回退到原始结构。
  }
  return data;
}
