// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'course_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class CourseModelAdapter extends TypeAdapter<CourseModel> {
  @override
  final typeId = 0;

  @override
  CourseModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    dynamic field0,
        field1,
        field2,
        field3,
        field4,
        field5,
        field6,
        field7,
        field8,
        field9,
        field10,
        field11,
        field12,
        field13,
        field14;
    for (var i = 0; i < numOfFields; i++) {
      switch (reader.readByte()) {
        case 0:
          field0 = reader.read();
        case 1:
          field1 = reader.read();
        case 2:
          field2 = reader.read();
        case 3:
          field3 = reader.read();
        case 4:
          field4 = reader.read();
        case 5:
          field5 = reader.read();
        case 6:
          field6 = reader.read();
        case 7:
          field7 = reader.read();
        case 8:
          field8 = reader.read();
        case 9:
          field9 = reader.read();
        case 10:
          field10 = reader.read();
        case 11:
          field11 = reader.read();
        case 12:
          field12 = reader.read();
        case 13:
          field13 = reader.read();
        case 14:
          field14 = reader.read();
        default:
          reader.read();
      }
    }
    return CourseModel(
      weekIndexes: (field0 as List?)?.cast<int>(),
      teachers: (field1 as List?)?.cast<String>(),
      room: field2 as String?,
      courseName: field3 as String?,
      courseCode: field4 as String?,
      weekday: (field5 as num?)?.toInt(),
      startUnit: (field6 as num?)?.toInt(),
      endUnit: (field7 as num?)?.toInt(),
      credits: field8 as String?,
      lessonId: field9 as String?,
      campus: field10 as String?,
      isCustom: field11 as bool?,
      isCustomTime: field12 as bool?,
      customStartTime: field13 as String?,
      customEndTime: field14 as String?,
    );
  }

  @override
  void write(BinaryWriter writer, CourseModel obj) {
    writer
      ..writeByte(15)
      ..writeByte(0)
      ..write(obj.weekIndexes)
      ..writeByte(1)
      ..write(obj.teachers)
      ..writeByte(2)
      ..write(obj.room)
      ..writeByte(3)
      ..write(obj.courseName)
      ..writeByte(4)
      ..write(obj.courseCode)
      ..writeByte(5)
      ..write(obj.weekday)
      ..writeByte(6)
      ..write(obj.startUnit)
      ..writeByte(7)
      ..write(obj.endUnit)
      ..writeByte(8)
      ..write(obj.credits)
      ..writeByte(9)
      ..write(obj.lessonId)
      ..writeByte(10)
      ..write(obj.campus)
      ..writeByte(11)
      ..write(obj.isCustom)
      ..writeByte(12)
      ..write(obj.isCustomTime)
      ..writeByte(13)
      ..write(obj.customStartTime)
      ..writeByte(14)
      ..write(obj.customEndTime);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CourseModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CourseModel _$CourseModelFromJson(Map<String, dynamic> json) => CourseModel(
  weekIndexes: parseSchemaIntList(json['weekIndexes']),
  teachers: parseSchemaStringList(json['teachers']),
  room: parseSchemaString(json['room']),
  courseName: parseSchemaString(json['courseName']),
  courseCode: parseSchemaString(json['courseCode']),
  weekday: parseSchemaInt(json['weekday']),
  startUnit: parseSchemaInt(json['startUnit']),
  endUnit: parseSchemaInt(json['endUnit']),
  credits: parseSchemaString(json['credits']),
  lessonId: parseSchemaString(json['lessonId']),
  campus: parseSchemaString(json['campus']),
  isCustom: parseSchemaBool(json['isCustom']),
  isCustomTime: parseSchemaBool(json['isCustomTime']),
  customStartTime: parseSchemaString(json['customStartTime']),
  customEndTime: parseSchemaString(json['customEndTime']),
);

Map<String, dynamic> _$CourseModelToJson(CourseModel instance) =>
    <String, dynamic>{
      'weekIndexes': instance.weekIndexes,
      'teachers': instance.teachers,
      'room': instance.room,
      'courseName': instance.courseName,
      'courseCode': instance.courseCode,
      'weekday': instance.weekday,
      'startUnit': instance.startUnit,
      'endUnit': instance.endUnit,
      'credits': instance.credits,
      'lessonId': instance.lessonId,
      'campus': instance.campus,
      'isCustom': instance.isCustom,
      'isCustomTime': instance.isCustomTime,
      'customStartTime': instance.customStartTime,
      'customEndTime': instance.customEndTime,
    };
