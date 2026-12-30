import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/coverage/coverage_check.dart';
import '../../tool/coverage/lcov.dart';

String _lcovRecord(String path, Map<int, int> lines) {
  final buffer = StringBuffer()..writeln('SF:$path');
  lines.forEach((line, hits) => buffer.writeln('DA:$line,$hits'));
  buffer
    ..writeln('LF:${lines.length}')
    ..writeln('LH:${lines.values.where((hits) => hits > 0).length}')
    ..writeln('end_of_record');
  return buffer.toString();
}

String _validReport({int covered = 8, int total = 10}) {
  final lines = <int, int>{
    for (var i = 1; i <= total; i++) i: i <= covered ? 1 : 0,
  };
  return _lcovRecord('lib/sample.dart', lines);
}

void main() {
  group('LCOV 解析', () {
    test('should_merge_duplicate_records_and_count_any_hit_as_covered', () {
      final content = [
        'TN:',
        'SF:./lib/sample.dart',
        'DA:1,0',
        'DA:2,1',
        'FN:3,foo',
        'FNDA:1,foo',
        'FNF:1',
        'FNH:1',
        'BRDA:2,0,0,1',
        'BRF:1',
        'BRH:1',
        'LF:2',
        'LH:1',
        'end_of_record',
        _lcovRecord('lib/sample.dart', {1: 3, 2: 0, 3: 0}),
      ].join('\n');

      final report = parseLcov(content);

      expect(report.recordCount, 2);
      expect(report.fileCount, 1);
      expect(report.summary.coveredLines, 2);
      expect(report.summary.totalLines, 3);
      expect(report.summary.ratio, closeTo(2 / 3, 1e-12));
    });

    test('should_merge_relative_and_absolute_paths_under_root', () {
      final content = [
        _lcovRecord('lib/a.dart', {1: 1}),
        _lcovRecord('/repo/lib/a.dart', {2: 0}),
        _lcovRecord('/repo/lib/a.dart', {2: 1}),
      ].join();

      final report = parseLcov(content, rootDirectory: '/repo');

      expect(report.fileCount, 1);
      expect(report.summary.coveredLines, 2);
      expect(report.summary.totalLines, 2);
    });

    test('should_reject_empty_report', () {
      expect(() => parseLcov(''), throwsA(isA<CoverageFormatException>()));
      expect(() => parseLcov('TN:\n'), throwsA(isA<CoverageFormatException>()));
    });

    test('should_reject_report_without_any_executable_line', () {
      final content = [
        'SF:lib/empty.dart',
        'LF:0',
        'LH:0',
        'end_of_record',
      ].join('\n');

      expect(
        () => parseLcov(content),
        throwsA(
          isA<CoverageFormatException>().having(
            (error) => error.message,
            'message',
            contains('没有任何可统计'),
          ),
        ),
      );
    });

    test('should_reject_corrupted_records', () {
      final cases = <String, String>{
        '缺少 end_of_record': 'SF:lib/a.dart\nDA:1,1\n',
        '未知记录': 'SF:lib/a.dart\nGARBAGE\nend_of_record\n',
        'DA 在 SF 之前': 'DA:1,1\nend_of_record\n',
        'DA 字段不足': 'SF:lib/a.dart\nDA:1\nend_of_record\n',
        'DA 行号非正整数': 'SF:lib/a.dart\nDA:0,1\nend_of_record\n',
        'DA 命中非数字': 'SF:lib/a.dart\nDA:1,x\nend_of_record\n',
        'DA 命中为负数': 'SF:lib/a.dart\nDA:1,-1\nend_of_record\n',
        'SF 为空': 'SF:\nDA:1,1\nend_of_record\n',
        '重复 SF 未结束': 'SF:lib/a.dart\nSF:lib/b.dart\nDA:1,1\nend_of_record\n',
        '孤立 end_of_record': 'end_of_record\n',
        'LF 非数字': 'SF:lib/a.dart\nLF:x\nDA:1,1\nend_of_record\n',
      };

      for (final entry in cases.entries) {
        expect(
          () => parseLcov(entry.value),
          throwsA(isA<CoverageFormatException>()),
          reason: entry.key,
        );
      }
    });
  });

  group('阈值模式', () {
    test('should_compute_missing_lines_without_float_rounding_error', () {
      const threshold = ThresholdResult(
        enforced: true,
        thresholdPercent: 14,
        summary: CoverageSummary(coveredLines: 10, totalLines: 100),
      );

      expect(threshold.missingLines, 4);
    });

    test('should_pass_exactly_at_threshold_in_strict_mode', () async {
      final dir = await Directory.systemTemp.createTemp('coverage_test_');
      addTearDown(() => dir.delete(recursive: true));
      final report = File('${dir.path}/lcov.info')
        ..writeAsStringSync(_validReport(covered: 80, total: 100));
      final out = StringBuffer();
      final err = StringBuffer();

      final code = await runCoverageCheck(
        ['--report', report.path],
        out: out,
        err: err,
      );

      expect(code, exitOk);
      expect(out.toString(), contains('阈值检查: 已执行'));
      expect(out.toString(), contains('覆盖率达到 80%'));
      expect(err.toString(), isEmpty);
    });

    test('should_fail_in_strict_mode_even_when_rounded_to_80', () async {
      final dir = await Directory.systemTemp.createTemp('coverage_test_');
      addTearDown(() => dir.delete(recursive: true));
      final report = File('${dir.path}/lcov.info')
        ..writeAsStringSync(_validReport(covered: 19999, total: 25000));
      final out = StringBuffer();

      final code = await runCoverageCheck(
        ['--report', report.path],
        out: out,
        err: StringBuffer(),
      );

      expect(code, exitBelowThreshold);
      expect(out.toString(), contains('行覆盖率: 80.00% (19999/25000)'));
      expect(out.toString(), contains('低于阈值 80%'));
      expect(out.toString(), contains('差 0.00 个百分点'));
      expect(out.toString(), contains('至少还需覆盖 1 行'));
    });

    test('should_report_gap_without_failing_in_report_only_mode', () async {
      final dir = await Directory.systemTemp.createTemp('coverage_test_');
      addTearDown(() => dir.delete(recursive: true));
      final report = File('${dir.path}/lcov.info')
        ..writeAsStringSync(_validReport(covered: 7, total: 10));
      final out = StringBuffer();

      final code = await runCoverageCheck(
        ['--report', report.path, '--report-only'],
        out: out,
        err: StringBuffer(),
      );

      expect(code, exitOk);
      expect(out.toString(), contains('阈值检查: 未执行（仅报告模式）'));
      expect(out.toString(), contains('70.00%'));
      expect(out.toString(), contains('低于 80% 10.00 个百分点'));
      expect(out.toString(), contains('还需覆盖 1 行'));
    });

    test('should_fail_validation_regardless_of_threshold_mode', () async {
      final dir = await Directory.systemTemp.createTemp('coverage_test_');
      addTearDown(() => dir.delete(recursive: true));
      final report = File('${dir.path}/lcov.info')
        ..writeAsStringSync('SF:lib/a.dart\nDA:1,1\n');
      final err = StringBuffer();

      final code = await runCoverageCheck(
        ['--report', report.path, '--report-only'],
        out: StringBuffer(),
        err: err,
      );

      expect(code, exitInvalidReport);
      expect(err.toString(), contains('覆盖率报告无效'));
    });

    test('should_fail_when_report_is_missing', () async {
      final err = StringBuffer();
      final code = await runCoverageCheck(
        ['--report', '/definitely/not/here/lcov.info', '--report-only'],
        out: StringBuffer(),
        err: err,
      );

      expect(code, exitInvalidReport);
      expect(err.toString(), contains('报告文件不存在'));
    });

    test('should_output_machine_readable_json', () async {
      final dir = await Directory.systemTemp.createTemp('coverage_test_');
      addTearDown(() => dir.delete(recursive: true));
      final report = File('${dir.path}/lcov.info')
        ..writeAsStringSync(_validReport(covered: 9, total: 10));
      final out = StringBuffer();

      final code = await runCoverageCheck(
        ['--report', report.path, '--json'],
        out: out,
        err: StringBuffer(),
      );

      expect(code, exitOk);
      final json = jsonDecode(out.toString()) as Map<String, dynamic>;
      expect(json['coveredLines'], 9);
      expect(json['totalLines'], 10);
      expect(json['percent'], '90.00');
      expect(json['thresholdEnforced'], true);
      expect(json['thresholdMet'], true);
      expect(json['passed'], true);
    });
  });

  group('check_coverage.sh 回归', () {
    late Directory repo;
    late Directory fakeBin;
    late File localReport;
    const oldReport = 'SF:lib/old.dart\nDA:1,1\nend_of_record\n';

    Future<void> copyTool() async {
      await File(
        '${repo.path}/scripts/check_coverage.sh',
      ).create(recursive: true);
      await File(
        'scripts/check_coverage.sh',
      ).copy('${repo.path}/scripts/check_coverage.sh');
      await Directory('${repo.path}/tool/coverage').create(recursive: true);
      for (final name in ['coverage_check.dart', 'lcov.dart']) {
        await File(
          'tool/coverage/$name',
        ).copy('${repo.path}/tool/coverage/$name');
      }
    }

    Future<void> writeFakeFlutter() async {
      final fake = File('${fakeBin.path}/flutter');
      await fake.writeAsString('''
#!/bin/bash
report=""
for arg in "\$@"; do
  case "\$arg" in
    --coverage-path=*) report="\${arg#--coverage-path=}" ;;
  esac
done
if [ -n "\${FAKE_REPORT_SOURCE:-}" ]; then
  cp "\$FAKE_REPORT_SOURCE" "\$report"
fi
exit "\${FAKE_EXIT:-0}"
''');
      final chmod = await Process.run('chmod', ['+x', fake.path]);
      expect(chmod.exitCode, 0);
    }

    Future<ProcessResult> runScript({
      required int fakeExit,
      String? reportSource,
      List<String> args = const [],
    }) async {
      return Process.run(
        'bash',
        ['scripts/check_coverage.sh', ...args],
        workingDirectory: repo.path,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
        environment: {
          ...Platform.environment,
          'FLUTTER_BIN': '${fakeBin.path}/flutter',
          'DART_BIN': _whichDart(),
          'FAKE_EXIT': '$fakeExit',
          'FAKE_REPORT_SOURCE': ?reportSource,
          'TMPDIR': '${repo.path}/tmp',
        },
      );
    }

    setUp(() async {
      repo = await Directory.systemTemp.createTemp('coverage_script_repo_');
      await Directory('${repo.path}/tmp').create();
      await Directory('${repo.path}/coverage').create();
      localReport = File('${repo.path}/coverage/lcov.info')
        ..writeAsStringSync(oldReport);
      fakeBin = await Directory.systemTemp.createTemp('coverage_fake_flutter_');
      await copyTool();
      await writeFakeFlutter();
    });

    tearDown(() async {
      await repo.delete(recursive: true);
      await fakeBin.delete(recursive: true);
    });

    test('should_keep_old_report_and_fail_when_tests_fail', () async {
      final newReport = File('${repo.path}/tmp/new.info')
        ..writeAsStringSync(_validReport(covered: 10, total: 10));

      final result = await runScript(fakeExit: 1, reportSource: newReport.path);

      expect(result.exitCode, 1);
      expect(result.stderr.toString(), contains('测试失败'));
      expect(localReport.readAsStringSync(), oldReport);
      expect(
        Directory('${repo.path}/tmp').listSync().where(
          (entry) => entry.path.contains('ios-club-coverage.'),
        ),
        isEmpty,
        reason: '临时报告目录应在退出时清理',
      );
    });

    test('should_fail_when_tests_succeed_without_report', () async {
      final result = await runScript(fakeExit: 0);

      expect(result.exitCode, 2);
      expect(result.stderr.toString(), contains('覆盖率报告无效'));
      expect(result.stderr.toString(), contains('未更新 coverage/lcov.info'));
      expect(localReport.readAsStringSync(), oldReport);
    });

    test('should_fail_when_report_is_corrupted', () async {
      final corrupted = File('${repo.path}/tmp/corrupted.info')
        ..writeAsStringSync('SF:lib/a.dart\nDA:not-a-line\n');

      final result = await runScript(fakeExit: 0, reportSource: corrupted.path);

      expect(result.exitCode, 2);
      expect(result.stderr.toString(), contains('覆盖率报告无效'));
      expect(localReport.readAsStringSync(), oldReport);
    });

    test('should_validate_report_and_pass_at_80_percent', () async {
      final newReport = File('${repo.path}/tmp/new.info')
        ..writeAsStringSync(_validReport(covered: 80, total: 100));

      final result = await runScript(fakeExit: 0, reportSource: newReport.path);

      expect(result.exitCode, 0, reason: result.stderr.toString());
      expect(result.stdout.toString(), contains('行覆盖率: 80.00%'));
      expect(result.stdout.toString(), contains('通过'));
      expect(localReport.readAsStringSync(), newReport.readAsStringSync());
    });

    test(
      'should_update_valid_report_but_fail_strict_threshold_below_80',
      () async {
        final newReport = File('${repo.path}/tmp/new.info')
          ..writeAsStringSync(_validReport(covered: 19999, total: 25000));

        final result = await runScript(
          fakeExit: 0,
          reportSource: newReport.path,
        );

        expect(result.exitCode, 1);
        expect(result.stdout.toString(), contains('行覆盖率: 80.00%'));
        expect(result.stdout.toString(), contains('低于阈值 80%'));
        expect(localReport.readAsStringSync(), newReport.readAsStringSync());
      },
    );

    test('should_not_fail_below_threshold_in_report_only_mode', () async {
      final newReport = File('${repo.path}/tmp/new.info')
        ..writeAsStringSync(_validReport(covered: 7, total: 10));

      final result = await runScript(
        fakeExit: 0,
        reportSource: newReport.path,
        args: ['--report-only'],
      );

      expect(result.exitCode, 0, reason: result.stderr.toString());
      expect(result.stdout.toString(), contains('阈值检查: 未执行（仅报告模式）'));
      expect(result.stdout.toString(), contains('70.00%'));
      expect(localReport.readAsStringSync(), newReport.readAsStringSync());
    });
  });
}

String _whichDart() {
  final result = Process.runSync('which', ['dart']);
  return (result.stdout as String).trim();
}
