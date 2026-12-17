import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/features/education/models/classroom_models.dart';

void main() {
  group('ClassroomOption', () {
    test('should_parse_id_and_name', () {
      final option = ClassroomOption.fromJson(<String, dynamic>{
        'id': 58,
        'name': '主楼',
      });

      expect(option.id, 58);
      expect(option.name, '主楼');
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
    test('should_parse_flat_backend_json', () {
      final room = FreeRoom.fromJson(<String, dynamic>{
        'id': 1281,
        'name': '主楼307',
        'buildingName': '主楼',
        'campusName': '雁塔校区',
        'roomTypeName': '设计室',
        'floor': 3,
        'seats': 11,
        'remark': '',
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

    test('should_tolerate_missing_fields', () {
      final room = FreeRoom.fromJson(<String, dynamic>{
        'id': 1,
        'name': 'A101',
      });

      expect(room.buildingName, '');
      expect(room.campusName, '');
      expect(room.roomTypeName, '');
      expect(room.floor, 0);
      expect(room.seats, 0);
      expect(room.remark, '');
    });
  });

  group('ClassroomFilters', () {
    test('should_parse_all_lists', () {
      final filters = ClassroomFilters.fromJson(<String, dynamic>{
        'campuses': <dynamic>[
          <String, dynamic>{'id': 2, 'name': '雁塔校区'},
        ],
        'roomTypes': <dynamic>[
          <String, dynamic>{'id': 28, 'name': '设计室'},
        ],
        'units': <dynamic>[
          <String, dynamic>{
            'value': '1',
            'name': '第一节',
            'time': '08:00-08:50',
            'dayPart': 'MORNING',
          },
        ],
        'buildings': <dynamic>[
          <String, dynamic>{'id': 58, 'name': '主楼'},
        ],
      });

      expect(filters.campuses.single.name, '雁塔校区');
      expect(filters.roomTypes.single.id, 28);
      expect(filters.units.single.value, '1');
      expect(filters.buildings.single.name, '主楼');
    });

    test('should_tolerate_missing_or_invalid_lists', () {
      final filters = ClassroomFilters.fromJson(<String, dynamic>{
        'campuses': null,
        'units': <dynamic>['bad'],
      });

      expect(filters.campuses, isEmpty);
      expect(filters.roomTypes, isEmpty);
      expect(filters.units, isEmpty);
      expect(filters.buildings, isEmpty);
    });
  });

  group('FreeRoomQuery', () {
    test('should_serialize_backend_request_body', () {
      const query = FreeRoomQuery(
        campusId: 2,
        buildingId: 0,
        roomTypeId: 0,
        date: '2026-12-01',
        units: <String>['1', '2'],
        minSeats: 20,
      );

      final json = query.toJson();

      expect(json, <String, dynamic>{
        'campusId': 2,
        'buildingId': 0,
        'roomTypeId': 0,
        'date': '2026-12-01',
        'units': <String>['1', '2'],
        'minSeats': 20,
      });
    });

    test('should_send_selected_building_room_type_and_null_min_seats', () {
      const query = FreeRoomQuery(
        campusId: 2,
        buildingId: 58,
        roomTypeId: 20,
        date: '2026-12-01',
        units: <String>['3'],
      );

      final json = query.toJson();

      expect(json['buildingId'], 58);
      expect(json['roomTypeId'], 20);
      expect(json.containsKey('minSeats'), isTrue);
      expect(json['minSeats'], isNull);
    });
  });
}
