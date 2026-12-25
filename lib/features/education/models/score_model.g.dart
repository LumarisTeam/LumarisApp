// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'score_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class ScoreModelAdapter extends TypeAdapter<ScoreModel> {
  @override
  final typeId = 1;

  @override
  ScoreModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    dynamic field0, field1, field2, field3, field4, field5, field6, field7;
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
        default:
          reader.read();
      }
    }
    return ScoreModel(
      name: field0 == null ? '' : field0 as String,
      lessonCode: field1 == null ? '' : field1 as String,
      lessonName: field2 == null ? '' : field2 as String,
      grade: field3 == null ? '' : field3 as String,
      gpa: field4 == null ? '' : field4 as String,
      gradeDetail: field5 == null ? '' : field5 as String,
      credit: field6 == null ? '' : field6 as String,
      isMinor: field7 == null ? false : field7 as bool,
    );
  }

  @override
  void write(BinaryWriter writer, ScoreModel obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.name)
      ..writeByte(1)
      ..write(obj.lessonCode)
      ..writeByte(2)
      ..write(obj.lessonName)
      ..writeByte(3)
      ..write(obj.grade)
      ..writeByte(4)
      ..write(obj.gpa)
      ..writeByte(5)
      ..write(obj.gradeDetail)
      ..writeByte(6)
      ..write(obj.credit)
      ..writeByte(7)
      ..write(obj.isMinor);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScoreModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class ScoreListAdapter extends TypeAdapter<ScoreList> {
  @override
  final typeId = 2;

  @override
  ScoreList read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    dynamic field0, field1;
    for (var i = 0; i < numOfFields; i++) {
      switch (reader.readByte()) {
        case 0:
          field0 = reader.read();
        case 1:
          field1 = reader.read();
        default:
          reader.read();
      }
    }
    return ScoreList(
      semester: field1 as SemesterModel,
      list: (field0 as List).cast<ScoreModel>(),
    );
  }

  @override
  void write(BinaryWriter writer, ScoreList obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.list)
      ..writeByte(1)
      ..write(obj.semester);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScoreListAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ScoreModel _$ScoreModelFromJson(Map<String, dynamic> json) => ScoreModel(
  name: json['name'] == null ? '' : parseSchemaString(json['name']),
  lessonCode: json['lessonCode'] == null
      ? ''
      : parseSchemaString(json['lessonCode']),
  lessonName: json['lessonName'] == null
      ? ''
      : parseSchemaString(json['lessonName']),
  grade: json['grade'] == null ? '' : parseSchemaString(json['grade']),
  gpa: json['gpa'] == null ? '' : parseSchemaString(json['gpa']),
  gradeDetail: json['gradeDetail'] == null
      ? ''
      : parseSchemaString(json['gradeDetail']),
  credit: json['credit'] == null ? '' : parseSchemaString(json['credit']),
  isMinor: json['isMinor'] == null ? false : parseSchemaBool(json['isMinor']),
);

Map<String, dynamic> _$ScoreModelToJson(ScoreModel instance) =>
    <String, dynamic>{
      'name': instance.name,
      'lessonCode': instance.lessonCode,
      'lessonName': instance.lessonName,
      'grade': instance.grade,
      'gpa': instance.gpa,
      'gradeDetail': instance.gradeDetail,
      'credit': instance.credit,
      'isMinor': instance.isMinor,
    };

ScoreList _$ScoreListFromJson(Map<String, dynamic> json) => ScoreList(
  semester: SemesterModel.fromJson(json['semester'] as Map<String, dynamic>),
  list: (json['list'] as List<dynamic>)
      .map((e) => ScoreModel.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$ScoreListToJson(ScoreList instance) => <String, dynamic>{
  'list': instance.list.map((e) => e.toJson()).toList(),
  'semester': instance.semester.toJson(),
};
