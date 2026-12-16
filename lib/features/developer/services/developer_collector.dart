import 'dart:convert';

import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_redactor.dart';
import 'package:ios_club_app/features/developer/services/developer_reveal_vault.dart';

/// 快照采集器：按来源隔离异常、集中脱敏、校验上下文并丢弃乱序/过期结果。
class DeveloperCollector {
  DeveloperCollector({
    required List<DeveloperDataSource> sources,
    DeveloperRedactor? redactor,
    DeveloperRevealVault? revealVault,
    DateTime Function()? now,
    bool Function()? isEnabled,
  }) : sources = List<DeveloperDataSource>.unmodifiable(sources),
       _redactor = redactor ?? DeveloperRedactor(),
       _revealVault = revealVault,
       _now = now ?? DateTime.now,
       _isEnabled = isEnabled ?? _defaultEnabled;

  final List<DeveloperDataSource> sources;
  final DeveloperRedactor _redactor;
  final DeveloperRevealVault? _revealVault;
  final DateTime Function() _now;
  final bool Function() _isEnabled;

  int _sequence = 0;

  int get sequence => _sequence;

  static bool _defaultEnabled() => true;

  /// 使所有在途采集结果失效（关闭模式、上下文变化时调用）。
  void invalidateInFlight() {
    _sequence++;
  }

  Future<DeveloperCollectionOutcome> collect() async {
    final context = DeveloperCollectionContext.capture();
    final seq = ++_sequence;
    final startedAt = _now();
    final results = <DeveloperSourceResult>[];
    final pendingReveals = <String, Map<String, Object?>>{};

    for (final source in sources) {
      final sourceCollectedAt = _now();
      DeveloperSourceResult result;
      try {
        final raw = await source.collect(context);
        result = _sanitizeSource(
          source.descriptor,
          raw,
          sourceCollectedAt,
          pendingReveals,
        );
      } catch (error) {
        result = DeveloperSourceResult(
          descriptor: source.descriptor,
          status: DeveloperReadStatus.failed,
          collectedAt: sourceCollectedAt,
          message: _redactor.redactError(error),
        );
      }

      if (seq != _sequence || !context.isCurrent || !_isEnabled()) {
        return const DeveloperCollectionOutcome.discarded();
      }
      results.add(result);
    }

    if (seq != _sequence || !context.isCurrent || !_isEnabled()) {
      return const DeveloperCollectionOutcome.discarded();
    }

    final snapshot = DeveloperSnapshot(
      schemaVersion: DeveloperSnapshot.currentSchemaVersion,
      contextKey: context.contextKey,
      collectedAt: startedAt,
      sessionEpoch: context.epoch,
      schoolKey: context.schoolKey,
      loginMode: context.loginMode,
      sources: results,
    );

    final vault = _revealVault;
    if (vault != null) {
      vault.clear();
      pendingReveals.forEach((entryKey, values) {
        final separator = entryKey.indexOf('::');
        if (separator <= 0) return;
        final sourceId = entryKey.substring(0, separator);
        final entryId = entryKey.substring(separator + 2);
        vault.replaceEntry(sourceId, entryId, values);
      });
    }

    return DeveloperCollectionOutcome(snapshot: snapshot, discarded: false);
  }

  DeveloperSourceResult _sanitizeSource(
    DeveloperSourceDescriptor descriptor,
    DeveloperRawSourceResult raw,
    DateTime collectedAt,
    Map<String, Map<String, Object?>> pendingReveals,
  ) {
    final rawEntries = raw.entries;
    final limit = DeveloperCollectionLimits.maxEntriesPerSource;
    final limited = rawEntries.length > limit;
    final taken = limited ? rawEntries.take(limit) : rawEntries;

    final entries = <DeveloperDataEntry>[];
    for (final rawEntry in taken) {
      entries.add(
        _sanitizeEntry(descriptor, rawEntry, collectedAt, pendingReveals),
      );
    }

    var truncated = raw.truncated || limited;
    var originalCount = raw.originalCount;
    if (limited) {
      final previous = originalCount ?? 0;
      originalCount = previous > rawEntries.length
          ? previous
          : rawEntries.length;
    }
    for (final entry in entries) {
      if (entry.truncated) truncated = true;
      final entryOriginal = entry.originalCount;
      if (entryOriginal != null) {
        final previous = originalCount;
        if (previous == null || entryOriginal > previous) {
          originalCount = entryOriginal;
        }
      }
    }

    return DeveloperSourceResult(
      descriptor: descriptor,
      status: raw.status,
      entries: entries,
      collectedAt: collectedAt,
      message: raw.message == null ? null : _sanitizeMessage(raw.message!),
      updatedAt: raw.updatedAt,
      truncated: truncated,
      originalCount: originalCount,
      originalSize: raw.originalSize,
    );
  }

