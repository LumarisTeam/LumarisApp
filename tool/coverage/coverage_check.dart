import 'dart:convert';
import 'dart:io';

import 'lcov.dart';

const int exitOk = 0;
const int exitBelowThreshold = 1;
const int exitInvalidReport = 2;

const String usage =
    '用法: dart run tool/coverage/coverage_check.dart --report <lcov.info> '
    '[--threshold 80] [--report-only] [--json] [--root <dir>]';

/// Parses CLI arguments, validates the report and evaluates the threshold.
///
/// Validation and threshold enforcement are separate: an invalid report exits
/// with [exitInvalidReport] regardless of mode, while a valid report below the
/// threshold exits [exitBelowThreshold] only in strict mode.
Future<void> main(List<String> arguments) async {
  exitCode = await runCoverageCheck(arguments);
}

Future<int> runCoverageCheck(
  List<String> arguments, {
  String? workingDirectory,
  StringSink? out,
  StringSink? err,
}) async {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;
  final options = _parseArguments(arguments);
  if (options == null) {
    stderrSink.writeln(usage);
    return exitInvalidReport;
  }
  if (options.error != null) {
    stderrSink.writeln(options.error);
    stderrSink.writeln(usage);
    return exitInvalidReport;
  }

  final reportFile = File(options.reportPath!);
  if (!reportFile.existsSync()) {
    stderrSink.writeln('覆盖率报告无效: 报告文件不存在: ${options.reportPath}');
    return exitInvalidReport;
  }

  final CoverageReport report;
  try {
    final content = await reportFile.readAsString();
    report = parseLcov(
      content,
      rootDirectory:
          options.rootDirectory ?? workingDirectory ?? Directory.current.path,
    );
  } on CoverageFormatException catch (error) {
    stderrSink.writeln('覆盖率报告无效: ${error.message}');
    return exitInvalidReport;
  } on FileSystemException catch (error) {
    stderrSink.writeln('覆盖率报告无效: 无法读取报告 (${error.message})');
    return exitInvalidReport;
  } on FormatException catch (error) {
    stderrSink.writeln('覆盖率报告无效: 无法按 UTF-8 解码报告 (${error.message})');
    return exitInvalidReport;
  }

  final threshold = ThresholdResult(
    enforced: !options.reportOnly,
    thresholdPercent: options.threshold!,
    summary: report.summary,
  );

  if (options.json) {
    stdoutSink.writeln(
      jsonEncode({
        'report': options.reportPath,
        'files': report.fileCount,
        'records': report.recordCount,
        'coveredLines': report.summary.coveredLines,
        'totalLines': report.summary.totalLines,
        'percent': report.summary.displayPercent,
        'ratio': report.summary.ratio,
        'thresholdPercent': threshold.thresholdPercent,
        'thresholdEnforced': threshold.enforced,
        'thresholdMet': threshold.meetsThreshold,
        'missingLines': threshold.missingLines,
        'gapPercentagePoints': threshold.gapPercentagePoints,
        'passed': threshold.passed,
      }),
    );
  } else {
    stdoutSink.writeln('报告: ${options.reportPath}');
    stdoutSink.writeln('源文件: ${report.fileCount}');
    stdoutSink.writeln('命中行数: ${report.summary.coveredLines}');
    stdoutSink.writeln('总行数: ${report.summary.totalLines}');
    stdoutSink.writeln(
      '行覆盖率: ${report.summary.displayPercent}% '
      '(${report.summary.coveredLines}/${report.summary.totalLines})',
    );
    stdoutSink.writeln('阈值: ${threshold.displayThreshold}');
    if (threshold.enforced) {
      stdoutSink.writeln('阈值检查: 已执行');
      if (threshold.meetsThreshold) {
        stdoutSink.writeln('结果: 通过（覆盖率达到 ${threshold.displayThreshold}）');
      } else {
        stdoutSink.writeln(
          '结果: 低于阈值 ${threshold.displayThreshold}，'
          '显示覆盖率 ${report.summary.displayPercent}%，'
          '差 ${threshold.gapPercentagePoints.toStringAsFixed(2)} 个百分点'
          '（至少还需覆盖 ${threshold.missingLines} 行）',
        );
      }
    } else {
      stdoutSink.writeln('阈值检查: 未执行（仅报告模式）');
      if (threshold.meetsThreshold) {
        stdoutSink.writeln('仅报告: 已达到 ${threshold.displayThreshold}');
      } else {
        stdoutSink.writeln(
          '仅报告: 低于 ${threshold.displayThreshold} '
          '${threshold.gapPercentagePoints.toStringAsFixed(2)} 个百分点'
          '（还需覆盖 ${threshold.missingLines} 行），本次不判定失败',
        );
      }
    }
  }

  if (!threshold.enforced) return exitOk;
  return threshold.meetsThreshold ? exitOk : exitBelowThreshold;
}

class _Options {
  _Options({
    this.reportPath,
    this.threshold,
    this.reportOnly = false,
    this.json = false,
    this.rootDirectory,
    this.error,
  });

  final String? reportPath;
  final double? threshold;
  final bool reportOnly;
  final bool json;
  final String? rootDirectory;
  final String? error;
}

_Options? _parseArguments(List<String> arguments) {
  String? reportPath;
  double threshold = 80;
  var reportOnly = false;
  var json = false;
  String? rootDirectory;

  String? valueAt(int index, String name) {
    if (index + 1 >= arguments.length) return null;
    final value = arguments[index + 1];
    if (value.isEmpty) return null;
    return value;
  }

  for (var i = 0; i < arguments.length; i++) {
    final arg = arguments[i];
    switch (arg) {
      case '--report':
        reportPath = valueAt(i, arg);
        if (reportPath == null) {
          return _Options(error: '--report 需要文件路径');
        }
        i++;
      case '--threshold':
        final raw = valueAt(i, arg);
        final parsed = raw == null ? null : double.tryParse(raw);
        if (parsed == null || !parsed.isFinite || parsed < 0 || parsed > 100) {
          return _Options(error: '--threshold 需要 0 到 100 之间的数字');
        }
        threshold = parsed;
        i++;
      case '--root':
        rootDirectory = valueAt(i, arg);
        if (rootDirectory == null) {
          return _Options(error: '--root 需要目录路径');
        }
        i++;
      case '--report-only':
        reportOnly = true;
      case '--json':
        json = true;
      case '--help':
      case '-h':
        return _Options(error: '帮助: $usage');
      default:
        return _Options(error: '未知参数: $arg');
    }
  }

  if (reportPath == null) {
    return _Options(error: '缺少 --report 参数');
  }
  return _Options(
    reportPath: reportPath,
    threshold: threshold,
    reportOnly: reportOnly,
    json: json,
    rootDirectory: rootDirectory,
  );
}
