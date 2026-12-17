/// 空教室查询（EduApi `/v1/classroom`）使用的模型。
library;

/// 校区 / 教学楼 / 教室类型的通用选项。
class ClassroomOption {
  const ClassroomOption({required this.id, required this.name});

  final int id;
  final String name;

  factory ClassroomOption.fromJson(Map<String, dynamic> json) {
    return ClassroomOption(
      id: _asInt(json['id']),
      name: _asString(json['name']),
    );
  }
}

/// 节次（第一节课 … 第十二节课），按校区不同。
class ClassroomUnit {
  const ClassroomUnit({
    required this.value,
    required this.name,
    required this.time,
    required this.dayPart,
  });

  /// 接口里是字符串："1".."12"。
  final String value;
  final String name;

  /// 例如 `08:00-08:50`。
  final String time;

  /// MORNING / NOON / AFTERNOON / EVENING。
  final String dayPart;

  /// 节次序号，`value` 不是数字时返回 0。
  int get number => int.tryParse(value) ?? 0;

  factory ClassroomUnit.fromJson(Map<String, dynamic> json) {
    return ClassroomUnit(
      value: _asString(json['value']),
      name: _asString(json['name']),
      time: _asString(json['time']),
      dayPart: _asString(json['dayPart']),
    );
  }
}

/// 一间空闲教室（后端已把建筑、校区、教室类型展平）。
class FreeRoom {
  const FreeRoom({
    required this.id,
    required this.name,
    required this.buildingName,
    required this.campusName,
    required this.roomTypeName,
    required this.floor,
    required this.seats,
    required this.remark,
  });

  final int id;
  final String name;
  final String buildingName;
  final String campusName;
  final String roomTypeName;
  final int floor;
  final int seats;
  final String remark;

  factory FreeRoom.fromJson(Map<String, dynamic> json) {
    return FreeRoom(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      buildingName: _asString(json['buildingName']),
      campusName: _asString(json['campusName']),
      roomTypeName: _asString(json['roomTypeName']),
      floor: _asInt(json['floor']),
      seats: _asInt(json['seats']),
      remark: _asString(json['remark']),
    );
  }
}

/// 筛选表单所需的全部数据（`GET /v1/classroom/filters` 的 `data`）。
class ClassroomFilters {
  const ClassroomFilters({
    required this.campuses,
    required this.roomTypes,
    required this.units,
    required this.buildings,
  });

  static const ClassroomFilters empty = ClassroomFilters(
    campuses: <ClassroomOption>[],
    roomTypes: <ClassroomOption>[],
    units: <ClassroomUnit>[],
    buildings: <ClassroomOption>[],
  );

  final List<ClassroomOption> campuses;
  final List<ClassroomOption> roomTypes;
  final List<ClassroomUnit> units;
  final List<ClassroomOption> buildings;

  factory ClassroomFilters.fromJson(Map<String, dynamic> json) {
    return ClassroomFilters(
      campuses: _optionList(json['campuses']),
      roomTypes: _optionList(json['roomTypes']),
      units: _asMapList(json['units']).map(ClassroomUnit.fromJson).toList(),
      buildings: _optionList(json['buildings']),
    );
  }
}

/// `POST /v1/classroom/free-rooms` 的请求体。
class FreeRoomQuery {
  const FreeRoomQuery({
    required this.campusId,
    required this.buildingId,
    required this.roomTypeId,
    required this.date,
    required this.units,
    this.minSeats,
  });

  final int campusId;

  /// 0 表示全部教学楼。
  final int buildingId;

  /// 0 表示全部类型。
  final int roomTypeId;

  /// `yyyy-MM-dd`。
  final String date;

  /// 节次 value 列表，例如 `["1", "2"]`。
  final List<String> units;

  /// 最低容量，null 表示不限。
  final int? minSeats;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'campusId': campusId,
      'buildingId': buildingId,
      'roomTypeId': roomTypeId,
      'date': date,
      'units': units,
      'minSeats': minSeats,
    };
  }
}

List<ClassroomOption> _optionList(Object? value) =>
    _asMapList(value).map(ClassroomOption.fromJson).toList();

List<Map<String, dynamic>> _asMapList(Object? value) {
  if (value is! List) return const <Map<String, dynamic>>[];
  return value
      .whereType<Map<dynamic, dynamic>>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList();
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

String _asString(Object? value) => value?.toString() ?? '';
