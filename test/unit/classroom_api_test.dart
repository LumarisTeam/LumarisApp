import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:ios_club_app/core/services/network_exception.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/request_cache.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/apis/classroom_api.dart';
import 'package:ios_club_app/features/education/models/classroom_models.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PrefsService.init();
    tempDir = await Directory.systemTemp.createTemp('classroom_api_test_');
    Hive.init(tempDir.path);
    await RequestCache.instance.initialize();
  });

  setUp(() async {
    await PrefsService.instance.clear();
    await RequestCache.instance.clear();
    EduHttpClientManager.resetForTest();
    EduHttpClientManager.initialize(
      school: School(
        code: 'XAUAT',
        name: '西安建筑科技大学',
        website: 'https://xauatapi.xauat.site/v1',
        features: const [],
        createdAt: DateTime(2024, 1, 1),
        updatedAt: DateTime(2024, 1, 1),
      ),
    );
  });

  tearDown(() {
    EduHttpClientManager.resetForTest();
  });

  tearDownAll(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> storeCookie() async {
    await PrefsService.instance.setString(
      PrefsKeys.USER_DATA,
      jsonEncode(<String, dynamic>{
        'studentId': '1',
        'cookie': '__pstsid__=session-id; SESSION=session-token',
      }),
    );
  }

  void addInterceptor(
    Future<Response<dynamic>> Function(RequestOptions) responder,
  ) {
    EduHttpClientManager.instance.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          handler.resolve(await responder(options));
        },
      ),
    );
  }

  group('ClassroomApi', () {
    test('should_request_swjw_with_cookie_and_json_headers', () async {
      await storeCookie();
      late RequestOptions captured;
      addInterceptor((options) async {
        captured = options;
        return Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          data: <dynamic>[
            <String, dynamic>{
              'time': '08:00-08:50',
              'name': '第一节',
              'value': '1',
              'dayPart': 'MORNING',
            },
          ],
        );
      });

      final units = await ClassroomApi().getUnits(2);

      expect(units, hasLength(1));
      expect(units.single.value, '1');
      expect(units.single.name, '第一节');
      expect(
        captured.uri.toString(),
        'https://swjw.xauat.edu.cn/student/ws/room-borrow/get-unit-campus?campusId=2',
      );
      expect(captured.followRedirects, isFalse);
      expect(captured.headers['Cookie'], contains('__pstsid__'));
      expect(captured.headers['Origin'], 'https://swjw.xauat.edu.cn');
      expect(
        captured.headers['Referer'],
        'https://swjw.xauat.edu.cn/student/for-std/room-free',
      );
      expect(captured.headers['X-Requested-With'], 'XMLHttpRequest');
    });

    test('should_throw_authentication_when_server_redirects', () async {
      await storeCookie();
      EduHttpClientManager.instance.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response<dynamic>(
                  requestOptions: options,
                  statusCode: 302,
                  headers: Headers.fromMap(<String, List<String>>{
                    'location': <String>[
                      'https://swjw.xauat.edu.cn/student/login',
                    ],
                  }),
                ),
                type: DioExceptionType.badResponse,
              ),
            );
          },
        ),
      );

      expect(
        () => ClassroomApi().getBuildings(2),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('should_throw_authentication_when_body_is_login_html', () async {
      await storeCookie();
      addInterceptor((options) async {
        return Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          data: '<!DOCTYPE html><html><body>登录</body></html>',
        );
      });

      expect(
        () => ClassroomApi().getUnits(2),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('should_post_query_payload_and_parse_room_list', () async {
      await storeCookie();
      late RequestOptions captured;
      addInterceptor((options) async {
        captured = options;
        return Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          data: <String, dynamic>{
            'roomList': <dynamic>[
              <String, dynamic>{
                'id': 1281,
                'nameZh': '主楼307',
                'building': <String, dynamic>{
                  'id': 58,
                  'nameZh': '主楼',
                  'campus': <String, dynamic>{'id': 2, 'nameZh': '雁塔校区'},
                },
                'roomType': <String, dynamic>{'id': 28, 'nameZh': '设计室'},
                'floor': 3,
                'seatsForLesson': 11,
                'remark': null,
              },
            ],
          },
        );
      });

      final rooms = await ClassroomApi().queryFreeRooms(
        const FreeRoomQuery(
          campusId: 2,
          buildingId: 58,
          roomTypeId: 0,
          date: '2026-12-01',
          units: <String>['1', '2'],
        ),
      );

      expect(rooms, hasLength(1));
      expect(rooms.single.name, '主楼307');
      expect(rooms.single.buildingName, '主楼');
      expect(
        captured.uri.toString(),
        'https://swjw.xauat.edu.cn/student/ws/room-borrow/free-list',
      );
      expect(captured.method, 'POST');
      final body = captured.data as Map<String, dynamic>;
      expect(body['buildingId'], '58');
      expect(body['campusId'], '2');
      expect(
        (body['dateTimeSegmentCmd'] as Map<String, dynamic>)['units'],
        <String>['1', '2'],
      );
    });
  });

  group('resolveClassroomOrigin', () {
    School school({String eduSystemUrl = ''}) {
      return School(
        code: 'XAUAT',
        name: '西安建筑科技大学',
        website: 'https://xauatapi.xauat.site/v1',
        eduSystemUrl: eduSystemUrl,
        features: const [],
        createdAt: DateTime(2024, 1, 1),
        updatedAt: DateTime(2024, 1, 1),
      );
    }

    test('should_use_edu_system_url_origin', () {
      expect(
        resolveClassroomOrigin(
          school(
            eduSystemUrl: 'https://swjw.xauat.edu.cn/student/login?refer=home',
          ),
        ),
        'https://swjw.xauat.edu.cn',
      );
    });

    test('should_fallback_to_xauat_when_url_missing', () {
      expect(resolveClassroomOrigin(null), 'https://swjw.xauat.edu.cn');
      expect(resolveClassroomOrigin(school()), 'https://swjw.xauat.edu.cn');
    });
  });
}
