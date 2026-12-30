import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

const String _usage =
    '用法: dart tool/governance/skills_check.dart [--root <dir>] '
    '[--now YYYY-MM-DD] [--json]';

Future<void> main(List<String> arguments) async {
  exitCode = await runSkillsCheck(arguments);
}

class _Options {
  _Options({this.root, this.now, this.json = false, this.error});

  final String? root;
  final DateTime? now;
  final bool json;
  final String? error;
}

_Options _parse(List<String> arguments) {
  String? root;
  String? nowText;
  var json = false;
  for (var i = 0; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--root' || arg == '--now') {
      if (i + 1 >= arguments.length || arguments[i + 1].isEmpty) {
        return _Options(error: '$arg 需要参数值');
      }
      if (arg == '--root') {
        root = arguments[++i];
      } else {
        nowText = arguments[++i];
        if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(nowText) ||
            DateTime.tryParse(nowText) == null) {
          return _Options(error: '--now 需要 YYYY-MM-DD');
        }
      }
    } else if (arg == '--json') {
      json = true;
    } else if (arg == '--help' || arg == '-h') {
      return _Options(error: _usage);
    } else {
      return _Options(error: '未知参数: $arg');
    }
  }
  DateTime? now;
  if (nowText != null) {
    final parsed = DateTime.parse(nowText);
    now = DateTime(parsed.year, parsed.month, parsed.day);
  }
  return _Options(root: root, now: now, json: json);
}

String _skillHash(Directory skillDir) {
  final files = <({String relative, File file})>[];
  for (final entity in skillDir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final relative = entity.path
        .substring(skillDir.path.length + 1)
        .replaceAll('\\', '/');
    files.add((relative: relative, file: entity));
  }
  files.sort((a, b) => a.relative.compareTo(b.relative));
  final output = AccumulatorSink<Digest>();
  final input = sha256.startChunkedConversion(output);
  for (final item in files) {
    input.add(utf8.encode(item.relative));
    input.add(item.file.readAsBytesSync());
  }
  input.close();
  return output.events.single.toString();
}

/// Tiny sink so the checker only needs `package:crypto`'s sync API.
class AccumulatorSink<T> implements Sink<T> {
  final List<T> events = <T>[];

  @override
  void add(T event) => events.add(event);

  @override
  void close() {}
}

