import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

import 'log_redactor.dart';

/// 应用统一日志工具类
///
/// 所有级别都在统一出口经过 [LogRedactor] 脱敏后再交给日志库；
/// 脱敏规则与回归用例由 LogRedactor 维护，避免在调用方重复实现或复制说明。
///
/// 使用示例：
/// ```dart
/// AppLogger.debug('调试信息');
/// AppLogger.info('一般信息');
/// AppLogger.warning('警告信息');
/// AppLogger.error('错误信息', error: e, stackTrace: stackTrace);
/// ```
class AppLogger {
  static final Logger _logger = Logger(
    filter: ProductionFilter(),
    printer: PrettyPrinter(
      methodCount: 2, // 显示的方法调用栈数量
      errorMethodCount: 8, // 错误时显示的方法调用栈数量
      lineLength: 120, // 每行的宽度
      colors: true, // 彩色输出
      printEmojis: true, // 打印表情符号
      dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart, // 时间格式
    ),
    // debug 模式下开放到 trace，由各方法自行决定是否输出；release 仅输出 info 及以上。
    level: kDebugMode ? Level.trace : Level.info,
  );

  static void _log(
    void Function(
      dynamic message, {
      Object? error,
      StackTrace? stackTrace,
      DateTime? time,
    })
    writer,
    dynamic message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    writer(
      LogRedactor.redactMessage(message),
      error: LogRedactor.redactError(error),
      stackTrace: LogRedactor.redactStackTrace(stackTrace),
    );
  }

  /// 调试日志（仅在 debug 模式下输出）
  static void debug(dynamic message, {Object? error, StackTrace? stackTrace}) {
    if (kDebugMode) {
      _log(_logger.d, message, error: error, stackTrace: stackTrace);
    }
  }

  /// 信息日志
  static void info(dynamic message, {Object? error, StackTrace? stackTrace}) {
    _log(_logger.i, message, error: error, stackTrace: stackTrace);
  }

  /// 警告日志
  static void warning(
    dynamic message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    _log(_logger.w, message, error: error, stackTrace: stackTrace);
  }

  /// 错误日志
  static void error(dynamic message, {Object? error, StackTrace? stackTrace}) {
    _log(_logger.e, message, error: error, stackTrace: stackTrace);
  }

  /// 追踪日志（用于追踪代码执行流程）
  static void trace(dynamic message, {Object? error, StackTrace? stackTrace}) {
    if (kDebugMode) {
      _log(_logger.t, message, error: error, stackTrace: stackTrace);
    }
  }

  /// 致命错误日志
  static void fatal(dynamic message, {Object? error, StackTrace? stackTrace}) {
    _log(_logger.f, message, error: error, stackTrace: stackTrace);
  }
}
