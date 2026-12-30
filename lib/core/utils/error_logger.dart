import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/core/utils/log_redactor.dart';

/// 已有错误日志的只读预览结果。
class ErrorLogPreview {
  const ErrorLogPreview({
    required this.path,
    required this.exists,
    required this.sizeBytes,
    required this.readBytes,
    required this.truncated,
    required this.content,
  });

  final String path;
  final bool exists;
  final int sizeBytes;
  final int readBytes;
  final bool truncated;
  final String? content;
}

/// 统一的错误日志系统
///
/// 功能：
/// - 开发环境：输出到控制台
/// - 生产环境：写入本地日志文件
/// - 支持错误、警告、信息三个级别
class ErrorLogger {
  static const String _logFileName = 'app_errors.log';
  static const int _maxLogFileSize = 5 * 1024 * 1024; // 5MB
  static File? _logFile;
  static final DateFormat _dateFormat = DateFormat('yyyy-MM-dd HH:mm:ss');

  /// 初始化日志系统
  static Future<void> initialize() async {
    if (kReleaseMode && !kIsWeb) {
      try {
        final directory = await getApplicationDocumentsDirectory();
        _logFile = File('${directory.path}/$_logFileName');

        // 检查文件大小，如果超过限制则清空
        if (await _logFile!.exists()) {
          final fileSize = await _logFile!.length();
          if (fileSize > _maxLogFileSize) {
            await _logFile!.writeAsString('');
          }
        }
      } catch (e) {
        AppLogger.debug('Failed to initialize error logger', error: e);
      }
    }
  }

  /// 记录错误
  ///
  /// 只写入错误类型和状态码等安全摘要，不输出异常全文。
  static void logError(Object error, [StackTrace? stackTrace]) {
    _log('ERROR', LogRedactor.summarizeError(error), stackTrace);
  }

  /// 记录警告
  static void logWarning(String message) {
    _log('WARNING', message, null);
  }

  /// 记录信息
  static void logInfo(String message) {
    _log('INFO', message, null);
  }

  /// 内部日志记录方法
  static void _log(String level, String message, StackTrace? stackTrace) {
    final timestamp = _dateFormat.format(DateTime.now());
    final safeMessage = LogRedactor.redactText(message);
    final safeStack = stackTrace == null
        ? null
        : LogRedactor.redactText(stackTrace.toString());
    final logMessage = '[$timestamp] [$level] $safeMessage';

    // 开发环境：输出到控制台
    if (kDebugMode) {
      AppLogger.debug(logMessage);
      if (safeStack != null) {
        AppLogger.debug('StackTrace: $safeStack');
      }
    }

    // 生产环境：写入文件，写入前同样脱敏
    if (kReleaseMode && _logFile != null) {
      _writeToFile(logMessage, safeStack);
    }
  }

  /// 写入日志文件
  static Future<void> _writeToFile(String message, String? stackTrace) async {
    try {
      final buffer = StringBuffer();
      buffer.writeln(message);
      if (stackTrace != null) {
        buffer.writeln('StackTrace: $stackTrace');
      }
      buffer.writeln('---');

      await _logFile!.writeAsString(buffer.toString(), mode: FileMode.append);
    } catch (e) {
      AppLogger.debug('Failed to write log', error: e);
    }
  }

  /// 获取日志文件路径
  static Future<String?> getLogFilePath() async {
    if (_logFile != null && await _logFile!.exists()) {
      return _logFile!.path;
    }
    return null;
  }

  /// 读取日志内容
  static Future<String?> readLogs() async {
    if (_logFile != null && await _logFile!.exists()) {
      try {
        return await _logFile!.readAsString();
      } catch (e) {
        AppLogger.debug('Failed to read logs', error: e);
        return null;
      }
    }
    return null;
  }

  /// 只读预览已有日志尾部，不初始化、不截断、不写入日志文件。
  ///
  /// 返回内容为尾部最多 [maxBytes] 字节（UTF-8 容错解码），并标注原文件大小与
  /// 是否发生截断。日志文件不存在时返回 `exists = false`。
  static Future<ErrorLogPreview> previewLogs({int maxBytes = 32 * 1024}) async {
    final directory = await getApplicationDocumentsDirectory();
    final path = _logFile?.path ?? '${directory.path}/$_logFileName';
    final file = File(path);
    if (!await file.exists()) {
      return ErrorLogPreview(
        path: path,
        exists: false,
        sizeBytes: 0,
        readBytes: 0,
        truncated: false,
        content: null,
      );
    }

    final size = await file.length();
    final start = size > maxBytes ? size - maxBytes : 0;
    final raf = await file.open(mode: FileMode.read);
    List<int> bytes;
    try {
      await raf.setPosition(start);
      bytes = await raf.read(size - start);
    } finally {
      await raf.close();
    }

    return ErrorLogPreview(
      path: path,
      exists: true,
      sizeBytes: size,
      readBytes: bytes.length,
      truncated: start > 0,
      content: utf8.decode(bytes, allowMalformed: true),
    );
  }

  /// 清空日志
  static Future<void> clearLogs() async {
    if (_logFile != null && await _logFile!.exists()) {
      try {
        await _logFile!.writeAsString('');
        logInfo('Logs cleared');
      } catch (e) {
        AppLogger.debug('Failed to clear logs', error: e);
      }
    }
  }
}
