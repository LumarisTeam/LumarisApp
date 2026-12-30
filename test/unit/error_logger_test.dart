import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/utils/error_logger.dart';
import 'package:logger/logger.dart';

const _token = 'SYNTH_TOKEN_9f3a7c2e';
const _cookie = 'SYNTH_COOKIE_4b1d8e6f';
const _studentId = '20269999';

final _ansiPattern = RegExp(r'\x1B\[[0-9;]*[A-Za-z]');

class _LeakyException implements Exception {
  bool toStringCalled = false;

  @override
  String toString() {
    toStringCalled = true;
    return 'raw token=$_token';
  }
}

void main() {
  late List<String> lines;

  void listener(OutputEvent event) {
    lines.addAll(event.lines);
  }

  setUp(() {
    lines = <String>[];
    Logger.addOutputListener(listener);
  });

  tearDown(() {
    Logger.removeOutputListener(listener);
  });

  String output() => lines.join('\n').replaceAll(_ansiPattern, '');

  test(
    'should_redact_error_summary_and_stack_trace_without_calling_toString',
    () {
      final error = _LeakyException();
      ErrorLogger.logError(
        error,
        StackTrace.fromString(
          'raw cookie=$_cookie\n#0 f (package:app/f.dart:1:1)',
        ),
      );

      final text = output();

      expect(text, contains('[ERROR]'));
      expect(text, contains('_LeakyException'));
      expect(text, contains('#0 f'));
      expect(text, isNot(contains(_token)));
      expect(text, isNot(contains(_cookie)));
      expect(error.toStringCalled, isFalse);
    },
  );

  test('should_redact_warning_and_info_messages', () {
    ErrorLogger.logWarning('token=$_token cookie=$_cookie');
    ErrorLogger.logInfo('studentId=$_studentId');

    final text = output();

    expect(text, contains('[WARNING]'));
    expect(text, contains('[INFO]'));
    expect(text, contains(LogRedactorMarkers.masked));
    expect(text, isNot(contains(_token)));
    expect(text, isNot(contains(_cookie)));
    expect(text, isNot(contains(_studentId)));
  });
}

/// Marker kept local to avoid coupling the test assertions to formatting.
abstract final class LogRedactorMarkers {
  static const String masked = '[REDACTED]';
}
