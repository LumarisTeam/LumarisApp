import 'dart:convert';
import 'dart:io';

import 'common.dart';
import 'log_rules.dart';
import 'models.dart';
import 'network_rule.dart';
import 'ui_rules.dart';

const String _policyRelativePath = 'tool/governance/rules.json';
const String _exceptionsRelativePath = 'tool/governance/exceptions.json';

const String _usage =
    '用法: dart tool/governance/governance_scan.dart [--root <dir>] '
    '[--base <git-ref>] [--json] [--report <file>] [--fail-on-blocking] '
    '[--now YYYY-MM-DD]';

Future<void> main(List<String> arguments) async {
  exitCode = await runGovernanceScan(arguments);
}

class _Options {
  _Options({
    this.root,
    this.base,
    this.json = false,
    this.reportPath,
    this.failOnBlocking = false,
    this.now,
    this.error,
  });

  final String? root;
  final String? base;
  final bool json;
  final String? reportPath;
  final bool failOnBlocking;
  final DateTime? now;
  final String? error;
}

_Options _parse(List<String> arguments) {
  String? root;
  String? base;
  String? reportPath;
  String? nowText;
  var json = false;
  var failOnBlocking = false;
  String? takeValue(int index, String flag) {
    if (index + 1 >= arguments.length || arguments[index + 1].isEmpty) {
      return null;
    }
    return arguments[index + 1];
  }

  for (var i = 0; i < arguments.length; i++) {
    switch (arguments[i]) {
      case '--root':
        root = takeValue(i, '--root');
        if (root == null) return _Options(error: '--root 需要目录路径');
        i++;
      case '--base':
        base = takeValue(i, '--base');
        if (base == null) return _Options(error: '--base 需要 Git 提交或引用');
        i++;
      case '--report':
        reportPath = takeValue(i, '--report');
        if (reportPath == null) return _Options(error: '--report 需要文件路径');
        i++;
      case '--now':
        nowText = takeValue(i, '--now');
        if (nowText == null ||
            !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(nowText)) {
          return _Options(error: '--now 需要 YYYY-MM-DD');
        }
        final parsed = DateTime.tryParse(nowText);
        if (parsed == null) return _Options(error: '--now 不是有效日期');
        i++;
      case '--json':
        json = true;
      case '--fail-on-blocking':
        failOnBlocking = true;
      case '--help':
      case '-h':
        return _Options(error: _usage);
      default:
        return _Options(error: '未知参数: ${arguments[i]}');
    }
  }
  DateTime? now;
  if (nowText != null) {
    final parsed = DateTime.parse(nowText);
    now = DateTime(parsed.year, parsed.month, parsed.day);
  }
  return _Options(
    root: root,
    base: base,
    json: json,
    reportPath: reportPath,
    failOnBlocking: failOnBlocking,
    now: now,
  );
}

