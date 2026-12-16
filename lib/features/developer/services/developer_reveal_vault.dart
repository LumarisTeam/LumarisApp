import 'dart:convert';

import 'package:ios_club_app/features/developer/services/developer_serializer.dart';

/// 内存中的个人字段原文保险库，仅用于详情页单项临时查看。
///
/// 不参与快照序列化、搜索、复制或导出；退出详情、进入后台、上下文变化或关闭
/// 开发者模式时整体清空。
class DeveloperRevealVault {
  DeveloperRevealVault({DeveloperSerializer? serializer})
    : _serializer = serializer ?? DeveloperSerializer();

  final DeveloperSerializer _serializer;
  final Map<String, Map<String, Object?>> _store =
      <String, Map<String, Object?>>{};

  static String entryKey(String sourceId, String entryId) =>
      '$sourceId::$entryId';

  void replaceEntry(
    String sourceId,
    String entryId,
    Map<String, Object?>? values,
  ) {
    final key = entryKey(sourceId, entryId);
    if (values == null || values.isEmpty) {
      _store.remove(key);
      return;
    }
    _store[key] = Map<String, Object?>.unmodifiable(values);
  }

  bool hasReveal(String sourceId, String entryId, String pointer) {
    return _store[entryKey(sourceId, entryId)]?.containsKey(pointer) ?? false;
  }

  Set<String> pointersFor(String sourceId, String entryId) {
    return _store[entryKey(sourceId, entryId)]?.keys.toSet() ?? <String>{};
  }

  /// 返回格式化后的原文文本；值不存在时返回 null。
  String? revealText(String sourceId, String entryId, String pointer) {
    final values = _store[entryKey(sourceId, entryId)];
    if (values == null || !values.containsKey(pointer)) return null;
    final raw = values[pointer];
    if (raw is String) return raw;
    final serialized = _serializer.serialize(raw).value;
    if (serialized is String) return serialized;
    try {
      return const JsonEncoder.withIndent('  ').convert(serialized);
    } catch (_) {
      return null;
    }
  }

  void clearEntry(String sourceId, String entryId) {
    _store.remove(entryKey(sourceId, entryId));
  }

  void clear() {
    _store.clear();
  }

  bool get isEmpty => _store.isEmpty;
}
