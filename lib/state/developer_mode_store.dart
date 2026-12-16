import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

/// 同步读取开发者模式开关（仅当前设备持久化，默认关闭）。
bool readDeveloperModeEnabled() {
  if (!PrefsService.isInitialized) return false;
  return PrefsService.instance.getBool(PrefsKeys.DEVELOPER_MODE) ?? false;
}

class DeveloperModeState {
  const DeveloperModeState({required this.enabled});

  final bool enabled;

  @override
  bool operator ==(Object other) =>
      other is DeveloperModeState && other.enabled == enabled;

  @override
  int get hashCode => enabled.hashCode;
}

final developerModeStoreProvider =
    NotifierProvider<DeveloperModeStore, DeveloperModeState>(
      DeveloperModeStore.new,
    );

class DeveloperModeStore extends Notifier<DeveloperModeState> {
  @override
  DeveloperModeState build() {
    return DeveloperModeState(enabled: readDeveloperModeEnabled());
  }

  Future<void> setEnabled(bool enabled) async {
    if (PrefsService.isInitialized) {
      await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, enabled);
    }
    state = DeveloperModeState(enabled: enabled);
  }

  Future<void> enable() => setEnabled(true);

  Future<void> disable() => setEnabled(false);
}