Future<int> runGovernanceScan(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  String? workingDirectory,
}) async {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;
  final options = _parse(arguments);
  if (options.error != null) {
    stderrSink.writeln(options.error);
    if (options.error != _usage) stderrSink.writeln(_usage);
    return 2;
  }

  final stopwatch = Stopwatch()..start();
  try {
    final root = Directory(
      options.root ?? workingDirectory ?? Directory.current.path,
    ).absolute;
    if (!root.existsSync()) {
      throw GovernanceError('项目目录不存在: ${root.path}');
    }
    final rootPath = root.path.replaceAll('\\', '/');
    final policyFile = File('${root.path}/$_policyRelativePath');
    if (!policyFile.existsSync()) {
      throw GovernanceError('缺少规则配置: $_policyRelativePath');
    }
    final policy = GovernancePolicy.parse(await policyFile.readAsString());
    final exceptionsFile = File('${root.path}/$_exceptionsRelativePath');
    if (!exceptionsFile.existsSync()) {
      throw GovernanceError('缺少例外配置: $_exceptionsRelativePath');
    }
    final exceptionSet = ExceptionFile.parse(
      await exceptionsFile.readAsString(),
    );
    for (final exception in exceptionSet.items) {
      if (!policy.rules.containsKey(exception.rule)) {
        throw GovernanceError('例外引用了未知规则: ${exception.rule}');
      }
    }
    final today = options.now ?? _dateOnly(DateTime.now());
    final expired = exceptionSet.items.where(
      (item) => _dateOnly(item.reviewByDate).isBefore(today),
    );
    if (expired.isNotEmpty) {
      final first = expired.first;
      throw GovernanceError(
        '例外已到期: ${first.rule} ${first.file} ${first.declaration} '
        '#${first.fingerprint} 到期日 ${first.reviewBy} 责任人 ${first.owner}',
      );
    }

    final files = _listDartFiles(rootPath);
    final currentFindings = <GovernanceFinding>[];
    for (final relativePath in files) {
      final content = await File('$rootPath/$relativePath').readAsString();
      currentFindings.addAll(_scanContent(relativePath, content));
    }

    final baseRef = options.base;
    String? baseCommit;
    final baseCounts = <String, int>{};
    if (baseRef != null) {
      baseCommit = await _resolveBase(rootPath, baseRef);
      for (final relativePath in files) {
        final baseContent = await _readFromBase(
          rootPath,
          baseCommit,
          relativePath,
        );
        if (baseContent == null) continue;
        for (final finding in _scanContent(relativePath, baseContent)) {
          baseCounts[finding.key] = (baseCounts[finding.key] ?? 0) + 1;
        }
      }
    }

    // Stable ordering makes exception covering and reports deterministic.
    currentFindings.sort((a, b) {
      final rule = a.rule.compareTo(b.rule);
      if (rule != 0) return rule;
      final file = a.file.compareTo(b.file);
      if (file != 0) return file;
      final line = a.line.compareTo(b.line);
      if (line != 0) return line;
      final column = a.column.compareTo(b.column);
      if (column != 0) return column;
      final declaration = a.declaration.compareTo(b.declaration);
      if (declaration != 0) return declaration;
      return a.fingerprint.compareTo(b.fingerprint);
    });

    final remainingBase = Map<String, int>.from(baseCounts);
    final exceptionByKey = <String, GovernanceException>{
      for (final item in exceptionSet.items) item.key: item,
    };
    final exceptionUsed = <String, int>{};

    final entries = <Map<String, Object?>>[];
    final byRule = <String, Map<String, int>>{
      for (final rule in policy.rules.keys)
        rule: <String, int>{
          'total': 0,
          'new': 0,
          'existing': 0,
          'exception': 0,
          'blocking': 0,
        },
    };
    var total = 0;
    var newCount = 0;
    var existingCount = 0;
    var exceptionCount = 0;
    var blockingNew = 0;

    for (final finding in currentFindings) {
      final rule = policy.rules[finding.rule];
      if (rule == null) {
        throw GovernanceError('规则配置缺少 ${finding.rule}');
      }
      String status;
      final exception = exceptionByKey[finding.key];
      final used = exceptionUsed[finding.key] ?? 0;
      if (exception != null && used < exception.count) {
        // 例外优先消费；若该调用也已计入基点，同步扣掉一份基点额度，
        // 使总放行上限为 max(baseCount, exceptionCount)，避免基线存量与
        // 例外次数相加而放过后来新增的同指纹违规。
        exceptionUsed[finding.key] = used + 1;
        if ((remainingBase[finding.key] ?? 0) > 0) {
          remainingBase[finding.key] = remainingBase[finding.key]! - 1;
        }
        status = 'exception';
        exceptionCount++;
      } else if ((remainingBase[finding.key] ?? 0) > 0) {
        remainingBase[finding.key] = remainingBase[finding.key]! - 1;
        status = 'existing';
        existingCount++;
      } else {
        status = 'new';
        newCount++;
        if (rule.isViolation && rule.blocking) blockingNew++;
      }
      total++;
      final stats = byRule[finding.rule]!;
      stats['total'] = stats['total']! + 1;
      stats[status] = stats[status]! + 1;
      if (status == 'new' && rule.isViolation && rule.blocking) {
        stats['blocking'] = stats['blocking']! + 1;
      }
      entries.add(finding.toJson(policy: rule, status: status));
    }
    stopwatch.stop();

    final unusedExceptions = <Map<String, Object?>>[];
    for (final item in exceptionSet.items) {
      final used = exceptionUsed[item.key] ?? 0;
      if (used < item.count) {
        unusedExceptions.add({
          ...item.toJson(),
          'matched': used,
          'unused': item.count - used,
        });
      }
    }

    final report = <String, Object?>{
      'schemaVersion': 1,
      'base': baseCommit,
      'comparedToBase': baseRef != null,
      'durationMs': stopwatch.elapsedMilliseconds,
      'policy': {
        for (final item in policy.rules.entries) item.key: item.value.toJson(),
      },
      'summary': {
        'total': total,
        'new': newCount,
        'existing': existingCount,
        'exception': exceptionCount,
        'blockingNew': blockingNew,
        'byRule': byRule,
      },
      'findings': entries,
      'appliedExceptions': [
        for (final item in exceptionSet.items)
          if ((exceptionUsed[item.key] ?? 0) > 0)
            {...item.toJson(), 'applied': exceptionUsed[item.key]},
      ],
      'unusedExceptions': unusedExceptions,
    };

    if (options.reportPath != null) {
      final reportFile = File(options.reportPath!);
      await reportFile.parent.create(recursive: true);
      await reportFile.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(report)}\n',
      );
    }

    if (options.json) {
      stdoutSink.writeln(jsonEncode(report));
    } else {
      _writeHuman(
        stdoutSink,
        report: report,
        policy: policy,
        baseRef: baseRef,
        baseCommit: baseCommit,
        reportPath: options.reportPath,
      );
    }

    if (options.failOnBlocking && blockingNew > 0) return 1;
    return 0;
  } on GovernanceError catch (error) {
    stderrSink.writeln('检查失败: ${error.message}');
    return 2;
  } on FileSystemException catch (error) {
    stderrSink.writeln('检查失败: 无法读取文件 ${error.message}');
    return 2;
  } on FormatException catch (error) {
    stderrSink.writeln('检查失败: 文本解码或配置错误 ${error.message}');
    return 2;
  }
}

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

