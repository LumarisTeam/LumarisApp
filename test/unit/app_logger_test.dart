import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/network_exception.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/core/utils/log_redactor.dart';
import 'package:logger/logger.dart';

const _token = 'SYNTH_TOKEN_9f3a7c2e';
const _cookie = 'SYNTH_COOKIE_4b1d8e6f';
const _password = 'SYNTH_PASSWORD_a7c9';
const _studentId = '20269999';

final _ansiPattern = RegExp(r'\x1B\[[0-9;]*[A-Za-z]');

class _LeakyMessage {
  bool toStringCalled = false;

  @override
  String toString() {
    toStringCalled = true;
    return 'leaked $_token';
  }
}

String _capturedText(List<String> lines) {
  return lines.join('\n').replaceAll(_ansiPattern, '');
}

void main() {
  late List<String> outputLines;

  void listener(OutputEvent event) {
    outputLines.addAll(event.lines);
  }

  setUp(() {
    outputLines = <String>[];
    Logger.addOutputListener(listener);
  });

  tearDown(() {
    Logger.removeOutputListener(listener);
  });

  group('AppLogger 实际输出脱敏', () {
    test('should_redact_every_level_but_keep_operation_name', () {
      final cases = <String, void Function()>{
        'OP_DEBUG_1': () =>
            AppLogger.debug('OP_DEBUG_1 token=$_token cookie=$_cookie'),
        'OP_INFO_2': () => AppLogger.info(
          'OP_INFO_2 password=$_password studentId=$_studentId',
        ),
        'OP_WARN_3': () => AppLogger.warning(
          'OP_WARN_3 url=https://api.example.com/x?token=$_token',
        ),
        'OP_ERROR_4': () => AppLogger.error(
          'OP_ERROR_4 token=$_token',
          error: NetworkException('原始响应 $_password', 500, 1001),
          stackTrace: StackTrace.fromString(
            'raw password=$_password\n#0 run (package:app/run.dart:10:2)',
          ),
        ),
        'OP_TRACE_5': () => AppLogger.trace('OP_TRACE_5 cookie=$_cookie'),
        'OP_FATAL_6': () => AppLogger.fatal('OP_FATAL_6 studentId=$_studentId'),
      };

      for (final entry in cases.entries) {
        outputLines.clear();
        entry.value();
        final text = _capturedText(outputLines);

        expect(text, contains(entry.key), reason: '${entry.key} 应保留操作名');
        expect(text, isNot(contains(_token)), reason: entry.key);
        expect(text, isNot(contains(_cookie)), reason: entry.key);
        expect(text, isNot(contains(_password)), reason: entry.key);
        expect(text, isNot(contains(_studentId)), reason: entry.key);
      }
    });

    test('should_keep_error_type_and_status_code_without_exception_text', () {
      AppLogger.error(
        'OP_ERROR_TYPE',
        error: NetworkException('带学号 $_studentId 的完整异常', 401, 9),
        stackTrace: StackTrace.fromString(
          'Exception: raw cookie=$_cookie\n#0 f (package:app/f.dart:1:1)',
        ),
      );

      final text = _capturedText(outputLines);

      expect(text, contains('OP_ERROR_TYPE'));
      expect(text, contains('NetworkException'));
      expect(text, contains('statusCode: 401'));
      expect(text, contains('apiCode: 9'));
      expect(text, isNot(contains(_studentId)));
      expect(text, isNot(contains(_cookie)));
      expect(text, isNot(contains('完整异常')));
    });

    test('should_summarize_dio_exception_without_request_details', () {
      final options = RequestOptions(
        baseUrl: 'https://api.example.com',
        path: '/score?token=$_token',
        headers: {'Cookie': 'session=$_cookie'},
        data: {'password': _password},
      );
      final error = DioException(
        requestOptions: options,
        response: Response<Object?>(
          requestOptions: options,
          statusCode: 503,
          data: {'studentId': _studentId},
        ),
        type: DioExceptionType.badResponse,
        message: 'full $_token',
      );

      AppLogger.error('OP_DIO', error: error);

      final text = _capturedText(outputLines);
      expect(text, contains('OP_DIO'));
      expect(text, contains('DioException(badResponse, statusCode: 503)'));
      expect(text, isNot(contains(_token)));
      expect(text, isNot(contains(_cookie)));
      expect(text, isNot(contains(_password)));
      expect(text, isNot(contains(_studentId)));
      expect(text, isNot(contains('/score')));
    });

    test('should_redact_nested_map_message', () {
      AppLogger.info(<String, Object?>{
        'operation': 'OP_NESTED',
        'token': _token,
        'studentId': _studentId,
        'request': {
          'headers': {'Authorization': 'Bearer $_token'},
          'body': 'password=$_password',
        },
        'nested': {'cookie': _cookie, 'status': 500},
        'items': [
          {'cookie': _cookie},
        ],
      });

      final text = _capturedText(outputLines);
      expect(text, contains('OP_NESTED'));
      expect(text, contains('status: 500'));
      expect(text, contains(LogRedactor.masked));
      expect(text, isNot(contains(_token)));
      expect(text, isNot(contains(_cookie)));
      expect(text, isNot(contains(_password)));
      expect(text, isNot(contains(_studentId)));
    });

    test('should_redact_url_with_query_in_message', () {
      AppLogger.warning(
        'OP_URL https://api.example.com/score?term=2026&studentId=$_studentId',
      );

      final text = _capturedText(outputLines);
      expect(text, contains('OP_URL'));
      expect(
        text,
        contains('https://api.example.com/score?${LogRedactor.masked}'),
      );
      expect(text, isNot(contains('term=2026')));
      expect(text, isNot(contains(_studentId)));
    });

    test('should_not_call_toString_on_unknown_message_object', () {
      final leaky = _LeakyMessage();
      AppLogger.warning(leaky);

      final text = _capturedText(outputLines);
      expect(text, contains('_LeakyMessage'));
      expect(text, isNot(contains(_token)));
      expect(leaky.toStringCalled, isFalse);
    });

    test('should_still_call_every_level_without_throwing', () {
      final exception = Exception('测试异常');
      expect(() => AppLogger.debug('debug'), returnsNormally);
      expect(() => AppLogger.info('info'), returnsNormally);
      expect(() => AppLogger.warning('warning'), returnsNormally);
      expect(() => AppLogger.error('error', error: exception), returnsNormally);
      expect(() => AppLogger.trace('trace'), returnsNormally);
      expect(() => AppLogger.fatal('fatal'), returnsNormally);
    });
  });
}