Future<int> runSkillsCheck(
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
  final root = Directory(
    options.root ?? workingDirectory ?? Directory.current.path,
  ).absolute;
  final rootPath = root.path;
  final errors = <String>[];
  final warnings = <String>[];
  final now = options.now ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  try {
    final skillsDir = Directory('$rootPath/.agents/skills');
    if (!skillsDir.existsSync()) {
      throw const FormatException('缺少 .agents/skills 目录');
    }
    final skillDirs =
        skillsDir.listSync(followLinks: false).whereType<Directory>().toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    final skillNames = skillDirs
        .map((dir) => dir.uri.pathSegments.where((s) => s.isNotEmpty).last)
        .toSet();

    // 入口符号链接必须指向共享技能目录。
    for (final tool in ['.claude/skills', '.gemini/skills']) {
      final link = Link('$rootPath/$tool');
      if (FileSystemEntity.typeSync(link.path, followLinks: false) !=
          FileSystemEntityType.link) {
        errors.add('缺少技能入口符号链接: $tool -> ../.agents/skills');
        continue;
      }
      final target = link.targetSync();
      if (target != '../.agents/skills') {
        errors.add('技能入口链接目标不符: $tool -> $target');
        continue;
      }
      try {
        final resolved = link.resolveSymbolicLinksSync();
        final expected = skillsDir.resolveSymbolicLinksSync();
        if (resolved != expected) {
          errors.add('技能入口链接未解析到 .agents/skills: $tool');
        }
      } on FileSystemException catch (error) {
        errors.add('技能入口链接无效: $tool (${error.message})');
      }
    }

    // 锁文件记录的上游技能必须存在且内容哈希一致。
    final lockFile = File('$rootPath/skills-lock.json');
    if (!lockFile.existsSync()) {
      throw const FormatException('缺少 skills-lock.json');
    }
    final Object? lockJson;
    try {
      lockJson = jsonDecode(lockFile.readAsStringSync());
    } on FormatException catch (error) {
      throw FormatException('skills-lock.json 不是有效 JSON: ${error.message}');
    }
    if (lockJson is! Map<String, dynamic> ||
        lockJson['skills'] is! Map<String, dynamic>) {
      throw const FormatException('skills-lock.json 缺少 skills 对象');
    }
    final locked = (lockJson['skills'] as Map<String, dynamic>)
        .cast<String, dynamic>();
    final accounted = <String>{};
    for (final entry in locked.entries) {
      final name = entry.key;
      final value = entry.value;
      if (value is! Map<String, dynamic>) {
        errors.add('锁文件条目 $name 必须是对象');
        continue;
      }
      final source = value['source'];
      final sourceType = value['sourceType'];
      final skillPath = value['skillPath'];
      final computedHash = value['computedHash'];
      if (source is! String ||
          source.isEmpty ||
          sourceType is! String ||
          sourceType.isEmpty ||
          skillPath is! String ||
          skillPath.isEmpty ||
          computedHash is! String ||
          computedHash.isEmpty) {
        errors.add('锁文件条目 $name 缺少来源、路径或 computedHash');
        continue;
      }
      final dir = Directory('$rootPath/.agents/skills/$name');
      if (!dir.existsSync()) {
        errors.add('锁文件引用了不存在的技能目录: $name');
        continue;
      }
      accounted.add(name);
      final actual = _skillHash(dir);
      if (actual != computedHash) {
        errors.add('技能内容与锁文件哈希不一致: $name');
      }
      // skillPath 记录上游仓库内的位置；本地入口统一是技能目录下的 SKILL.md。
      final skillFile = File('${dir.path}/SKILL.md');
      if (!skillFile.existsSync()) {
        errors.add('锁文件条目 $name 的本地入口 SKILL.md 不存在（上游路径 $skillPath）');
      }
    }

    // 本地维护技能单独登记，避免伪造上游来源。
    final localFile = File('$rootPath/tool/governance/skills-local.json');
    if (!localFile.existsSync()) {
      throw const FormatException('缺少 tool/governance/skills-local.json');
    }
    final Object? localJson;
    try {
      localJson = jsonDecode(localFile.readAsStringSync());
    } on FormatException catch (error) {
      throw FormatException('skills-local.json 不是有效 JSON: ${error.message}');
    }
    if (localJson is! Map<String, dynamic> ||
        localJson['skills'] is! Map<String, dynamic>) {
      throw const FormatException('skills-local.json 缺少 skills 对象');
    }
    final local = (localJson['skills'] as Map<String, dynamic>)
        .cast<String, dynamic>();
    final localReviewBy = localJson['reviewBy'];
    if (localReviewBy is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(localReviewBy) ||
        DateTime.tryParse(localReviewBy) == null) {
      errors.add('skills-local.json 缺少有效的整体 reviewBy 日期');
    } else {
      final reviewDate = DateTime.parse(localReviewBy);
      if (DateTime(
        reviewDate.year,
        reviewDate.month,
        reviewDate.day,
      ).isBefore(today)) {
        errors.add('本地技能复查已到期: $localReviewBy');
      }
    }
    for (final entry in local.entries) {
      final name = entry.key;
      final value = entry.value;
      if (value is! Map<String, dynamic>) {
        errors.add('本地技能条目 $name 必须是对象');
        continue;
      }
      final source = value['source'];
      final computedHash = value['computedHash'];
      final decision = value['decision'];
      final reason = value['reason'];
      final reviewBy = value['reviewBy'];
      if (source is! String ||
          source.isEmpty ||
          computedHash is! String ||
          computedHash.isEmpty ||
          decision is! String ||
          !const {'保留', '合并', '移除'}.contains(decision) ||
          reason is! String ||
          reason.isEmpty ||
          reviewBy is! String ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(reviewBy) ||
          DateTime.tryParse(reviewBy) == null) {
        errors.add('本地技能条目 $name 缺少来源、哈希、决定、理由或有效复查日期');
        continue;
      }
      final dir = Directory('$rootPath/.agents/skills/$name');
      if (!dir.existsSync()) {
        errors.add('本地清单引用了不存在的技能目录: $name');
        continue;
      }
      if (locked.containsKey(name)) {
        errors.add('技能 $name 同时出现在锁文件和本地清单中');
        continue;
      }
      accounted.add(name);
      final actual = _skillHash(dir);
      if (actual != computedHash) {
        errors.add('本地技能内容与清单哈希不一致: $name');
      }
      final reviewDate = DateTime.parse(reviewBy);
      if (DateTime(
        reviewDate.year,
        reviewDate.month,
        reviewDate.day,
      ).isBefore(today)) {
        errors.add('本地技能 $name 的复查已到期: $reviewBy');
      }
    }

    for (final name in skillNames) {
      if (!accounted.contains(name)) {
        errors.add('技能目录未在锁文件或本地清单中登记: $name');
      }
    }

    // 每个技能都要有入口文件和匹配的 frontmatter，相对引用要能解析。
    final linkPattern = RegExp(r'\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)');
    for (final dir in skillDirs) {
      final name = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final skillFile = File('${dir.path}/SKILL.md');
      if (!skillFile.existsSync()) {
        errors.add('技能缺少 SKILL.md: $name');
        continue;
      }
      final content = skillFile
          .readAsStringSync()
          .replaceFirst('\uFEFF', '')
          .replaceAll('\r\n', '\n');
      // 仅匹配文件开头的 frontmatter，正文里的分隔线或 horizontal rule 不算。
      final frontmatter = RegExp(
        r'^---\n([\s\S]*?)\n---(?:\n|$)',
      ).firstMatch(content);
      if (frontmatter == null) {
        errors.add('技能 SKILL.md 缺少 frontmatter: $name');
      } else {
        final block = frontmatter.group(1)!;
        final nameMatch = RegExp(
          r'^name:\s*(.+)$',
          multiLine: true,
        ).firstMatch(block);
        final descriptionMatch = RegExp(
          r'^description:\s*(.+)$',
          multiLine: true,
        ).firstMatch(block);
        if (nameMatch == null || nameMatch.group(1)!.trim() != name) {
          errors.add('技能 frontmatter 的 name 与目录不一致: $name');
        }
        if (descriptionMatch == null ||
            descriptionMatch.group(1)!.trim().isEmpty) {
          errors.add('技能缺少 description: $name');
        }
      }
      for (final match in linkPattern.allMatches(content)) {
        final raw = match.group(1)!;
        if (raw.startsWith('#') ||
            RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*:').hasMatch(raw)) {
          continue;
        }
        var relative = raw.split('#').first.split('?').first;
        if (relative.isEmpty) continue;
        try {
          relative = Uri.decodeFull(relative);
        } on ArgumentError {
          // Keep the raw path if it is not URI-escaped.
        }
        final targetPath = relative.startsWith('/')
            ? '$rootPath$relative'
            : '${dir.path}/$relative';
        if (FileSystemEntity.typeSync(targetPath) ==
            FileSystemEntityType.notFound) {
          errors.add('技能 $name 的相对引用不存在: $raw');
        }
      }
    }

    final summary = <String, Object?>{
      'ok': errors.isEmpty,
      'totalSkills': skillNames.length,
      'lockedSkills': locked.length,
      'localSkills': local.length,
      'errors': errors,
      'warnings': warnings,
      'reviewBy': localReviewBy,
    };
    if (options.json) {
      stdoutSink.writeln(jsonEncode(summary));
    } else if (errors.isEmpty) {
      stdoutSink.writeln(
        '技能清单检查通过：${skillNames.length} 个技能'
        '（锁文件 ${locked.length}，本地登记 ${local.length}，'
        '下次人工复查 ${localReviewBy ?? '未登记'}）',
      );
      for (final warning in warnings) {
        stdoutSink.writeln('提示: $warning');
      }
    } else {
      for (final error in errors) {
        stdoutSink.writeln('错误: $error');
      }
    }
    return errors.isEmpty ? 0 : 1;
  } on FormatException catch (error) {
    stderrSink.writeln('技能清单检查失败: ${error.message}');
    return 2;
  } on FileSystemException catch (error) {
    stderrSink.writeln('技能清单检查失败: 无法读取文件 (${error.message})');
    return 2;
  }
}