List<String> _listDartFiles(String rootPath) {
  final libDir = Directory('$rootPath/lib');
  if (!libDir.existsSync()) {
    throw GovernanceError('缺少 lib 目录: $rootPath/lib');
  }
  final files = <String>[];
  for (final entity in libDir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final relative = entity.path
        .substring(rootPath.length + 1)
        .replaceAll('\\', '/');
    if (_isGenerated(relative)) continue;
    files.add(relative);
  }
  files.sort();
  return files;
}

bool _isGenerated(String relativePath) {
  if (relativePath.endsWith('.g.dart') ||
      relativePath.endsWith('.freezed.dart') ||
      relativePath.endsWith('.mocks.dart')) {
    return true;
  }
  return RegExp(r'^lib/l10n/app_localizations.*\.dart$').hasMatch(relativePath);
}

List<GovernanceFinding> _scanContent(String relativePath, String content) {
  final file = FileContext.parse(relativePath, content);
  final findings = <GovernanceFinding>[];
  findings.addAll(scanLogRules(file));
  if (relativePath.startsWith('lib/ui/')) {
    findings.addAll(scanUiRules(file));
    findings.addAll(scanUiNetworkRules(file));
  }
  return findings;
}

Future<String> _resolveBase(String rootPath, String ref) async {
  final ProcessResult result;
  try {
    result = await Process.run(
      'git',
      ['rev-parse', '--verify', '--quiet', '$ref^{commit}'],
      workingDirectory: rootPath,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
  } on ProcessException catch (error) {
    throw GovernanceError('无法调用 git 取得基点 $ref: ${error.message}');
  }
  if (result.exitCode != 0) {
    throw GovernanceError('无法取得基点 $ref：不是有效的 Git 提交');
  }
  return (result.stdout as String).trim();
}

Future<String?> _readFromBase(
  String rootPath,
  String commit,
  String relativePath,
) async {
  final ProcessResult result;
  try {
    result = await Process.run(
      'git',
      ['show', '$commit:$relativePath'],
      workingDirectory: rootPath,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
  } on ProcessException catch (error) {
    throw GovernanceError('无法调用 git 读取基点文件: ${error.message}');
  }
  if (result.exitCode != 0) return null;
  return result.stdout as String;
}

void _writeHuman(
  StringSink out, {
  required Map<String, Object?> report,
  required GovernancePolicy policy,
  required String? baseRef,
  required String? baseCommit,
  required String? reportPath,
}) {
  final summary = report['summary']! as Map<String, Object?>;
  final byRule = summary['byRule']! as Map<String, Map<String, int>>;
  final findings = report['findings']! as List<Map<String, Object?>>;
  out.writeln(
    baseRef == null
        ? '治理扫描（全量工作区）'
        : '治理扫描（与基点 $baseRef ${baseCommit!.substring(0, 8)} 比较）',
  );
  out.writeln('耗时: ${report['durationMs']} ms');
  for (final rule in policy.rules.values) {
    final stats = byRule[rule.id]!;
    final mode = rule.kind == 'review'
        ? '仅复核'
        : rule.blocking
        ? '阻断'
        : '仅提示';
    out.writeln(
      '  ${rule.id} [$mode]: 共 ${stats['total']}，新增 ${stats['new']}，'
      '存量 ${stats['existing']}，例外 ${stats['exception']}',
    );
  }
  out.writeln(
    '合计: 共 ${summary['total']}，新增 ${summary['new']}，'
    '存量 ${summary['existing']}，例外 ${summary['exception']}，'
    '阻断性新增 ${summary['blockingNew']}',
  );
  for (final item in findings) {
    if (item['status'] == 'existing') continue;
    out.writeln(
      '[${item['status']}] ${item['rule']} ${item['file']}:${item['line']}:'
      '${item['column']} ${item['declaration']} #${item['fingerprint']} — '
      '${item['suggestion']}',
    );
  }
  final unused = report['unusedExceptions']! as List<Map<String, Object?>>;
  if (unused.isNotEmpty) {
    out.writeln('未使用的例外: ${unused.length}');
  }
  if (reportPath != null) {
    out.writeln('报告已写入: $reportPath');
  }
}