  DeveloperDataEntry _sanitizeEntry(
    DeveloperSourceDescriptor descriptor,
    DeveloperRawEntry raw,
    DateTime collectedAt,
    Map<String, Map<String, Object?>> pendingReveals,
  ) {
    try {
      final redaction = _redactor.redactEntry(
        rawValue: raw.rawValue,
        sensitivity: raw.sensitivity,
        rootKey: raw.key,
        allowUnknownFields: raw.allowUnknownFields,
        credentialKey: raw.credentialKey,
      );

      final meta = _sanitizeMeta(raw.meta);

      if (redaction.revealValues.isNotEmpty) {
        pendingReveals[DeveloperRevealVault.entryKey(descriptor.id, raw.id)] =
            redaction.revealValues;
      }

      var sizeBytes = 0;
      try {
        sizeBytes = utf8.encode(jsonEncode(redaction.value)).length;
      } catch (_) {
        sizeBytes = 0;
      }

      final originalCount = _maxNullable(
        raw.originalCount,
        redaction.originalCount,
      );
      final originalSize = _maxNullable(
        raw.originalSize,
        redaction.originalSize,
      );

      return DeveloperDataEntry(
        id: raw.id,
        sourceId: descriptor.id,
        name: _safeLabel(raw.name),
        key: raw.key == null ? null : _safeLabel(raw.key!),
        type: raw.type,
        value: redaction.value,
        status: raw.status,
        sensitivity: raw.sensitivity,
        collectedAt: collectedAt,
        updatedAt: raw.updatedAt,
        errorMessage: raw.errorMessage == null
            ? null
            : _sanitizeMessage(raw.errorMessage!),
        truncated: raw.truncated || redaction.truncated,
        originalSize: originalSize,
        originalCount: originalCount,
        sizeBytes: sizeBytes,
        revealablePaths: List<String>.unmodifiable(redaction.revealablePaths),
        credentialKey: raw.credentialKey,
        meta: meta,
      );
    } catch (error) {
      return DeveloperDataEntry(
        id: raw.id,
        sourceId: descriptor.id,
        name: _safeLabel(raw.name),
        key: raw.key == null ? null : _safeLabel(raw.key!),
        type: raw.type,
        value: null,
        status: DeveloperReadStatus.failed,
        sensitivity: DeveloperSensitivity.public,
        collectedAt: collectedAt,
        errorMessage: _redactor.redactError(error),
        meta: _sanitizeMeta(raw.meta),
      );
    }
  }

  String _safeLabel(String value) {
    try {
      return _redactor.redactText(value);
    } catch (_) {
      return DeveloperRedactor.hiddenMask;
    }
  }

  Map<String, Object?> _sanitizeMeta(Map<String, Object?> rawMeta) {
    if (rawMeta.isEmpty) return const <String, Object?>{};
    try {
      final sanitized = _redactor.redactEntry(
        rawValue: rawMeta,
        allowUnknownFields: true,
      );
      final value = sanitized.value;
      if (value is Map) {
        return Map<String, Object?>.unmodifiable(
          value.map((key, item) => MapEntry(key.toString(), item)),
        );
      }
    } catch (_) {
      // 脱敏失败时清空元数据，避免原始异常分支泄漏。
    }
    return const <String, Object?>{};
  }

  String _sanitizeMessage(String message) {
    final redacted = _redactor.redactText(message);
    if (redacted.length <= 500) return redacted;
    return '${redacted.substring(0, 500)}…';
  }

  int? _maxNullable(int? a, int? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a > b ? a : b;
  }
}
