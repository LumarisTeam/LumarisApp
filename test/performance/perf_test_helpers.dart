import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';

/// 按 test.md 规范计算向上取整排名的百分位数（P50 / P95）。
class PerfStats {
  const PerfStats({
    required this.samples,
    required this.p50,
    required this.p95,
    required this.min,
    required this.max,
  });

  final List<double> samples;
  final double p50;
  final double p95;
  final double min;
  final double max;

  factory PerfStats.fromSamples(List<double> rawSamples) {
    if (rawSamples.isEmpty) {
      return const PerfStats(samples: [], p50: 0, p95: 0, min: 0, max: 0);
    }
    final sorted = List<double>.of(rawSamples)..sort();
    return PerfStats(
      samples: List<double>.unmodifiable(sorted),
      p50: _percentile(sorted, 0.50),
      p95: _percentile(sorted, 0.95),
      min: sorted.first,
      max: sorted.last,
    );
  }

  static double _percentile(List<double> sorted, double ratio) {
    final rank = (sorted.length * ratio).ceil();
    final index = math.max(0, math.min(sorted.length - 1, rank - 1));
    return sorted[index];
  }

  String formatSummary(String label) {
    return '$label: n=${samples.length}, '
        'P50=${p50.toStringAsFixed(2)}ms, '
        'P95=${p95.toStringAsFixed(2)}ms, '
        'min=${min.toStringAsFixed(2)}ms, '
        'max=${max.toStringAsFixed(2)}ms';
  }
}

/// 生成标准测试课表夹具（含多周次、重复周次及边界周次）。
List<CourseModel> buildSampleCourses({int count = 40}) {
  return List<CourseModel>.generate(count, (index) {
    final startUnit = (index % 5) * 2 + 1;
    final weekday = (index % 7) + 1;
    final isEven = index.isEven;
    final weeks = <int>[
      for (int w = isEven ? 1 : 2; w <= 20; w += isEven ? 1 : 2) w,
    ];
    return CourseModel(
      lessonId: 'lesson_$index',
      courseName: '测试课程_$index',
      room: index % 3 == 0 ? '草堂教学楼A${100 + index}' : '雁塔教学楼B${100 + index}',
      teachers: <String>['教师$index'],
      weekday: weekday,
      startUnit: startUnit,
      endUnit: startUnit + 1,
      weekIndexes: weeks,
      campus: index % 3 == 0 ? '草堂校区' : '雁塔校区',
      isCustom: false,
    );
  });
}

/// 可控的 Dio 拦截器，用于模拟弱网延迟与固定接口响应，避免真实外网依赖。
class ControlledEduInterceptor extends Interceptor {
  ControlledEduInterceptor({
    this.timeDelay = Duration.zero,
    this.courseDelay = Duration.zero,
    required this.coursesPayload,
    this.startTime = '2026-09-01',
    this.endTime = '2027-01-18',
    this.semester = '2026-2027-1',
  });

  final Duration timeDelay;
  final Duration courseDelay;
  final List<Map<String, dynamic>> coursesPayload;
  final String startTime;
  final String endTime;
  final String semester;

  int timeRequests = 0;
  int courseRequests = 0;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final path = options.path.toLowerCase();
    if (path.endsWith('/info/time')) {
      timeRequests++;
      if (timeDelay > Duration.zero) {
        await Future<void>.delayed(timeDelay);
      }
      handler.resolve(
        Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          data: jsonDecode(
            jsonEncode(<String, dynamic>{
              'code': 200,
              'data': <String, dynamic>{
                'startTime': startTime,
                'endTime': endTime,
                'semester': semester,
              },
            }),
          ),
        ),
      );
      return;
    }

    if (path.endsWith('/course')) {
      courseRequests++;
      if (courseDelay > Duration.zero) {
        await Future<void>.delayed(courseDelay);
      }
      handler.resolve(
        Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          data: <String, dynamic>{'code': 200, 'data': coursesPayload},
        ),
      );
      return;
    }

    handler.resolve(
      Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: <String, dynamic>{'code': 200, 'data': null},
      ),
    );
  }
}
