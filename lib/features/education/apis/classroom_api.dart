import '../../../core/services/network_exception.dart';
import '../../../core/utils/app_logger.dart';
import '../models/api_response.dart';
import '../models/classroom_models.dart';
import '../services/edu_http_client_manager.dart';

/// 空教室查询的数据来源。
///
/// 抽成接口是为了让 [EmptyClassroomNotifier] 可以在单测里注入假实现。
abstract interface class ClassroomRepository {
  /// 筛选表单数据：校区、教室类型、该校区节次与教学楼。
  Future<ClassroomFilters> getFilters(int campusId);

  /// 查询空闲教室。
  Future<List<FreeRoom>> queryFreeRooms(FreeRoomQuery query);
}

/// 空教室查询接口（EduApi `/v1/classroom`）。
///
/// Cookie 注入、401 自动重登录、429 冷却都由 [EduHttpClient] 统一处理。
class ClassroomApi implements ClassroomRepository {
  @override
  Future<ClassroomFilters> getFilters(int campusId) async {
    try {
      final dynamic raw = await EduHttpClientManager.instance.get(
        '/classroom/filters',
        queryParameters: <String, dynamic>{'campusId': campusId},
        bypassCache: true,
      );
      final ApiResponse<ClassroomFilters> response =
          ApiResponse<ClassroomFilters>.parsed(
            raw,
            (data) => ClassroomFilters.fromJson(
              Map<String, dynamic>.from(data as Map),
            ),
          );
      return response.data ?? ClassroomFilters.empty;
    } on NetworkException {
      rethrow;
    } catch (error, stackTrace) {
      AppLogger.error('解析空教室筛选条件失败', error: error, stackTrace: stackTrace);
      throw NetworkException('空教室请求失败', -1);
    }
  }

  @override
  Future<List<FreeRoom>> queryFreeRooms(FreeRoomQuery query) async {
    try {
      final dynamic raw = await EduHttpClientManager.instance.post(
        '/classroom/free-rooms',
        data: query.toJson(),
      );
      final ApiResponse<List<FreeRoom>> response =
          ApiResponse<List<FreeRoom>>.parsed(
            raw,
            (data) => (data as List<dynamic>)
                .whereType<Map<dynamic, dynamic>>()
                .map(
                  (item) => FreeRoom.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList(),
          );
      return response.data ?? const <FreeRoom>[];
    } on NetworkException {
      rethrow;
    } catch (error, stackTrace) {
      AppLogger.error('解析空教室结果失败', error: error, stackTrace: stackTrace);
      throw NetworkException('空教室请求失败', -1);
    }
  }
}
