import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:ios_club_app/core/services/network_exception.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/request_cache.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/apis/classroom_api.dart';
import 'package:ios_club_app/features/education/models/classroom_models.dart';
import 'package:ios_club_app/features/education/services/edu_http_client.dart';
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
    EduHttpClient.resetReloginStateForTest();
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
    EduHttpClient.resetReloginStateForTest();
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
    test('should_get_filters_from_eduapi_with_cookie', () async {
      await storeCookie();
      late RequestOptions captured;
      addInterceptor((options) async {
        captured = options;
        return Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          data: <String, dynamic>{
            'code': 0,
            'message': 'ok',
            'data': <String, dynamic>{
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
            },
          },
        );
      });

      final filters = await ClassroomApi().getFilters(2);

      expect(filters.campuses.single.name, '雁塔校区');
      expect(filters.roomTypes.single.id, 28);
      expect(filters.units.single.name, '第一节');
      expect(filters.buildings.single.name, '主楼');
      expect(
        captured.uri.toString(),
        'https://xauatapi.xauat.site/v1/classroom/filters?campusId=2',
      );
      expect(captured.method, 'GET');
      expect(captured.headers['Cookie'], contains('__pstsid__'));
    });

    test('should_post_free_rooms_to_eduapi_and_parse_rooms', () async {
      await storeCookie();
      late RequestOptions captured;
      addInterceptor((options) async {
        captured = options;
        return Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          data: <String, dynamic>{
            'code': 0,
            'message': 'ok',
            'total': 1,
            'data': <dynamic>[
              <String, dynamic>{
                'id': 1281,
                'name': '主楼307',
                'buildingName': '主楼',
                'campusName': '雁塔校区',
                'roomTypeName': '设计室',
                'floor': 3,
                'seats': 11,
                'remark': '',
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
          minSeats: 20,
        ),
      );

      expect(rooms, hasLength(1));
      expect(rooms.single.name, '主楼307');
      expect(rooms.single.buildingName, '主楼');
      expect(rooms.single.seats, 11);
      expect(
        captured.uri.toString(),
        'https://xauatapi.xauat.site/v1/classroom/free-rooms',
      );
      expect(captured.method, 'POST');
      expect(captured.headers['Cookie'], contains('__pstsid__'));
      expect(captured.data, <String, dynamic>{
        'campusId': 2,
        'buildingId': 58,
        'roomTypeId': 0,
        'date': '2026-12-01',
        'units': <String>['1', '2'],
        'minSeats': 20,
      });
    });

    test('should_throw_authentication_when_backend_returns_401', () async {
      await storeCookie();
      // 跳过自动重登录，直接验证 401 最终映射成 AuthenticationException。
      EduHttpClient.setLastLoginFailTimeForTest(
        DateTime.now().millisecondsSinceEpoch,
      );
      EduHttpClientManager.instance.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response<dynamic>(
                  requestOptions: options,
                  statusCode: 401,
                  data: <String, dynamic>{
                    'code': 20001,
                    'message': '认证失败，请重新登录',
                  },
                ),
                type: DioExceptionType.badResponse,
              ),
            );
          },
        ),
      );

      expect(
        () => ClassroomApi().getFilters(2),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('should_map_backend_param_error_to_network_exception', () async {
      await storeCookie();
      EduHttpClientManager.instance.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response<dynamic>(
                  requestOptions: options,
                  statusCode: 400,
                  data: <String, dynamic>{
                    'code': 10001,
                    'message': 'campusId 必须为正整数',
                  },
                ),
                type: DioExceptionType.badResponse,
              ),
            );
          },
        ),
      );

      await expectLater(
        () => ClassroomApi().queryFreeRooms(
          const FreeRoomQuery(
            campusId: 0,
            buildingId: 0,
            roomTypeId: 0,
            date: '2026-12-01',
            units: <String>['1'],
          ),
        ),
        throwsA(
          isA<NetworkException>()
              .having((error) => error.statusCode, 'statusCode', 400)
              .having((error) => error.apiCode, 'apiCode', 10001),
        ),
      );
    });
  });
}
