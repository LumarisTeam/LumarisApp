import 'dart:convert';

/// Thrown when an LCOV report is missing content or is structurally invalid.
class CoverageFormatException implements Exception {
  CoverageFormatException(this.message, {this.lineNumber});

  final String message;
  final int? lineNumber;

  @override
  String toString() {
    if (lineNumber == null) return '覆盖率报告格式错误: $message';
    return '覆盖率报告格式错误（第 $lineNumber 行）: $message';
  }
}

/// Line coverage totals after merging duplicate file/line records.
class CoverageSummary {
  const CoverageSummary({required this.coveredLines, required this.totalLines});

  final int coveredLines;
  final int totalLines;

  int get uncoveredLines => totalLines - coveredLines;

  /// Unrounded ratio in `[0, 1]`. An empty report is rejected before this is
  /// used, but keeps 0 for defensive callers.
  double get ratio => totalLines == 0 ? 0 : coveredLines / totalLines;

  /// Rounded percentage for display only. Comparisons must use [ratio].
  String get displayPercent => (ratio * 100).toStringAsFixed(2);
}

/// Parsed and merged LCOV line coverage.
class CoverageReport {
  CoverageReport({
    required this.files,
    required this.summary,
    required this.recordCount,
  });

  /// Normalized source path -> line number -> covered.
  final Map<String, Map<int, bool>> files;
  final CoverageSummary summary;

  /// Number of `SF`/`end_of_record` blocks, including merged duplicates.
  final int recordCount;

  int get fileCount => files.length;
}

const _recordMetadataPrefixes = <String>[
  'FN:',
  'FNDA:',
  'FNF:',
  'FNH:',
  'BRDA:',
  'BRF:',
  'BRH:',
  'LF:',
  'LH:',
];

