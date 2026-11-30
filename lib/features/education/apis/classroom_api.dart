import 'package:dio/dio.dart';

import '../../../core/services/network_exception.dart';
import '../../../core/utils/app_logger.dart';
import '../../basic/models/school.dart';
import '../models/classroom_models.dart';
import '../services/edu_http_client_manager.dart';

/// 空教室查询的数据来源。
///
/// 抽成接口是为了让 [EmptyClassroomNotifier] 可以在单测里注入假实现。
abstract interface class ClassroomRepository {
  /// 当前校区的节次列表。
  Future<List<ClassroomUnit>> getUnits(int campusId);

  /// 当前校区的教学楼列表。
  Future<List<ClassroomOption>> getBuildings(int campusId);

  /// 查询空闲教室。
  Future<List<FreeRoom>> queryFreeRooms(FreeRoomQuery query);
}

/// 从学校配置推导教务系统 origin。
///
/// `School.eduSystemUrl` 形如
/// `https://swjw.xauat.edu.cn/student/login?refer=...`，取 origin 即可拼出
/// `/student/ws/...`。未配置时回退到 XAUAT 的教务地址。
String resolveClassroomOrigin(School? school) {
  final String raw = school?.eduSystemUrl.trim() ?? '';
  final Uri? uri = Uri.tryParse(raw);
  if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
    return uri.origin;
  }
  return 'https://swjw.xauat.edu.cn';
}

/// 教务系统「空闲教室查询」接口。
///
/// 这些接口不在 `xauatapi` 代理里，直接请求 swjw 教务系统。认证沿用
/// [EduHttpClient] 的拦截器：它会把登录后保存的 Cookie 写入 `Cookie` 头。
class ClassroomApi implements ClassroomRepository {
  ClassroomApi({String origin = 'https://swjw.xauat.edu.cn'})
    : _origin = origin.endsWith('/')
          ? origin.substring(0, origin.length - 1)
          : origin;

  final String _origin;

  String get _base => '$_origin/student';

  Options _options({Duration receiveTimeout = const Duration(seconds: 15)}) {
    return Options(
      // 未登录时教务会 302 到登录页；关掉跟随重定向，才能识别成认证失败，
      // 而不是把登录页 HTML 当成业务数据。
      followRedirects: false,
      receiveTimeout: receiveTimeout,
      headers: <String, dynamic>{
        'Origin': _origin,
        'Referer': '$_base/for-std/room-free',
        'X-Requested-With': 'XMLHttpRequest',
      },
    );
  }

  @override
  Future<List<ClassroomUnit>> getUnits(int campusId) async {
    final dynamic raw = await _guard(
      () => EduHttpClientManager.instance.get(
        '$_base/ws/room-borrow/get-unit-campus',
        queryParameters: <String, dynamic>{'campusId': campusId},
        bypassCache: true,
        options: _options(),
      ),
    );
    return _parseList(raw, ClassroomUnit.fromJson);
  }

  @override
  Future<List<ClassroomOption>> getBuildings(int campusId) async {
    final dynamic raw = await _guard(
      () => EduHttpClientManager.instance.get(
        '$_base/ws/room/get-buildings',
        queryParameters: <String, dynamic>{
          'campusId': campusId,
          'hasDataPermission': false,
        },
        bypassCache: true,
        options: _options(),
      ),
    );
    return _parseList(raw, ClassroomOption.fromJson);
  }

  @override
  Future<List<FreeRoom>> queryFreeRooms(FreeRoomQuery query) async {
    final dynamic raw = await _guard(
      () => EduHttpClientManager.instance.post(
        '$_base/ws/room-borrow/free-list',
        data: query.toJson(),
        options: _options(receiveTimeout: const Duration(seconds: 30)),
      ),
    );
    if (raw is! Map) {
      throw NetworkException('空教室数据格式错误', -1);
    }
    final Object? roomList = raw['roomList'];
    if (roomList is! List) return const <FreeRoom>[];
    return roomList
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => FreeRoom.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<dynamic> _guard(Future<dynamic> Function() request) async {
    try {
      final dynamic raw = await request();
      if (raw is! List && raw is! Map) {
        throw AuthenticationException('教务系统登录已失效');
      }
      return raw;
    } on AuthenticationException {
      rethrow;
    } on NetworkException catch (error) {
      if (_isRedirectStatus(error.statusCode)) {
        throw AuthenticationException('教务系统登录已失效');
      }
      rethrow;
    } catch (error, stackTrace) {
      AppLogger.error('空教室请求失败', error: error, stackTrace: stackTrace);
      throw NetworkException('空教室请求失败', -1);
    }
  }

  List<T> _parseList<T>(
    dynamic raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final Object? data = raw is Map ? (raw['data'] ?? raw['roomList']) : raw;
    if (data is! List) {
      throw NetworkException('空教室数据格式错误', -1);
    }
    return data
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  bool _isRedirectStatus(int? statusCode) {
    return statusCode != null && statusCode >= 300 && statusCode < 400;
  }
}
