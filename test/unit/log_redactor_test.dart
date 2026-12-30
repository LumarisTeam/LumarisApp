import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/network_exception.dart';
import 'package:ios_club_app/core/utils/log_redactor.dart';

const _token = 'SYNTH_TOKEN_9f3a7c2e';
const _cookie = 'SYNTH_COOKIE_4b1d8e6f';
const _password = 'SYNTH_PASSWORD_a7c9';
const _studentId = '20269999';

class _LeakyObject {
  bool toStringCalled = false;

  @override
  String toString() {
    toStringCalled = true;
    return 'leaked $_token';
  }
}

class _LeakyException implements Exception {
  bool toStringCalled = false;

  @override
  String toString() {
    toStringCalled = true;
    return 'exception $_password';
  }
}

void main() {
  group('LogRedactor.redactText', () {
    test('should_redact_common_credential_shapes', () {
      final input = [
        'token=$_token',
        'access_token: $_token',
        'Authorization: Bearer $_token',
        'password=$_password',
        '"password": "$_password"',
        'cookie: session=$_cookie',
        'cookie=$_cookie',
        'studentId=$_studentId',
        '学号：$_studentId',
        'Cookie: a=1; b=2',
      ].join('\n');

      final result = LogRedactor.redactText(input);

      expect(result, isNot(contains(_token)));
      expect(result, isNot(contains(_cookie)));
      expect(result, isNot(contains(_password)));
      expect(result, isNot(contains(_studentId)));
      expect(result, contains('token=$_maskedMarker'));
      expect(result, contains('Authorization: Bearer $_maskedMarker'));
      expect(result, contains('Cookie: $_maskedMarker'));
    });

    test('should_redact_url_queries_fragments_and_userinfo', () {
      final result = LogRedactor.redactText(
        'GET https://api.example.com/score?term=2026&token=$_token#part '
        'and https://user:$_password@example.com/path '
        'and /api/course?token=$_token',
      );

      expect(result, isNot(contains(_token)));
      expect(result, isNot(contains(_password)));
      expect(result, isNot(contains('term=2026')));
      expect(result, contains('https://api.example.com/score?$_maskedMarker'));
      expect(result, contains('https://$_maskedMarker@example.com/path'));
      expect(result, contains('/api/course?$_maskedMarker'));
      expect(result, contains('GET '));
    });

    test('should_redact_multiline_header_body_sections', () {
      final input = [
        '获取成绩失败',
        'headers:',
        ' Authorization: Bearer $_token',
        ' Cookie: session=$_cookie',
        'body:',
        ' {"studentId":"$_studentId","password":"$_password"}',
        'data: {"token":"$_token"}',
        'status=500',
      ].join('\n');

      final result = LogRedactor.redactText(input);

      expect(result, isNot(contains(_token)));
      expect(result, isNot(contains(_cookie)));
      expect(result, isNot(contains(_password)));
      expect(result, isNot(contains(_studentId)));
      expect(result, contains('获取成绩失败'));
      expect(result, contains('headers: $_maskedMarker'));
      expect(result, contains('body: $_maskedMarker'));
      expect(result, contains('data: $_maskedMarker'));
      expect(result, contains('status=500'));
    });

    test('should_redact_inline_nested_bracket_blocks', () {
      final result = LogRedactor.redactText(
        '失败 headers: {Authorization: Bearer $_token, X-Cookie: $_cookie}, '
        'body: {"studentId": "$_studentId", "password": "$_password"}',
      );

      expect(result, isNot(contains(_token)));
      expect(result, isNot(contains(_cookie)));
      expect(result, isNot(contains(_studentId)));
      expect(result, isNot(contains(_password)));
      expect(result, contains('失败 headers: $_maskedMarker'));
      expect(result, contains('body: $_maskedMarker'));
    });

    test('should_redact_multiline_json_body_block_and_stay_idempotent', () {
      const input =
          '请求失败\n'
          'body: {\n'
          '  "raw": "$_token",\n'
          '  "user": "$_studentId"\n'
          '}\n';

      final once = LogRedactor.redactText(input);
      final twice = LogRedactor.redactText(once);

      expect(once, isNot(contains(_token)));
      expect(once, isNot(contains(_studentId)));
      expect(once, contains('请求失败'));
      expect(once, contains('body: $_maskedMarker'));
      expect(once, isNot(contains('$_maskedMarker]')));
      expect(twice, once);
    });

    test('should_redact_unclosed_multiline_body_by_indentation', () {
      const input =
          '失败\n'
          'body: {\n'
          '  "raw": "$_token",\n'
          '  "user": "$_studentId"\n';

      final once = LogRedactor.redactText(input);
      final twice = LogRedactor.redactText(once);

      expect(once, isNot(contains(_token)));
      expect(once, isNot(contains(_studentId)));
      expect(once, contains('失败'));
      expect(twice, once);
    });

    test('should_redact_token_and_digest_schemes_and_escaped_quotes', () {
      final input = [
        'token: Token $_token',
        'Authorization: Digest $_password',
        '{"password": "abc\\"$_password"}',
      ].join('\n');

      final once = LogRedactor.redactText(input);
      final twice = LogRedactor.redactText(once);

      expect(once, isNot(contains(_token)));
      expect(once, isNot(contains(_password)));
      expect(once, contains('token: Token $_maskedMarker'));
      expect(once, contains('Authorization: Digest $_maskedMarker'));
      expect(once, isNot(contains('$_maskedMarker]')));
      expect(twice, once);
    });

    test(
      'should_not_add_extra_brackets_when_redacting_sections_repeatedly',
      () {
        final input = [
          'headers:',
          ' Authorization: Bearer $_token',
          'body: {"password": "$_password"}',
          'data: [1, 2]',
        ].join('\n');

        final once = LogRedactor.redactText(input);
        final twice = LogRedactor.redactText(once);

        expect(once, isNot(contains(_token)));
        expect(once, isNot(contains(_password)));
        expect(once, isNot(contains('$_maskedMarker]')));
        expect(twice, once);
      },
    );

    test('should_be_idempotent_and_keep_safe_diagnostics', () {
      const input = '请求失败 status=401 url=https://api/x?token=$_token';
      final once = LogRedactor.redactText(input);
      final twice = LogRedactor.redactText(once);

      expect(once, contains('请求失败'));
      expect(once, contains('status=401'));
      expect(twice, once);
    });
  });

  group('结构化消息与错误摘要', () {
    test('should_redact_nested_fields_and_preserve_safe_fields', () {
      final message = <String, Object?>{
        'operation': '获取成绩失败',
        'status': 500,
        'token': _token,
        'studentId': _studentId,
        'request': {
          'url': 'https://api/x?token=$_token',
          'headers': {'Authorization': 'Bearer $_token'},
          'body': {'password': _password},
        },
        'nested': {'cookie': _cookie, 'safe': 'remaining'},
        'list': [
          {'cookie': _cookie},
          {'学号': _studentId},
        ],
        'leaky': _LeakyObject(),
      };

      final result = LogRedactor.redactMessage(message);

      expect(result, isNot(contains(_token)));
      expect(result, isNot(contains(_cookie)));
      expect(result, isNot(contains(_password)));
      expect(result, isNot(contains(_studentId)));
      expect(result, contains('获取成绩失败'));
      expect(result, contains('status: 500'));
      expect(result, contains('safe: "remaining"'));
      expect(result, contains('request: $_maskedMarker'));
      expect(result, contains('leaky: <_LeakyObject>'));
    });

    test('should_not_call_toString_on_unknown_objects', () {
      final leaky = _LeakyObject();
      final result = LogRedactor.redactMessage(leaky);

      expect(result, '<_LeakyObject>');
      expect(result, isNot(contains(_token)));
      expect(leaky.toStringCalled, isFalse);
    });

    test('should_reduce_errors_to_type_and_status_codes', () {
      final leaky = _LeakyException();
      final leakySummary = LogRedactor.summarizeError(leaky);
      expect(leakySummary, '_LeakyException');
      expect(leakySummary, isNot(contains(_password)));
      expect(leaky.toStringCalled, isFalse);

      final network = NetworkException('原始响应 $_token', 401, 1001);
      expect(
        LogRedactor.redactError(network),
        'NetworkException(statusCode: 401, apiCode: 1001)',
      );

      final options = RequestOptions(
        path: 'https://api/x?token=$_token',
        headers: {'Authorization': 'Bearer $_token'},
        data: {'password': _password},
      );
      final dioError = DioException(
        requestOptions: options,
        response: Response<Object?>(
          requestOptions: options,
          statusCode: 401,
          data: {'studentId': _studentId},
        ),
        type: DioExceptionType.badResponse,
        message: 'full text $_token',
      );
      final dioSummary = LogRedactor.redactError(dioError);
      expect(dioSummary, 'DioException(badResponse, statusCode: 401)');
      expect(dioSummary, isNot(contains(_token)));
      expect(dioSummary, isNot(contains(_password)));
    });

    test('should_redact_stack_trace_text_but_keep_frames', () {
      final stack = StackTrace.fromString(
        'raw token=$_token\n#0 main (package:app/main.dart:1:1)',
      );
      final result = LogRedactor.redactStackTrace(stack).toString();

      expect(result, isNot(contains(_token)));
      expect(result, contains('#0 main'));
    });

    test('should_keep_plain_messages_intact', () {
      expect(LogRedactor.redactMessage('普通日志'), '普通日志');
      expect(LogRedactor.redactMessage(42), '42');
      expect(LogRedactor.redactMessage(null), 'null');
    });
  });
}

const _maskedMarker = LogRedactor.masked;
