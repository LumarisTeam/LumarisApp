import 'dart:convert';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';

/// 函数式数据源包装。
class DeveloperFunctionSource extends DeveloperDataSource {
  DeveloperFunctionSource({required this.descriptor, required this.handler});

  @override
  final DeveloperSourceDescriptor descriptor;

  final Future<DeveloperRawSourceResult> Function(
    DeveloperCollectionContext context,
  )
  handler;

  @override
  Future<DeveloperRawSourceResult> collect(DeveloperCollectionContext context) {
    return handler(context);
  }
}

bool get prefsReady => PrefsService.isInitialized;

Object? rawPref(String key) {
  if (!PrefsService.isInitialized) return null;
  final prefs = PrefsService.instance;
  if (!prefs.containsKey(key)) return null;
  return prefs.get(key);
}

bool hasPref(String key) {
  if (!PrefsService.isInitialized) return false;
  return PrefsService.instance.containsKey(key);
}

String? prefString(String key) {
  if (!PrefsService.isInitialized) return null;
  return PrefsService.instance.getString(key);
}

int? prefInt(String key) {
  if (!PrefsService.isInitialized) return null;
  return PrefsService.instance.getInt(key);
}

bool? prefBool(String key) {
  if (!PrefsService.isInitialized) return null;
  return PrefsService.instance.getBool(key);
}

DateTime? dateFromMillis(Object? value) {
  if (value is int && value > 0) {
    return DateTime.fromMillisecondsSinceEpoch(value);
  }
  return null;
}

DateTime? dateFromMicros(Object? value) {
  if (value is int && value > 0) {
    return DateTime.fromMicrosecondsSinceEpoch(value);
  }
  return null;
}

DeveloperRawEntry missingEntry({
  required String id,
  required String name,
  String? key,
  String? type,
  DeveloperSensitivity sensitivity = DeveloperSensitivity.public,
  String? errorMessage,
}) {
  return DeveloperRawEntry(
    id: id,
    name: name,
    key: key,
    type: type,
    rawValue: null,
    status: DeveloperReadStatus.notFound,
    sensitivity: sensitivity,
    errorMessage: errorMessage,
  );
}

DeveloperRawEntry failedEntry({
  required String id,
  required String name,
  String? key,
  String? type,
  required Object error,
}) {
  return DeveloperRawEntry(
    id: id,
    name: name,
    key: key,
    type: type,
    rawValue: null,
    status: DeveloperReadStatus.failed,
    errorMessage: 'Read failed: ${error.runtimeType}',
  );
}

/// 解析单个字符串型 Prefs JSON 条目，异常仅影响该条目且不输出原始内容。
DeveloperRawEntry prefJsonEntry({
  required String id,
  required String name,
  required String prefKey,
  Object? Function(Object? decoded)? transform,
  bool allowUnknownFields = false,
  DeveloperSensitivity sensitivity = DeveloperSensitivity.public,
  DateTime? updatedAt,
  String? type,
}) {
  final raw = rawPref(prefKey);
  if (raw == null) {
    return missingEntry(
      id: id,
      name: name,
      key: prefKey,
      type: type,
      sensitivity: sensitivity,
    );
  }
  if (raw is! String) {
    return DeveloperRawEntry(
      id: id,
      name: name,
      key: prefKey,
      type: type,
      rawValue: raw,
      sensitivity: sensitivity,
      updatedAt: updatedAt,
      allowUnknownFields: allowUnknownFields,
    );
  }
  if (raw.isEmpty) {
    return DeveloperRawEntry(
      id: id,
      name: name,
      key: prefKey,
      type: type,
      rawValue: raw,
      status: DeveloperReadStatus.empty,
      sensitivity: sensitivity,
      updatedAt: updatedAt,
      allowUnknownFields: allowUnknownFields,
    );
  }
  try {
    final decoded = jsonDecode(raw);
    final value = transform == null ? decoded : transform(decoded);
    final empty =
        value == null ||
        (value is List && value.isEmpty) ||
        (value is Map && value.isEmpty);
    return DeveloperRawEntry(
      id: id,
      name: name,
      key: prefKey,
      type: type,
      rawValue: value,
      status: empty ? DeveloperReadStatus.empty : DeveloperReadStatus.success,
      sensitivity: sensitivity,
      updatedAt: updatedAt,
      allowUnknownFields: allowUnknownFields,
    );
  } catch (error) {
    return DeveloperRawEntry(
      id: id,
      name: name,
      key: prefKey,
      type: type,
      rawValue: null,
      status: DeveloperReadStatus.failed,
      sensitivity: sensitivity,
      errorMessage: 'Parse failed: ${error.runtimeType}',
    );
  }
}

Map<String, dynamic> decodeJsonMap(dynamic raw) {
  if (raw is Map) return Map<String, dynamic>.from(raw);
  throw const FormatException('Expected JSON object');
}

List<dynamic> decodeJsonList(dynamic raw) {
  if (raw is List) return List<dynamic>.from(raw);
  throw const FormatException('Expected JSON array');
}

DateTime? maxDate(Iterable<DateTime?> dates) {
  DateTime? result;
  for (final date in dates) {
    if (date == null) continue;
    if (result == null || date.isAfter(result)) result = date;
  }
  return result;
}
