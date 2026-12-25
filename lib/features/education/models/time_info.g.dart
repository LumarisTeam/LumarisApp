// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'time_info.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TimeInfo _$TimeInfoFromJson(Map<String, dynamic> json) => TimeInfo(
  startTime: json['startTime'] as String?,
  endTime: json['endTime'] as String?,
  semester: json['semester'] as String?,
);

Map<String, dynamic> _$TimeInfoToJson(TimeInfo instance) => <String, dynamic>{
  'startTime': ?instance.startTime,
  'endTime': ?instance.endTime,
  'semester': ?instance.semester,
};
