import 'dart:convert';

/// Error raised for configuration, parse or Git base problems. These are
/// reported explicitly and make the scan fail instead of reporting zero hits.
class GovernanceError implements Exception {
  GovernanceError(this.message);

  final String message;

  @override
  String toString() => message;
}

class RulePolicy {
  const RulePolicy({
    required this.id,
    required this.blocking,
    required this.kind,
    required this.suggestion,
  });

  final String id;
  final bool blocking;

  /// `violation` counts toward blocking decisions; `review` is a manual
  /// follow-up hint that is never blocking.
  final String kind;
  final String suggestion;

  bool get isViolation => kind == 'violation';

  Map<String, Object?> toJson() => <String, Object?>{
    'blocking': blocking,
    'kind': kind,
    'suggestion': suggestion,
  };
}

class GovernancePolicy {
  const GovernancePolicy(this.rules);

  final Map<String, RulePolicy> rules;

  static GovernancePolicy parse(String content) {
    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } on FormatException catch (error) {
      throw GovernanceError('规则配置不是有效 JSON: ${error.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw GovernanceError('规则配置根节点必须是对象');
    }
    final rulesJson = decoded['rules'];
    if (rulesJson is! Map<String, dynamic>) {
      throw GovernanceError('规则配置缺少 rules 对象');
    }
    final rules = <String, RulePolicy>{};
    for (final entry in rulesJson.entries) {
      final value = entry.value;
      if (value is! Map<String, dynamic>) {
        throw GovernanceError('规则 ${entry.key} 配置必须是对象');
      }
      final blocking = value['blocking'];
      final kind = value['kind'];
      final suggestion = value['suggestion'];
      if (blocking is! bool ||
          kind is! String ||
          (kind != 'violation' && kind != 'review') ||
          suggestion is! String ||
          suggestion.trim().isEmpty) {
        throw GovernanceError(
          '规则 ${entry.key} 需要 blocking(bool)、kind(violation|review)、suggestion',
        );
      }
      rules[entry.key] = RulePolicy(
        id: entry.key,
        blocking: blocking,
        kind: kind,
        suggestion: suggestion,
      );
    }
    return GovernancePolicy(rules);
  }
}

class GovernanceException {
  const GovernanceException({
    required this.rule,
    required this.file,
    required this.declaration,
    required this.fingerprint,
    required this.count,
    required this.reason,
    required this.owner,
    required this.reviewBy,
  });

  final String rule;
  final String file;
  final String declaration;
  final String fingerprint;
  final int count;
  final String reason;
  final String owner;

  /// Local calendar date `YYYY-MM-DD`, inclusive.
  final String reviewBy;

  DateTime get reviewByDate => DateTime.parse(reviewBy);

  String get key => '$rule|$file|$declaration|$fingerprint';

  Map<String, Object?> toJson() => <String, Object?>{
    'rule': rule,
    'file': file,
    'declaration': declaration,
    'fingerprint': fingerprint,
    'count': count,
    'reason': reason,
    'owner': owner,
    'reviewBy': reviewBy,
  };
}

class ExceptionFile {
  const ExceptionFile(this.items);

  final List<GovernanceException> items;

  static ExceptionFile parse(String content) {
    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } on FormatException catch (error) {
      throw GovernanceError('例外配置不是有效 JSON: ${error.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw GovernanceError('例外配置根节点必须是对象');
    }
    final list = decoded['exceptions'];
    if (list is! List) {
      throw GovernanceError('例外配置缺少 exceptions 数组');
    }
    final items = <GovernanceException>[];
    final seen = <String>{};
    final datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    for (var i = 0; i < list.length; i++) {
      final raw = list[i];
      if (raw is! Map<String, dynamic>) {
        throw GovernanceError('例外 #${i + 1} 必须是对象');
      }
      String requiredString(String field) {
        final value = raw[field];
        if (value is! String || value.trim().isEmpty) {
          throw GovernanceError('例外 #${i + 1} 缺少 $field');
        }
        return value.trim();
      }

      final rule = requiredString('rule');
      final file = requiredString('file');
      final declaration = requiredString('declaration');
      final fingerprint = requiredString('fingerprint');
      final reason = requiredString('reason');
      final owner = requiredString('owner');
      final reviewBy = requiredString('reviewBy');
      final countRaw = raw['count'] ?? 1;
      if (countRaw is! int || countRaw < 1) {
        throw GovernanceError('例外 #${i + 1} 的 count 必须是正整数');
      }
      if (!datePattern.hasMatch(reviewBy) ||
          DateTime.tryParse(reviewBy) == null) {
        throw GovernanceError('例外 #${i + 1} 的 reviewBy 必须是 YYYY-MM-DD');
      }
      if (file.startsWith('/') ||
          file.endsWith('/') ||
          file.contains('*') ||
          file.contains('?') ||
          file.contains('[') ||
          file.contains(']') ||
          file.contains('..')) {
        throw GovernanceError('例外 #${i + 1} 必须指向具体文件，禁止通配或整目录豁免');
      }
      final item = GovernanceException(
        rule: rule,
        file: file,
        declaration: declaration,
        fingerprint: fingerprint,
        count: countRaw,
        reason: reason,
        owner: owner,
        reviewBy: reviewBy,
      );
      if (!seen.add(item.key)) {
        throw GovernanceError('例外配置存在重复条目: ${item.key}');
      }
      items.add(item);
    }
    return ExceptionFile(items);
  }
}

class GovernanceFinding {
  const GovernanceFinding({
    required this.rule,
    required this.file,
    required this.line,
    required this.column,
    required this.declaration,
    required this.fingerprint,
  });

  final String rule;
  final String file;
  final int line;
  final int column;
  final String declaration;
  final String fingerprint;

  String get key => '$rule|$file|$declaration|$fingerprint';

  Map<String, Object?> toJson({
    required RulePolicy policy,
    required String status,
  }) => <String, Object?>{
    'rule': rule,
    'kind': policy.kind,
    'blocking': policy.blocking,
    'file': file,
    'line': line,
    'column': column,
    'declaration': declaration,
    'fingerprint': fingerprint,
    'status': status,
    'suggestion': policy.suggestion,
  };
}
