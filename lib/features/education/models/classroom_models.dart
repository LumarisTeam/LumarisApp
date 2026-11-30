/// 空教室查询（教务 `room-free` 页面）使用的模型。
///
/// 这些接口返回的是教务系统内部的 JSON（字段多为 `nameZh`、`seatsForLesson`），
/// 与 App 的 `/v1` 代理契约不同，因此单独放在这里，手写容错解析。
library;

/// 校区 / 教学楼 / 教室类型的通用选项。
class ClassroomOption {
  const ClassroomOption({required this.id, required this.name});

  final int id;
  final String name;

  factory ClassroomOption.fromJson(Map<String, dynamic> json) {
    return ClassroomOption(id: _asInt(json['id']), name: _nameOf(json));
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

/// `free-list` 返回的一间空闲教室（把嵌套的 building/campus/roomType 展平）。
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
    final Object? building = json['building'];
    final Object? campus = building is Map ? building['campus'] : null;
    final Object? roomType = json['roomType'];
    return FreeRoom(
      id: _asInt(json['id']),
      name: _nameOf(json),
      buildingName: building is Map ? _nameOf(building) : '',
      campusName: campus is Map ? _nameOf(campus) : '',
      roomTypeName: roomType is Map ? _nameOf(roomType) : '',
      floor: _asInt(json['floor']),
      seats: _asInt(json['seatsForLesson']),
      remark: _asString(json['remark']),
    );
  }
}

/// `POST /ws/room-borrow/free-list` 的请求体。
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

  /// 0 表示全部教学楼（接口传空字符串）。
  final int buildingId;

  /// 0 表示全部类型（接口传 null）。
  final int roomTypeId;

  /// `yyyy-MM-dd`。
  final String date;

  /// 节次 value 列表，例如 `["1", "2"]`。
  final List<String> units;

  /// 最低容量，null 表示不限。
  final int? minSeats;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'buildingId': buildingId == 0 ? '' : '$buildingId',
      'campusId': '$campusId',
      'roomId': '',
      'dateTimeSegmentCmd': <String, dynamic>{
        'startDateTime': date,
        'endDateTime': date,
        'startTime': '',
        'endTime': '',
        'weekdays': <String>[],
        'units': units,
      },
      'roomType': roomTypeId == 0 ? null : roomTypeId,
      'seatsForLessonGte': minSeats?.toString() ?? '',
      'hasDataPermission': false,
    };
  }
}

/// 网页源码里写死的校区列表。
const List<ClassroomOption> classroomCampuses = <ClassroomOption>[
  ClassroomOption(id: 1, name: '默认校区'),
  ClassroomOption(id: 2, name: '雁塔校区'),
  ClassroomOption(id: 3, name: '东校区'),
  ClassroomOption(id: 4, name: '草堂校区'),
];

/// 网页源码里写死的教室类型列表。
const List<ClassroomOption> classroomRoomTypes = <ClassroomOption>[
  ClassroomOption(id: 2, name: '机房'),
  ClassroomOption(id: 3, name: '考研自习室'),
  ClassroomOption(id: 4, name: '舞蹈教室'),
  ClassroomOption(id: 5, name: '编导教室'),
  ClassroomOption(id: 6, name: '工程训练中心'),
  ClassroomOption(id: 8, name: '体育场'),
  ClassroomOption(id: 9, name: '通宵自习室'),
  ClassroomOption(id: 10, name: '校内'),
  ClassroomOption(id: 11, name: '美术教室'),
  ClassroomOption(id: 12, name: '听力教室'),
  ClassroomOption(id: 13, name: '网球场'),
  ClassroomOption(id: 14, name: '制图教室'),
  ClassroomOption(id: 15, name: '多媒体教室'),
  ClassroomOption(id: 16, name: '排球场'),
  ClassroomOption(id: 17, name: '办公室'),
  ClassroomOption(id: 18, name: '绘画教室'),
  ClassroomOption(id: 19, name: '篮球场'),
  ClassroomOption(id: 20, name: '普通教室'),
  ClassroomOption(id: 21, name: '实验室'),
  ClassroomOption(id: 22, name: '体育馆'),
  ClassroomOption(id: 24, name: '足球场'),
  ClassroomOption(id: 25, name: '雕塑教室'),
  ClassroomOption(id: 26, name: '雕塑实验室'),
  ClassroomOption(id: 27, name: '泥塑教室'),
  ClassroomOption(id: 28, name: '设计室'),
  ClassroomOption(id: 29, name: '校外'),
  ClassroomOption(id: 30, name: '智慧教室'),
];

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

String _asString(Object? value) => value?.toString() ?? '';

/// 优先取 `nameZh`，兼容只有 `name` 的对象。
String _nameOf(Map<dynamic, dynamic> json) {
  final String nameZh = _asString(json['nameZh']).trim();
  if (nameZh.isNotEmpty) return nameZh;
  final String name = _asString(json['name']).trim();
  if (name.isNotEmpty) return name;
  return _asString(json['code']).trim();
}
