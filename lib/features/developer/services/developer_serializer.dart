import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:ios_club_app/features/developer/models/developer_models.dart';

/// 显式序列化结果，附带截断信息。
class DeveloperSerializedValue {
  const DeveloperSerializedValue({
    required this.value,
    this.truncated = false,
    this.originalCount,
  });

  final Object? value;
  final bool truncated;
  final int? originalCount;
}

/// 显式类型序列化器。
///
/// 仅处理已知类型：null/bool/num/String 原样；DateTime -> ISO8601；Enum -> name；
/// Color -> `#AARRGGBB`；Duration -> 毫秒字符串；二进制 -> 元数据；
/// Map 非字符串键 -> 键类型/键/值条目数组；集合 -> 列表（超限截断）。
/// 未知对象返回固定占位符，不调用 `toString()` 或反射。
class DeveloperSerializer {
  DeveloperSerializer({
    this.maxDepth = DeveloperCollectionLimits.maxDepth,
    this.maxCollectionItems = DeveloperCollectionLimits.maxCollectionItems,
    this.maxMapEntries = DeveloperCollectionLimits.maxMapEntries,
  });

  final int maxDepth;
  final int maxCollectionItems;
  final int maxMapEntries;

  static const String unsupportedMarker = '[unsupported]';
  static const String maxDepthMarker = '[max depth]';

  DeveloperSerializedValue serialize(Object? value) {
    final state = _SerializeState();
    final serialized = _serialize(value, 0, state);
    return DeveloperSerializedValue(
      value: serialized,
      truncated: state.truncated,
      originalCount: state.originalCount,
    );
  }

  Object? _serialize(Object? value, int depth, _SerializeState state) {
    if (depth > maxDepth) {
      state.markTruncated();
      return maxDepthMarker;
    }
    if (value == null || value is bool || value is num || value is String) {
      if (value is double && !value.isFinite) {
        return value.toString();
      }
      return value;
    }
    if (value is DateTime) {
      return value.toIso8601String();
    }
    if (value is Duration) {
      return 'Duration(${value.inMilliseconds}ms)';
    }
    if (value is Color) {
      return '#${value.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
    }
    if (value is Enum) {
      return value.name;
    }
    if (value is Uri) {
      return value.toString();
    }
    if (value is ByteData) {
      return <String, Object?>{
        'type': 'binary',
        'byteLength': value.lengthInBytes,
      };
    }
    if (value is TypedData) {
      return <String, Object?>{
        'type': 'binary',
        'byteLength': value.lengthInBytes,
      };
    }
    if (value is Map) {
      return _serializeMap(value, depth, state);
    }
    if (value is Iterable) {
      return _serializeIterable(value, depth, state);
    }
    return unsupportedMarker;
  }

  Object? _serializeMap(
    Map<dynamic, dynamic> map,
    int depth,
    _SerializeState state,
  ) {
    final entries = map.entries.toList(growable: false);
    final allStringKeys = entries.every((entry) => entry.key is String);
    final limited = entries.length > maxMapEntries;
    final taken = limited ? entries.take(maxMapEntries) : entries;
    if (limited) {
      state.markTruncated(originalCount: entries.length);
    }

    if (allStringKeys) {
      final result = <String, Object?>{};
      for (final entry in taken) {
        final key = entry.key as String;
        result[key] = _serialize(entry.value, depth + 1, state);
      }
      return result;
    }

    final keyed = taken
        .map((entry) {
          return <String, Object?>{
            'keyType': _keyType(entry.key),
            'key': _serialize(entry.key, depth + 1, state),
            'value': _serialize(entry.value, depth + 1, state),
          };
        })
        .toList(growable: false);
    keyed.sort((a, b) {
      final left = '${a['keyType']}|${a['key']}';
      final right = '${b['keyType']}|${b['key']}';
      return left.compareTo(right);
    });
    return keyed;
  }

  List<Object?> _serializeIterable(
    Iterable<dynamic> iterable,
    int depth,
    _SerializeState state,
  ) {
    final items = iterable.toList(growable: false);
    final limited = items.length > maxCollectionItems;
    final taken = limited ? items.take(maxCollectionItems) : items;
    if (limited) {
      state.markTruncated(originalCount: items.length);
    }
    return taken
        .map((item) => _serialize(item, depth + 1, state))
        .toList(growable: false);
  }

  String _keyType(Object? key) {
    if (key == null) return 'null';
    if (key is String) return 'string';
    if (key is int) return 'int';
    if (key is double) return 'double';
    if (key is bool) return 'bool';
    if (key is Enum) return 'enum';
    return 'other';
  }
}

class _SerializeState {
  bool truncated = false;
  int? originalCount;

  void markTruncated({int? originalCount}) {
    truncated = true;
    if (originalCount != null) {
      final previous = this.originalCount;
      if (previous == null || originalCount > previous) {
        this.originalCount = originalCount;
      }
    }
  }
}