/// Parses LCOV line data and merges duplicate records by source file and line.
///
/// Any hit on a duplicated line marks the line covered. Standard non-line
/// records (functions and branches) are accepted but ignored. Unknown or
/// malformed records fail instead of being silently skipped.
CoverageReport parseLcov(String content, {String? rootDirectory}) {
  final root = rootDirectory == null
      ? null
      : _normalizeAbsolute(rootDirectory.replaceAll(r'\', '/'));

  final files = <String, Map<int, bool>>{};
  var recordCount = 0;

  String? currentPath;
  int? recordStartLine;
  Map<int, bool>? currentLines;

  final raw = content.startsWith('\uFEFF') ? content.substring(1) : content;
  final lines = const LineSplitter().convert(raw);

  Never fail(String message, int lineNumber) {
    throw CoverageFormatException(message, lineNumber: lineNumber);
  }

  void finishRecord(int lineNumber) {
    if (currentPath == null || currentLines == null) {
      fail('出现 end_of_record 但当前没有 SF 记录', lineNumber);
    }
    // A file with no executable lines contributes nothing; if the whole
    // report has no countable lines it is rejected at the end.
    final merged = files.putIfAbsent(currentPath!, () => <int, bool>{});
    for (final entry in currentLines!.entries) {
      merged[entry.key] = (merged[entry.key] ?? false) || entry.value;
    }
    recordCount++;
    currentPath = null;
    recordStartLine = null;
    currentLines = null;
  }

  for (var index = 0; index < lines.length; index++) {
    final lineNumber = index + 1;
    final line = lines[index].trim();
    if (line.isEmpty) continue;

    if (line.startsWith('TN:')) {
      if (currentPath != null) {
        fail('TN 记录不能出现在 SF 与 end_of_record 之间', lineNumber);
      }
      continue;
    }

    if (line.startsWith('SF:')) {
      if (currentPath != null) {
        fail('上一条 SF 记录缺少 end_of_record', lineNumber);
      }
      final rawPath = line.substring(3).trim();
      if (rawPath.isEmpty) fail('SF 缺少源文件路径', lineNumber);
      currentPath = _normalizeSourcePath(rawPath, root);
      currentLines = <int, bool>{};
      recordStartLine = lineNumber;
      continue;
    }

    if (line == 'end_of_record') {
      finishRecord(lineNumber);
      continue;
    }

    if (currentPath == null) {
      fail('记录出现在 SF 之前', lineNumber);
    }

    if (line.startsWith('DA:')) {
      final parts = line.substring(3).split(',');
      if (parts.length != 2 && parts.length != 3) {
        fail('DA 需要“行号,命中次数[,校验和]”', lineNumber);
      }
      final lineNo = int.tryParse(parts[0].trim());
      final hits = int.tryParse(parts[1].trim());
      if (lineNo == null || lineNo <= 0) {
        fail('DA 行号必须是正整数', lineNumber);
      }
      if (hits == null || hits < 0) {
        fail('DA 命中次数必须是非负整数', lineNumber);
      }
      if (parts.length == 3 && parts[2].trim().isEmpty) {
        fail('DA 校验和为空', lineNumber);
      }
      final current = currentLines!;
      current[lineNo] = (current[lineNo] ?? false) || hits > 0;
      continue;
    }

    if (_recordMetadataPrefixes.any(line.startsWith)) {
      final colon = line.indexOf(':');
      final value = line.substring(colon + 1).trim();
      if (value.isEmpty) {
        fail('${line.substring(0, colon)} 缺少数值', lineNumber);
      }
      // LF/LH/FNF/FNH/BRF/BRH are non-negative counts; function/branch detail
      // records only require the prefix (their payload formats vary).
      if (const [
        'FNF',
        'FNH',
        'BRF',
        'BRH',
        'LF',
        'LH',
      ].contains(line.substring(0, colon))) {
        final parsed = int.tryParse(value);
        if (parsed == null || parsed < 0) {
          fail('${line.substring(0, colon)} 必须是非负整数', lineNumber);
        }
      }
      continue;
    }

    fail('无法识别的记录', lineNumber);
  }

  if (currentPath != null) {
    fail('文件结束时仍有 SF 记录缺少 end_of_record（始于第 $recordStartLine 行）', lines.length);
  }

  final summaries = <String, Map<int, bool>>{};
  var covered = 0;
  var total = 0;
  for (final file in files.entries) {
    if (file.value.isEmpty) continue;
    summaries[file.key] = file.value;
    total += file.value.length;
    covered += file.value.values.where((hit) => hit).length;
  }

  if (total == 0) {
    throw CoverageFormatException('报告中没有任何可统计的代码行');
  }

  return CoverageReport(
    files: summaries,
    summary: CoverageSummary(coveredLines: covered, totalLines: total),
    recordCount: recordCount,
  );
}

/// Threshold evaluation, kept separate from report validation.
class ThresholdResult {
  const ThresholdResult({
    required this.enforced,
    required this.thresholdPercent,
    required this.summary,
  });

  final bool enforced;
  final double thresholdPercent;
  final CoverageSummary summary;

  bool get meetsThreshold =>
      summary.totalLines > 0 && summary.ratio * 100 >= thresholdPercent - 1e-12;

  double get gapPercentagePoints {
    final gap = thresholdPercent - summary.ratio * 100;
    return gap > 0 ? gap : 0;
  }

  /// Minimum number of additional covered lines needed to meet the threshold.
  int get missingLines {
    if (meetsThreshold) return 0;
    var required = (thresholdPercent * summary.totalLines / 100 - 1e-12).ceil();
    if (required < 1) required = 1;
    final missing = required - summary.coveredLines;
    return missing > 0 ? missing : 0;
  }

  String get displayThreshold =>
      thresholdPercent == thresholdPercent.roundToDouble()
      ? '${thresholdPercent.toStringAsFixed(0)}%'
      : '${thresholdPercent.toStringAsFixed(2)}%';

  bool get passed => !enforced || meetsThreshold;
}

String _normalizeAbsolute(String path) {
  final segments = <String>[];
  for (final segment in path.split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (segments.isNotEmpty) segments.removeLast();
    } else {
      segments.add(segment);
    }
  }
  return '/${segments.join('/')}';
}

String _normalizeSourcePath(String rawPath, String? root) {
  var path = rawPath.replaceAll(r'\', '/');
  if (path.startsWith('/')) {
    final absolute = _normalizeAbsolute(path);
    if (root != null) {
      final rootAbsolute = _normalizeAbsolute(root);
      if (absolute == rootAbsolute) return '';
      if (absolute.startsWith('$rootAbsolute/')) {
        return absolute.substring(rootAbsolute.length + 1);
      }
    }
    return absolute;
  }
  while (path.startsWith('./')) {
    path = path.substring(2);
  }
  final parts = <String>[];
  for (final segment in path.split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..' && parts.isNotEmpty && parts.last != '..') {
      parts.removeLast();
    } else {
      parts.add(segment);
    }
  }
  final normalized = parts.join('/');
  if (normalized.isEmpty) {
    throw CoverageFormatException('SF 路径规范化后为空: $rawPath');
  }
  return normalized;
}
