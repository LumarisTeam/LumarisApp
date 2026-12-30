import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/governance/skills_check.dart';

String _dirHash(Directory dir) {
  final files =
      dir.listSync(recursive: true, followLinks: false).whereType<File>().map((
        file,
      ) {
        final relative = file.path
            .substring(dir.path.length + 1)
            .replaceAll('\\', '/');
        return (relative: relative, file: file);
      }).toList()..sort((a, b) => a.relative.compareTo(b.relative));
  final digest = _DigestSink();
  final input = sha256.startChunkedConversion(digest);
  for (final item in files) {
    input.add(utf8.encode(item.relative));
    input.add(item.file.readAsBytesSync());
  }
  input.close();
  return digest.value.toString();
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

Future<void> _write(String path, String content) async {
  final file = File(path);
  await file.parent.create(recursive: true);
  await file.writeAsString(content);
}

Future<Directory> _fixture() async {
  final root = await Directory.systemTemp.createTemp('skills_check_test_');
  await _write(
    '${root.path}/.agents/skills/demo/SKILL.md',
    '---\nname: demo\ndescription: Demo skill\n---\n\n# Demo\n\nSee [guide](GUIDE.md).\n',
  );
  await _write('${root.path}/.agents/skills/demo/GUIDE.md', '# Guide\n');
  await _write(
    '${root.path}/.agents/skills/local-one/SKILL.md',
    '---\nname: local-one\ndescription: Local skill\n---\n\n# Local\n',
  );
  await _write(
    '${root.path}/skills-lock.json',
    jsonEncode({
      'version': 1,
      'skills': {
        'demo': {
          'source': 'example/skills',
          'sourceType': 'github',
          'skillPath': 'skills/demo/SKILL.md',
          'computedHash': _dirHash(
            Directory('${root.path}/.agents/skills/demo'),
          ),
        },
      },
    }),
  );
  await _write(
    '${root.path}/tool/governance/skills-local.json',
    jsonEncode({
      'reviewBy': '2027-03-31',
      'skills': {
        'local-one': {
          'source': '项目本地技能',
          'sourceType': 'local',
          'skillPath': 'SKILL.md',
          'computedHash': _dirHash(
            Directory('${root.path}/.agents/skills/local-one'),
          ),
          'decision': '保留',
          'reason': '项目专用',
          'owner': 'project',
          'reviewBy': '2027-03-31',
        },
      },
    }),
  );
  for (final tool in ['.claude', '.gemini']) {
    await Directory('${root.path}/$tool').create(recursive: true);
    await Link('${root.path}/$tool/skills').create('../.agents/skills');
  }
  return root;
}

Future<int> _check(
  Directory root, {
  StringSink? out,
  StringSink? err,
  List<String> extra = const [],
}) {
  return runSkillsCheck(
    ['--root', root.path, '--now', '2026-12-30', ...extra],
    out: out ?? StringBuffer(),
    err: err ?? StringBuffer(),
    workingDirectory: root.path,
  );
}

void main() {
  test('should_pass_for_registered_locked_and_local_skills', () async {
    final root = await _fixture();
    addTearDown(() => root.delete(recursive: true));
    final out = StringBuffer();
    final code = await _check(root, out: out);
    expect(code, 0, reason: out.toString());
    expect(out.toString(), contains('2 个技能'));
    expect(out.toString(), contains('锁文件 1'));
    expect(out.toString(), contains('本地登记 1'));
    expect(out.toString(), contains('2027-03-31'));
  });

  test('should_fail_when_hash_differs_from_lock_or_local_manifest', () async {
    final root = await _fixture();
    addTearDown(() => root.delete(recursive: true));
    await File('${root.path}/.agents/skills/local-one/SKILL.md').writeAsString(
      '---\nname: local-one\ndescription: Local skill\n---\n\n# Changed\n',
    );
    final out = StringBuffer();
    final code = await _check(root, out: out);
    expect(code, 1);
    expect(out.toString(), contains('本地技能内容与清单哈希不一致'));
  });

  test('should_fail_when_a_skill_directory_is_unregistered', () async {
    final root = await _fixture();
    addTearDown(() => root.delete(recursive: true));
    await _write(
      '${root.path}/.agents/skills/unlisted/SKILL.md',
      '---\nname: unlisted\ndescription: Unlisted\n---\n',
    );
    final out = StringBuffer();
    final code = await _check(root, out: out);
    expect(code, 1);
    expect(out.toString(), contains('未在锁文件或本地清单中登记: unlisted'));
  });

  test('should_fail_when_lock_points_to_missing_skill_directory', () async {
    final root = await _fixture();
    addTearDown(() => root.delete(recursive: true));
    await Directory('${root.path}/.agents/skills/demo').delete(recursive: true);
    final out = StringBuffer();
    final code = await _check(root, out: out);
    expect(code, 1);
    expect(out.toString(), contains('锁文件引用了不存在的技能目录: demo'));
  });

  test(
    'should_fail_on_broken_relative_link_and_frontmatter_mismatch',
    () async {
      final root = await _fixture();
      addTearDown(() => root.delete(recursive: true));
      final skill = File('${root.path}/.agents/skills/demo/SKILL.md');
      await skill.writeAsString(
        '---\nname: wrong\ndescription: Demo\n---\n\n[missing](NOPE.md)\n',
      );
      final lock = File('${root.path}/skills-lock.json');
      final json = jsonDecode(lock.readAsStringSync()) as Map<String, dynamic>;
      (json['skills'] as Map<String, dynamic>)['demo']['computedHash'] =
          _dirHash(Directory('${root.path}/.agents/skills/demo'));
      lock.writeAsStringSync(jsonEncode(json));

      final out = StringBuffer();
      final code = await _check(root, out: out);
      expect(code, 1);
      expect(out.toString(), contains('name 与目录不一致: demo'));
      expect(out.toString(), contains('相对引用不存在: NOPE.md'));
    },
  );

  test('should_fail_when_tool_symlink_is_missing_or_wrong', () async {
    final root = await _fixture();
    addTearDown(() => root.delete(recursive: true));
    await Link('${root.path}/.gemini/skills').delete();
    final out = StringBuffer();
    final code = await _check(root, out: out);
    expect(code, 1);
    expect(out.toString(), contains('缺少技能入口符号链接: .gemini/skills'));
  });

  test('should_accept_crlf_frontmatter_and_directory_relative_links', () async {
    final root = await _fixture();
    addTearDown(() => root.delete(recursive: true));
    final skill = File('${root.path}/.agents/skills/demo/SKILL.md');
    await skill.writeAsString(
      '---\r\nname: demo\r\ndescription: Demo\r\n---\r\n\r\n'
      '# Demo\r\n\r\nSee [docs](docs) and [guide](GUIDE.md).\r\n\r\n---\r\n',
    );
    await Directory('${root.path}/.agents/skills/demo/docs').create();
    final lock = File('${root.path}/skills-lock.json');
    final json = jsonDecode(lock.readAsStringSync()) as Map<String, dynamic>;
    (json['skills'] as Map<String, dynamic>)['demo']['computedHash'] = _dirHash(
      Directory('${root.path}/.agents/skills/demo'),
    );
    lock.writeAsStringSync(jsonEncode(json));

    final out = StringBuffer();
    final code = await _check(root, out: out);
    expect(code, 0, reason: out.toString());
    expect(out.toString(), contains('2 个技能'));
  });

  test('should_fail_after_local_review_date_and_pass_on_review_day', () async {
    final root = await _fixture();
    addTearDown(() => root.delete(recursive: true));
    final onDay = await runSkillsCheck(
      ['--root', root.path, '--now', '2027-03-31'],
      out: StringBuffer(),
      err: StringBuffer(),
    );
    expect(onDay, 0);

    final out = StringBuffer();
    final expired = await runSkillsCheck(
      ['--root', root.path, '--now', '2027-04-01'],
      out: out,
      err: StringBuffer(),
    );
    expect(expired, 1);
    expect(out.toString(), contains('本地技能复查已到期'));
    expect(out.toString(), contains('复查已到期: 2027-03-31'));
  });

  test('should_pass_on_current_repository_inventory', () async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runSkillsCheck(
      ['--now', '2026-12-30'],
      out: out,
      err: err,
    );
    expect(code, 0, reason: '${err.toString()}\n${out.toString()}');
    expect(out.toString(), contains('25 个技能'));
    expect(out.toString(), contains('锁文件 21'));
    expect(out.toString(), contains('本地登记 4'));
  });
}
