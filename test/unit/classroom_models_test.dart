import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/features/education/models/classroom_models.dart';

void main() {
  group('ClassroomOption', () {
    test('should_parse_nameZh_when_building_json_has_it', () {
      final option = ClassroomOption.fromJson(<String, dynamic>{
        'id': 58,
        'nameZh': '主楼',
        'nameEn': null,
        'code': '04',
        'enabled': true,
      });

      expect(option.id, 58);
      expect(option.name, '主楼');
    });

    test('should_fall_back_to_name_when_nameZh_missing', () {
      final option = ClassroomOption.fromJson(<String, dynamic>{
        'id': 2,
        'name': '雁塔校区',
      });

      expect(option.id, 2);
      expect(option.name, '雁塔校区');
    });

    test('should_return_defaults_when_fields_missing', () {
      final option = ClassroomOption.fromJson(<String, dynamic>{});

      expect(option.id, 0);
      expect(option.name, '');
    });
  });

  group('ClassroomUnit', () {
    test('should_parse_unit_json', () {
      final unit = ClassroomUnit.fromJson(<String, dynamic>{
        'time': '08:00-08:50',
        'name': '第一节',
        'value': '1',
        'dayPart': 'MORNING',
      });

      expect(unit.value, '1');
      expect(unit.name, '第一节');
      expect(unit.time, '08:00-08:50');
      expect(unit.dayPart, 'MORNING');
    });
  });

  group('FreeRoom', () {
    test('should_flatten_nested_building_campus_and_room_type', () {
      final room = FreeRoom.fromJson(<String, dynamic>{
        'id': 1281,
        'nameZh': '主楼307',
        'code': '04093',
        'building': <String, dynamic>{
          'id': 58,
          'nameZh': '主楼',
          'campus': <String, dynamic>{'id': 2, 'nameZh': '雁塔校区'},
        },
        'roomType': <String, dynamic>{'id': 28, 'nameZh': '设计室'},
        'floor': 3,
        'seatsForLesson': 11,
        'remark': null,
      });

      expect(room.id, 1281);
      expect(room.name, '主楼307');
      expect(room.buildingName, '主楼');
      expect(room.campusName, '雁塔校区');
      expect(room.roomTypeName, '设计室');
      expect(room.floor, 3);
      expect(room.seats, 11);
      expect(room.remark, '');
    });

    test('should_tolerate_missing_nested_objects', () {
      final room = FreeRoom.fromJson(<String, dynamic>{
        'id': 1,
        'nameZh': 'A101',
      });

      expect(room.buildingName, '');
      expect(room.campusName, '');
      expect(room.roomTypeName, '');
      expect(room.floor, 0);
      expect(room.seats, 0);
    });
  });

  group('FreeRoomQuery', () {
    test('should_serialize_date_mode_payload', () {
      const query = FreeRoomQuery(
        campusId: 2,
        buildingId: 0,
        roomTypeId: 0,
        date: '2026-12-01',
        units: <String>['1', '2'],
        minSeats: 20,
      );

      final json = query.toJson();
      final cmd = json['dateTimeSegmentCmd'] as Map<String, dynamic>;

      expect(json['buildingId'], '');
      expect(json['campusId'], '2');
      expect(json['roomId'], '');
      expect(cmd['startDateTime'], '2026-12-01');
      expect(cmd['endDateTime'], '2026-12-01');
      expect(cmd['startTime'], '');
      expect(cmd['endTime'], '');
      expect(cmd['weekdays'], isEmpty);
      expect(cmd['units'], <String>['1', '2']);
      expect(cmd.containsKey('weeks'), isFalse);
      expect(json['roomType'], isNull);
      expect(json['seatsForLessonGte'], '20');
      expect(json['hasDataPermission'], isFalse);
    });

    test('should_send_building_and_room_type_when_selected', () {
      const query = FreeRoomQuery(
        campusId: 2,
        buildingId: 58,
        roomTypeId: 20,
        date: '2026-12-01',
        units: <String>['3'],
      );

      final json = query.toJson();

      expect(json['buildingId'], '58');
      expect(json['roomType'], 20);
      expect(json['seatsForLessonGte'], '');
    });
  });
}
