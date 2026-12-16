import 'dart:convert';

import 'package:ios_club_app/features/developer/models/developer_models.dart';

/// 搜索结果项（仅基于已采集的脱敏快照）。
class DeveloperSearchHit {
  const DeveloperSearchHit({
    required this.source,
    required this.entry,
    required this.matchedField,
  });

  final DeveloperSourceResult source;
  final DeveloperDataEntry entry;
  final String matchedField;
}

class _EntrySearchFields {
  const _EntrySearchFields({
    required this.name,
    required this.key,
    required this.value,
  });

  final String name;
  final String key;
  final String value;
}

class _SnapshotSearchCache {
  final Map<DeveloperDataEntry, _EntrySearchFields> entries =
      Map<DeveloperDataEntry, _EntrySearchFields>.identity();
}

/// 在已采集快照中搜索条目名称、键名与脱敏值；支持分区/来源过滤。
///
/// 按快照对象身份惰性缓存小写化后的可搜索文本，避免每次输入重复遍历和
/// `jsonEncode`。缓存通过 `Expando` 依附快照生命周期，不额外持有快照或
/// 敏感原文引用。
class DeveloperSearchService {
  const DeveloperSearchService();

  static final Expando<_SnapshotSearchCache> _cache =
      Expando<_SnapshotSearchCache>('developerSearchCache');

  List<DeveloperSearchHit> search(
    DeveloperSnapshot? snapshot, {
    String query = '',
    DeveloperSection? section,
    String? sourceId,
  }) {
    if (snapshot == null) return const <DeveloperSearchHit>[];
    final needle = query.trim().toLowerCase();
    final hits = <DeveloperSearchHit>[];
    final cache = _cache[snapshot] ??= _SnapshotSearchCache();

    for (final source in snapshot.sources) {
      if (section != null && source.descriptor.section != section) continue;
      if (sourceId != null && source.descriptor.id != sourceId) continue;
      for (final entry in source.entries) {
        if (needle.isEmpty) {
          hits.add(
            DeveloperSearchHit(
              source: source,
              entry: entry,
              matchedField: 'all',
            ),
          );
          continue;
        }
        final fields = cache.entries.putIfAbsent(
          entry,
          () => _EntrySearchFields(
            name: entry.name.toLowerCase(),
            key: (entry.key ?? '').toLowerCase(),
            value: _searchableValue(entry.value).toLowerCase(),
          ),
        );
        if (fields.name.contains(needle)) {
          hits.add(
            DeveloperSearchHit(
              source: source,
              entry: entry,
              matchedField: 'name',
            ),
          );
          continue;
        }
        if (fields.key.contains(needle)) {
          hits.add(
            DeveloperSearchHit(
              source: source,
              entry: entry,
              matchedField: 'key',
            ),
          );
          continue;
        }
        if (fields.value.contains(needle)) {
          hits.add(
            DeveloperSearchHit(
              source: source,
              entry: entry,
              matchedField: 'value',
            ),
          );
        }
      }
    }
    return hits;
  }

  String _searchableValue(Object? value) {
    try {
      return jsonEncode(value);
    } catch (_) {
      return '';
    }
  }
}
