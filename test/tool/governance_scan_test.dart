import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/governance/runner.dart';

const _materialImport = "import 'package:material_ui/material_ui.dart';\n";
const _validRules = 'tool/governance/rules.json';

Future<Map<String, Object?>> _run(
  Directory root, {
  List<String> args = const ['--json'],
  required int expectedExit,
  StringSink? errOut,
}) async {
  final out = StringBuffer();
  final err = errOut ?? StringBuffer();
  final code = await runGovernanceScan(
    ['--root', root.path, '--now', '2026-12-30', ...args],
    out: out,
    err: err,
    workingDirectory: root.path,
  );
  expect(code, expectedExit, reason: 'stderr: $err\nstdout: $out');
  if (expectedExit == 0 || expectedExit == 1) {
    final decoded = jsonDecode(out.toString());
    expect(decoded, isA<Map<String, dynamic>>());
    return (decoded as Map<String, dynamic>).cast<String, Object?>();
  }
  return <String, Object?>{};
}

Future<Directory> _tempRoot() async {
  final root = await Directory.systemTemp.createTemp('governance_test_');
  await Directory('${root.path}/tool/governance').create(recursive: true);
  await File(
    '${root.path}/$_validRules',
  ).writeAsString(File('tool/governance/rules.json').readAsStringSync());
  await File(
    '${root.path}/tool/governance/exceptions.json',
  ).writeAsString('{"exceptions": []}\n');
  return root;
}

Future<void> _write(Directory root, String relative, String content) async {
  final file = File('${root.path}/$relative');
  await file.parent.create(recursive: true);
  await file.writeAsString(content);
}

Future<void> _setPolicy(
  Directory root,
  String rule,
  Map<String, Object?> overrides,
) async {
  final file = File('${root.path}/$_validRules');
  final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final rules = map['rules'] as Map<String, dynamic>;
  final current = rules[rule] as Map<String, dynamic>;
  current.addAll(overrides);
  await file.writeAsString(const JsonEncoder.withIndent('  ').convert(map));
}

