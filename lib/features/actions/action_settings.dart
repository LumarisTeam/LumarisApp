import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/prefs_service.dart';
import '../../core/utils/app_logger.dart';
import '../../state/prefs_keys.dart';
import '../../state/school_store.dart';
import '../../state/user_store.dart';
import 'app_action.dart';

final actionSettingsProvider =
    NotifierProvider<ActionSettingsStore, ActionSettings>(
      ActionSettingsStore.new,
    );

class ActionSettings {
  const ActionSettings(this.school, this.account, this._data);

  final String school;
  final String? account;
  final Map<String, dynamic> _data;

  bool get external => _data['external'] != false;
  List<String> get menu =>
      _list('menu', const ['payment.qrcode', 'schedule', 'bus', 'map']);
  List<String> get slots =>
      _list('slots', const ['payment.qrcode', '', '', '']);

  List<String> _list(String key, List<String> fallback) {
    final value = _data[key];
    if (value is! List ||
        value.length > 4 ||
        (key == 'slots' && value.length != 4) ||
        value.any((item) => item is! String)) {
      return fallback;
    }
    return value.cast<String>();
  }

  String _permission(AppAction action) => switch (action.access) {
    ActionAccess.sensitive => jsonEncode([school, account, action.id]),
    ActionAccess.schoolTool => jsonEncode([
      school,
      action.id,
      action.target.toString(),
    ]),
    _ => action.id,
  };

  bool granted(AppAction action) {
    if (action.access == ActionAccess.internal ||
        (action.access == ActionAccess.sensitive && (account ?? '').isEmpty)) {
      return false;
    }
    final value = _data['allow:${_permission(action)}'];
    return value is bool ? value : action.access == ActionAccess.ordinary;
  }

  bool allows(AppAction action) => external && granted(action);

  bool inBrowser(AppAction action) {
    if (action.target == null) return false;
    final value = _data['browser:${_permission(action)}'];
    return value is bool ? value : action.preferBrowser;
  }

  ActionSettings browser(AppAction action, bool enabled) =>
      changed('browser:${_permission(action)}', enabled);

  String? iconChoice(AppAction action) {
    final value = _data['icon:${action.id}'];
    return value is String && value.isNotEmpty ? value : null;
  }

  String glyph(AppAction action) {
    final choice = iconChoice(action);
    if (choice == null && action.emoji != null) return action.emoji!;
    if (choice != null && choice.characters.length == 1) return choice;
    final icon =
        builtInActions.where((item) => item.id == choice).firstOrNull?.icon ??
        action.icon;
    return 'icon:${icon.codePoint}';
  }

  Widget iconWidget(AppAction action, {double size = 20, Color? color}) {
    final value = glyph(action);
    if (!value.startsWith('icon:')) {
      return SizedBox.square(
        dimension: size,
        child: FittedBox(child: Text(value)),
      );
    }
    final choice = iconChoice(action);
    final icon =
        builtInActions.where((item) => item.id == choice).firstOrNull?.icon ??
        action.icon;
    return Icon(icon, size: size, color: color);
  }

  bool hasSavedSize(AppAction action) => _data.containsKey('size:${action.id}');

  ActionSize size(AppAction action) =>
      action.sizes
          .where((size) => size.name == _data['size:${action.id}'])
          .firstOrNull ??
      action.recommended;

  ActionSettings changed(String key, Object value) =>
      ActionSettings(school, account, {..._data, key: value});
  ActionSettings authorize(AppAction action, bool enabled) =>
      changed('allow:${_permission(action)}', enabled);
}

class ActionSettingsStore extends Notifier<ActionSettings> {
  @override
  ActionSettings build() {
    final school =
        ref.watch(
          schoolStoreProvider.select(
            (state) => state.school?.code.toUpperCase(),
          ),
        ) ??
        '';
    final account = ref.watch(
      userStoreProvider.select(
        (state) => state.isLogin ? state.userData?.studentId : null,
      ),
    );
    try {
      final data = PrefsService.instance.getString(PrefsKeys.appActions);
      return ActionSettings(
        school,
        account,
        data == null ? {} : jsonDecode(data) as Map<String, dynamic>,
      );
    } catch (error) {
      AppLogger.warning('快捷功能配置读取失败: $error');
      return ActionSettings(school, account, const {'external': false});
    }
  }

  Future<void> save(ActionSettings next) async {
    if (next.school != state.school || next.account != state.account) {
      throw StateError('Action identity changed');
    }
    final previous = state;
    state = next;
    try {
      if (!await PrefsService.instance.setString(
        PrefsKeys.appActions,
        jsonEncode(next._data),
      )) {
        throw StateError('App Actions');
      }
    } catch (error) {
      if (identical(state, next)) state = previous;
      AppLogger.warning('快捷功能保存失败: $error');
      rethrow;
    }
  }
}
