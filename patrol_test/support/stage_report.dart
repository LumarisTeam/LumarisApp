import 'package:flutter_test/flutter_test.dart';

/// 失败原因已脱敏，可以直接写入报告。
class StageFailure implements Exception {
  const StageFailure(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

/// 条件不成立时以脱敏原因失败，不输出实际值。
void check(bool condition, String reason) {
  if (!condition) throw StageFailure(reason);
}

/// 分阶段记录结果，让后续阶段在某个阶段失败后仍能执行。
class StageReport {
  StageReport(this._log);

  final void Function(String message) _log;
  final List<String> _failures = [];

  /// 执行一个阶段并返回是否成功。
  ///
  /// 非 [StageFailure] 的异常只记录类型，避免其内容带出账号或请求。
  Future<bool> run(String name, Future<void> Function() body) async {
    final watch = Stopwatch()..start();
    String? failure;
    try {
      await body();
    } on StageFailure catch (error) {
      failure = error.reason;
    } catch (error) {
      failure = '未预期的错误（${error.runtimeType}）';
    }
    final seconds = (watch.elapsedMilliseconds / 1000).toStringAsFixed(1);
    _log('[$name] ${failure == null ? '通过' : '失败：$failure'}，$seconds 秒');
    if (failure != null) _failures.add('[$name] $failure');
    return failure == null;
  }

  void throwIfFailed() {
    if (_failures.isNotEmpty) fail(_failures.join('\n'));
  }
}