Future<String> _git(Directory root, List<String> args) async {
  final result = await Process.run(
    'git',
    args,
    workingDirectory: root.path,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  expect(
    result.exitCode,
    0,
    reason: 'git ${args.join(' ')} failed: ${result.stderr}',
  );
  return result.stdout as String;
}

Future<void> _commitBase(Directory root) async {
  await _git(root, ['init', '-q']);
  await _git(root, ['config', 'user.email', 'test@example.com']);
  await _git(root, ['config', 'user.name', 'Test']);
  await _git(root, ['add', '.']);
  await _git(root, ['commit', '-q', '-m', 'base']);
}

List<Map<String, Object?>> _findings(
  Map<String, Object?> report, {
  String? rule,
  String? file,
}) {
  final list = (report['findings']! as List)
      .cast<Map<String, dynamic>>()
      .map((item) => item.cast<String, Object?>())
      .toList();
  return list.where((item) {
    if (rule != null && item['rule'] != rule) return false;
    if (file != null && item['file'] != file) return false;
    return true;
  }).toList();
}

Map<String, int> _ruleStats(Map<String, Object?> report, String rule) {
  final summary = report['summary']! as Map<String, Object?>;
  final byRule = summary['byRule']! as Map<String, dynamic>;
  return (byRule[rule] as Map<String, dynamic>).cast<String, int>();
}

void main() {
  group('日志规则', () {
    test(
      'should_flag_direct_sensitive_output_and_bypass_without_echoing_values',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/core/sample.dart', '''
import 'dart:developer' as dev;
import 'dart:io';
import 'package:logger/logger.dart';

void logStuff(Map<String, Object?> headers, String token) {
  print('token=\$token');
  debugPrint('Authorization: Bearer \$token');
  dev.log('cookie=\${headers['cookie']}');
  stdout.writeln('request headers: \$headers');
  print('password=SYNTH_SECRET_VALUE_42');
  Logger().i('token=\$token');
  print('operation completed');
  AppLogger.info('token=\$token');
}

void printToken(String token) {
  printSomething('token=\$token');
  // print('password=comment');
  const note = "print('token=literal')";
}
''');
        final reportPath = '${root.path}/report.json';
        final report = await _run(
          root,
          args: ['--json', '--report', reportPath],
          expectedExit: 0,
        );

        final sensitive = _findings(report, rule: 'log-sensitive-direct');
        final bypass = _findings(report, rule: 'log-bypass-exit');
        expect(sensitive, hasLength(6));
        expect(bypass, hasLength(1));
        expect(bypass.single['line'], 12);

        final reportText = File(reportPath).readAsStringSync();
        for (final output in [jsonEncode(report), reportText]) {
          expect(output, isNot(contains('SYNTH_SECRET_VALUE_42')));
          expect(output, isNot(contains('token=\$token')));
          expect(output, isNot(contains('print(')));
          expect(output, contains('log-sensitive-direct'));
        }
        expect(sensitive.every((item) => item['suggestion'] != null), isTrue);
      },
    );
  });

  group('日志规则', () {
    test(
      'should_detect_logger_variable_calls_and_throttled_debug_print',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/core/logger_var.dart', '''
import 'package:logger/logger.dart';

void f(String token) {
  final logger = Logger();
  logger.i('token=\$token');
  logger.w('operation done');
  debugPrintThrottled('token=\$token');
}
''');
        final report = await _run(root, expectedExit: 0);
        final sensitive = _findings(report, rule: 'log-sensitive-direct');
        final bypass = _findings(report, rule: 'log-bypass-exit');
        expect(sensitive, hasLength(2), reason: jsonEncode(report));
        expect(bypass, hasLength(2), reason: jsonEncode(report));
        expect(sensitive.map((item) => item['declaration']).toSet(), {'f'});
        expect(bypass.map((item) => item['declaration']).toSet(), {'f'});
      },
    );
  });

  group('UI 网络规则', () {
    test(
      'should_flag_dio_http_and_httpclient_aliases_and_constructors',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/ui/pages/network_bad.dart', '''
import 'package:dio/dio.dart' as d;
import 'package:http/http.dart' as h;
import 'dart:io' as io;

class Page {
  final d.Dio Function(String origin)? clientFactory;

  Future<void> run() async {
    final a = d.Dio();
    await a.get('/scores');
    final d.Dio b = d.Dio(baseUrl: 'https://example.test');
    await b.post('/login');
    await b.delete('/records');
    await d.Dio().fetch('/records');
    await h.get(Uri.parse('https://example.test/a'));
    final c = h.Client();
    await c.send(h.Request('POST', Uri.parse('https://example.test')));
    await c.get(Uri.parse('https://example.test/b'));
    final ioClient = io.HttpClient();
    await ioClient.getUrl(Uri.parse('https://example.test'));
    await io.HttpClient().openUrl('GET', Uri.parse('https://example.test'));
  }
}
''');
        final report = await _run(root, expectedExit: 0);
        final direct = _findings(report, rule: 'ui-network-direct');
        expect(direct, hasLength(9), reason: jsonEncode(report));
        expect(_findings(report, rule: 'ui-network-review'), isEmpty);
        expect(_findings(report, rule: 'log-sensitive-direct'), isEmpty);
      },
    );

    test(
      'should_detect_dio_uri_methods_and_isolate_field_and_method_types_per_class',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/ui/pages/network_class_scope.dart', '''
import 'package:dio/dio.dart';

class Cache {
  String get(String key) => key;
}

class PageA {
  final Dio client = Dio();
  Dio makeDio() => Dio();

  Future<void> run() async {
    await client.get('/from-field');
    await client.getUri(Uri.parse('/from-field-uri'));
    await makeDio().get('/from-method');
    await makeDio().postUri(Uri.parse('/from-method-uri'));
  }
}

class PageB {
  final Cache client = Cache();
  Cache makeDio() => Cache();

  void run() {
    client.get('/safe');
    client.getUri('/safe-uri');
    makeDio().get('/safe-method');
  }
}

Future<void> allUri(Dio dio) async {
  await dio.getUri(Uri.parse('/a'));
  await dio.postUri(Uri.parse('/a'));
  await dio.putUri(Uri.parse('/a'));
  await dio.deleteUri(Uri.parse('/a'));
  await dio.patchUri(Uri.parse('/a'));
  await dio.headUri(Uri.parse('/a'));
  await dio.requestUri('GET', Uri.parse('/a'));
  await dio.downloadUri(Uri.parse('/a'), '/tmp/out');
}

void unknownReceiver(dynamic api) {
  api.postUri(Uri.parse('/needs-review'));
}
''');
        final report = await _run(root, expectedExit: 0);
        final direct = _findings(report, rule: 'ui-network-direct');
        expect(direct, hasLength(12), reason: jsonEncode(report));
        final declarations = direct.map((item) => item['declaration']).toSet();
        expect(declarations, {'PageA.run', 'allUri'});
        expect(
          direct.where((item) => item['declaration'] == 'PageA.run'),
          hasLength(4),
        );
        final pageB = direct.where(
          (item) => (item['declaration'] as String).startsWith('PageB.'),
        );
        expect(pageB, isEmpty, reason: 'PageB 的同名字段/方法不应被 PageA 类型污染');

        final review = _findings(report, rule: 'ui-network-review');
        expect(review, hasLength(1), reason: jsonEncode(report));
        expect(review.single['declaration'], 'unknownReceiver');
      },
    );

    test(
      'should_not_flag_imports_exception_types_factories_or_service_calls',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/ui/pages/keys_like.dart', '''
import 'package:dio/dio.dart';

class KeysPage {
  final Dio Function(String origin)? clientFactory;
  Future<void> run(Object? error) async {
    if (error is DioException) return;
    final client = something.unresolved;
    client.allowRenewal();
  }
}
''');
        await _write(root, 'lib/core/services/api.dart', '''
import 'package:dio/dio.dart';
final Dio dio = Dio();
Future<void> fetch() async {
  await dio.get('/scores');
  await dio.post('/login');
}
''');
        final report = await _run(root, expectedExit: 0);
        expect(_findings(report, rule: 'ui-network-direct'), isEmpty);
        expect(_findings(report, rule: 'ui-network-review'), isEmpty);
      },
    );

    test(
      'should_distinguish_business_same_name_methods_and_review_unknown_receivers',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/ui/pages/business.dart', '''
import 'package:http/http.dart' as h;

class Cache {
  String get(String key) => key;
  String fetch(String path) => path;
}

class Repo {
  Future<void> send(String data) async {}
}

class PermissionSpec {
  final Permission permission = Permission();
  Future<void> request() async {}
}

class Permission {
  Future<void> request() async {}
}

class ActionChannel {
  static Future<void> request({required String tileId, required String action}) async {}
}

void useTyped(Cache cache, Repo repo, PermissionSpec spec) {
  cache.get('/not-a-url');
  cache.fetch('/not-a-url');
  repo.send('data');
  spec.permission.request();
  ActionChannel.request(tileId: '1', action: 'open');
}

void useUnknown(dynamic api, Object repo, dynamic ref) {
  api.get('/scores');
  ref.read(repo);
}
''');
        final report = await _run(root, expectedExit: 0);
        expect(_findings(report, rule: 'ui-network-direct'), isEmpty);
        final review = _findings(report, rule: 'ui-network-review');
        expect(review, hasLength(1), reason: jsonEncode(report));
        expect(review.single['file'], 'lib/ui/pages/business.dart');
        expect(review.single['kind'], 'review');
      },
    );
  });

  group('组件与文案规则', () {
    test(
      'should_flag_modal_bottom_sheet_and_visible_literals_but_skip_l10n_logs_and_generated_files',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(
          root,
          'lib/ui/pages/copy_screen.dart',
          '''${_materialImport}import 'package:luamris_ui/luamris_ui.dart';

class CopyScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    showModalBottomSheet<void>(context: context, builder: (_) => const SizedBox());
    showMcBottomSheet<void>(context: context, builder: (_) => const SizedBox());
    return Column(children: [
      const Text('保存'),
      Text("Save \$count"),
      const Text('共 \${n} 门课'),
      const Text('\${l.title}'),
      const Text('\${n} / \${m}'),
      const Text(''),
      const Text('123'),
      const Text('Emoji'),
      Text(l.title),
      const TextSpan(text: 'Hint text'),
      const InputDecoration(hintText: '请输入学号', labelText: 'Password'),
      const IconButton(tooltip: '删除', icon: Icon(Icons.add)),
      const McButton(label: '提交', onPressed: noop),
      AppLogger.info('保存失败'),
      GoRoute(name: 'settings', path: '/settings'),
    ]);
  }
}

void helper() {
  showModalBottomSheet;
}
''',
        );
        await _write(root, 'lib/ui/pages/generated.g.dart', '''
$_materialImport
const Widget generated = Text('generated');
''');
        await _write(root, 'lib/l10n/app_localizations_en.dart', '''
$_materialImport
const Widget generated = Text('generated');
''');
        await _write(root, 'lib/ui/pages/not_flutter.dart', '''
void helper() {
  Text('business');
}
''');
        final report = await _run(root, expectedExit: 0);

        final sheets = _findings(report, rule: 'ui-bottom-sheet-direct');
        expect(sheets, hasLength(1));
        expect(sheets.single['file'], 'lib/ui/pages/copy_screen.dart');
        expect(sheets.single['line'], 7);

        final literals = _findings(report, rule: 'ui-visible-literal');
        expect(literals, hasLength(9), reason: jsonEncode(literals));
        final lines = literals.map((item) => item['line']).toSet();
        expect(lines, {10, 11, 12, 17, 19, 20, 21, 22});
        expect(literals.every((item) => item['kind'] == 'violation'), isTrue);
        expect(literals.every((item) => item['blocking'] == false), isTrue);
      },
    );

    test(
      'should_scan_visible_literals_imported_from_flutter_cupertino',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/ui/pages/cup.dart', '''
import 'package:flutter/cupertino.dart';

const Widget cupText = Text('硬编码文案');
''');
        final report = await _run(root, expectedExit: 0);
        final literals = _findings(report, rule: 'ui-visible-literal');
        expect(literals, hasLength(1), reason: jsonEncode(report));
        expect(literals.single['file'], 'lib/ui/pages/cup.dart');
      },
    );
  });

  group('增量比较、例外与阻断', () {
    const basePage = '''$_materialImport
Widget buildA() {
  showModalBottomSheet<void>(context: c, builder: b);
  return const Text('保存');
}

Widget buildB() {
  return const Text('取消');
}
''';

    test(
      'should_report_only_same_file_and_new_file_additions_when_lines_shift',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/ui/pages/page.dart', basePage);
        await _commitBase(root);

        await _write(root, 'lib/ui/pages/page.dart', '''$_materialImport

// 行号发生变化，但调用没有变。
Widget buildA() {
  showModalBottomSheet<void>(context: c, builder: b);
  showModalBottomSheet<void>(context: c, builder: b);
  return const Text('保存');
}

Widget buildB() {
  return const Text('取消');
}
''');
        await _write(root, 'lib/ui/pages/new_page.dart', '''$_materialImport
Widget buildNew() => const Text('新增');
''');

        final report = await _run(
          root,
          args: ['--json', '--base', 'HEAD'],
          expectedExit: 0,
        );
        expect(report['comparedToBase'], isTrue);
        final summary = report['summary']! as Map<String, Object?>;
        expect(summary['new'], 2);
        expect(summary['existing'], 3);
        expect(summary['exception'], 0);

        final findings = _findings(report);
        final shifted = findings.firstWhere(
          (item) =>
              item['rule'] == 'ui-bottom-sheet-direct' &&
              item['file'] == 'lib/ui/pages/page.dart' &&
              item['status'] == 'existing',
        );
        expect(shifted['line'], 6, reason: '行号上移后仍按声明与调用特征匹配到基点');

        final newSheet = findings.where(
          (item) =>
              item['rule'] == 'ui-bottom-sheet-direct' &&
              item['file'] == 'lib/ui/pages/page.dart' &&
              item['status'] == 'new',
        );
        expect(newSheet, hasLength(1));
        expect(newSheet.single['line'], 7);

        final newPage = findings.where(
          (item) =>
              item['file'] == 'lib/ui/pages/new_page.dart' &&
              item['status'] == 'new',
        );
        expect(newPage, hasLength(1));
        expect(newPage.single['rule'], 'ui-visible-literal');
      },
    );

    test('should_fail_explicitly_when_base_ref_cannot_be_resolved', () async {
      final root = await _tempRoot();
      addTearDown(() => root.delete(recursive: true));
      await _write(root, 'lib/ui/pages/page.dart', basePage);
      await _commitBase(root);

      final err = StringBuffer();
      final out = StringBuffer();
      final code = await runGovernanceScan(
        ['--root', root.path, '--base', 'missing-ref', '--json'],
        out: out,
        err: err,
        workingDirectory: root.path,
      );
      expect(code, 2);
      expect(err.toString(), contains('无法取得基点'));
      expect(out.toString(), isEmpty, reason: '不能把缺少基点显示成零问题');
    });

    test(
      'should_apply_specific_exception_count_and_report_unused_entries',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/ui/pages/page.dart', '''$_materialImport
Widget buildA() {
  showModalBottomSheet<void>(context: c, builder: b);
  showModalBottomSheet<void>(context: c, builder: b);
  return const SizedBox();
}
''');
        final first = await _run(root, expectedExit: 0);
        final newSheet = _findings(first, rule: 'ui-bottom-sheet-direct').first;
        expect(newSheet['status'], 'new');

        await _write(
          root,
          'tool/governance/exceptions.json',
          jsonEncode({
            'exceptions': [
              {
                'rule': 'ui-bottom-sheet-direct',
                'file': 'lib/ui/pages/page.dart',
                'declaration': newSheet['declaration'],
                'fingerprint': newSheet['fingerprint'],
                'count': 1,
                'reason': '平台特例：需要原生底部弹窗',
                'owner': 'team-ui',
                'reviewBy': '2027-01-31',
              },
            ],
          }),
        );
        final report = await _run(root, expectedExit: 0);
        final summary = report['summary']! as Map<String, Object?>;
        expect(summary['exception'], 1);
        expect(summary['new'], 1, reason: '例外只覆盖指定调用的一条，多出的仍算新增');
        final applied = report['appliedExceptions']! as List;
        expect(applied, hasLength(1));
        expect((applied.single as Map)['applied'], 1);

        // 例外不再命中时也应提示，便于清理过期或无用的例外。
        final unused = report['unusedExceptions']! as List;
        expect(unused, isEmpty);
      },
    );

    test(
      'should_fail_explicitly_when_exception_is_expired_or_uses_wildcards',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/ui/pages/page.dart', '''$_materialImport
Widget buildA() => const Text('保存');
''');
        await _write(
          root,
          'tool/governance/exceptions.json',
          jsonEncode({
            'exceptions': [
              {
                'rule': 'ui-visible-literal',
                'file': 'lib/ui/pages/page.dart',
                'declaration': 'buildA',
                'fingerprint': 'deadbeef0000',
                'count': 1,
                'reason': '品牌名',
                'owner': 'team-ui',
                'reviewBy': '2026-12-29',
              },
            ],
          }),
        );
        final expiredErr = StringBuffer();
        final code = await runGovernanceScan(
          ['--root', root.path, '--now', '2026-12-30', '--json'],
          out: StringBuffer(),
          err: expiredErr,
          workingDirectory: root.path,
        );
        expect(code, 2);
        expect(expiredErr.toString(), contains('例外已到期'));

        await _write(
          root,
          'tool/governance/exceptions.json',
          jsonEncode({
            'exceptions': [
              {
                'rule': 'ui-visible-literal',
                'file': 'lib/ui/**',
                'declaration': 'buildA',
                'fingerprint': 'deadbeef0000',
                'count': 1,
                'reason': '整目录豁免',
                'owner': 'team-ui',
                'reviewBy': '2027-01-31',
              },
            ],
          }),
        );
        final wildcardErr = StringBuffer();
        final wildcardCode = await runGovernanceScan(
          ['--root', root.path, '--now', '2026-12-30', '--json'],
          out: StringBuffer(),
          err: wildcardErr,
          workingDirectory: root.path,
        );
        expect(wildcardCode, 2);
        expect(wildcardErr.toString(), contains('具体文件'));
      },
    );

    test(
      'should_only_block_new_violations_of_blocking_rules_when_enabled',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _setPolicy(root, 'ui-bottom-sheet-direct', {'blocking': true});
        await _write(root, 'lib/ui/pages/page.dart', basePage);
        await _commitBase(root);

        // 已有的基点命中不应阻断。
        final existing = await _run(
          root,
          args: ['--json', '--base', 'HEAD', '--fail-on-blocking'],
          expectedExit: 0,
        );
        expect(
          (existing['summary']! as Map<String, Object?>)['blockingNew'],
          0,
        );

        // 同文件新增一条阻断规则命中时返回非零，且报告真实新增。
        await _write(root, 'lib/ui/pages/page.dart', '''$_materialImport
Widget buildA() {
  showModalBottomSheet<void>(context: c, builder: b);
  showModalBottomSheet<void>(context: c, builder: b);
  return const Text('保存');
}

Widget buildB() {
  return const Text('取消');
}
''');
        final blocked = await _run(
          root,
          args: ['--json', '--base', 'HEAD', '--fail-on-blocking'],
          expectedExit: 1,
        );
        final summary = blocked['summary']! as Map<String, Object?>;
        expect(summary['blockingNew'], 1);
        expect(_ruleStats(blocked, 'ui-bottom-sheet-direct')['new'], 1);
        expect(_ruleStats(blocked, 'ui-bottom-sheet-direct')['blocking'], 1);

        // 不加 --fail-on-blocking 时只报告不失败。
        await _run(root, args: ['--json', '--base', 'HEAD'], expectedExit: 0);
      },
    );

    test(
      'should_not_stack_base_and_exception_allowance_for_same_call',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _setPolicy(root, 'ui-bottom-sheet-direct', {'blocking': true});
        await _write(root, 'lib/ui/pages/page.dart', '''$_materialImport
Widget buildA() {
  showModalBottomSheet<void>(context: c, builder: b);
  return const SizedBox();
}
''');
        await _commitBase(root);

        // 先从完整扫描取得精确指纹，再为这条基线存量登记例外。
        final full = await _run(root, expectedExit: 0);
        final sheet = _findings(full, rule: 'ui-bottom-sheet-direct').single;
        await _write(
          root,
          'tool/governance/exceptions.json',
          jsonEncode({
            'exceptions': [
              {
                'rule': 'ui-bottom-sheet-direct',
                'file': 'lib/ui/pages/page.dart',
                'declaration': sheet['declaration'],
                'fingerprint': sheet['fingerprint'],
                'count': 1,
                'reason': '平台特例：需要原生底部弹窗',
                'owner': 'team-ui',
                'reviewBy': '2027-01-31',
              },
            ],
          }),
        );

        // 无新增：例外优先命中，不再重复计为 existing，也不留 unused。
        final unchanged = await _run(
          root,
          args: ['--json', '--base', 'HEAD', '--fail-on-blocking'],
          expectedExit: 0,
        );
        final unchangedSummary = unchanged['summary']! as Map<String, Object?>;
        expect(unchangedSummary['total'], 1);
        expect(unchangedSummary['exception'], 1);
        expect(unchangedSummary['existing'], 0);
        expect(unchangedSummary['new'], 0);
        expect(unchangedSummary['blockingNew'], 0);
        expect(unchanged['unusedExceptions'], isEmpty);

        // 同一声明新增第二条同指纹调用：超出 max(base=1, exception=1) 的
        // 那一条必须算新增并阻断，不能被“存量 + 例外”双计吞掉。
        await _write(root, 'lib/ui/pages/page.dart', '''$_materialImport
Widget buildA() {
  showModalBottomSheet<void>(context: c, builder: b);
  showModalBottomSheet<void>(context: c, builder: b);
  return const SizedBox();
}
''');
        final blocked = await _run(
          root,
          args: ['--json', '--base', 'HEAD', '--fail-on-blocking'],
          expectedExit: 1,
        );
        final blockedSummary = blocked['summary']! as Map<String, Object?>;
        expect(blockedSummary['total'], 2);
        expect(blockedSummary['exception'], 1);
        expect(blockedSummary['existing'], 0);
        expect(blockedSummary['new'], 1);
        expect(blockedSummary['blockingNew'], 1);
        expect(blocked['unusedExceptions'], isEmpty);
      },
    );

    test(
      'should_fail_explicitly_on_syntax_errors_instead_of_reporting_zero',
      () async {
        final root = await _tempRoot();
        addTearDown(() => root.delete(recursive: true));
        await _write(root, 'lib/ui/pages/broken.dart', 'void main( {\n');
        final err = StringBuffer();
        final out = StringBuffer();
        final code = await runGovernanceScan(
          ['--root', root.path, '--now', '2026-12-30', '--json'],
          out: out,
          err: err,
          workingDirectory: root.path,
        );
        expect(code, 2);
        expect(err.toString(), contains('无法解析'));
        expect(out.toString(), isEmpty);
      },
    );
  });

  group('当前仓库基线', () {
    test(
      'should_have_no_unified_exit_bypasses_or_ui_network_violations',
      () async {
        final out = StringBuffer();
        final err = StringBuffer();
        final code = await runGovernanceScan(
          ['--now', '2026-12-30', '--json'],
          out: out,
          err: err,
        );
        expect(code, 0, reason: err.toString());
        final report = (jsonDecode(out.toString()) as Map<String, dynamic>)
            .cast<String, Object?>();
        expect(_ruleStats(report, 'log-sensitive-direct')['total'], 0);
        expect(_ruleStats(report, 'log-bypass-exit')['total'], 0);
        expect(_ruleStats(report, 'ui-network-direct')['total'], 0);
        expect(_ruleStats(report, 'ui-network-review')['total'], 0);
        expect(_ruleStats(report, 'ui-bottom-sheet-direct')['total'], 0);
        // 可见文案规则先报告存量，不允许直接阻断。
        expect(_ruleStats(report, 'ui-visible-literal')['blocking'], 0);
      },
    );
  });
}
