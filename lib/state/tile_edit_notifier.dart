import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/models/tile_configuration.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/features/system/tile_service.dart';
import 'package:ios_club_app/state/app_states.dart';

import '../core/utils/app_logger.dart';
import '../features/actions/action_executor.dart';
import '../features/actions/action_settings.dart';
import '../features/actions/app_action.dart';
import '../features/actions/school_actions.dart';

typedef TileConfigurationReader = Future<TileConfigurationList> Function();
typedef TileConfigurationWriter =
    Future<void> Function(TileConfigurationList config);
typedef AvailableTilesReader = List<String> Function();

final tileConfigurationReaderProvider = Provider<TileConfigurationReader>((
  ref,
) {
  return TileService.getTileConfigurations;
});

final tileConfigurationWriterProvider = Provider<TileConfigurationWriter>((
  ref,
) {
  return TileService.saveTileConfigurations;
});

final availableTilesReaderProvider = Provider<AvailableTilesReader>((ref) {
  return TileService.getAvailableTiles;
});

final tileEditControllerProvider =
    NotifierProvider<TileEditNotifier, TileEditState>(TileEditNotifier.new);

class TileEditNotifier extends Notifier<TileEditState> {
  Timer? _inactivityTimer;
  bool _disposed = false;
  int _resizeGestures = 0;
  static const Duration _inactivityDuration = Duration(seconds: 30);

  TileConfigurationReader get _readConfigurations =>
      ref.read(tileConfigurationReaderProvider);
  TileConfigurationWriter get _saveConfigurations =>
      ref.read(tileConfigurationWriterProvider);
  AvailableTilesReader get _readAvailableTiles =>
      ref.read(availableTilesReaderProvider);

  @override
  TileEditState build() {
    ref.onDispose(() {
      _disposed = true;
      _cancelInactivityTimer();
    });
    ref.listen(actionsProvider, (_, actions) {
      if (!state.isLoading && !state.isEditMode) {
        unawaited(_applyDefaults(actions));
      }
    });
    Future<void>.microtask(_loadConfiguration);
    return TileEditState(
      config: TileConfigurationList.defaultConfig(),
      isLoading: true,
    );
  }

  Future<void> _applyDefaults(Map<String, AppAction> actions) async {
    final tiles = state.config.configurations;
    const ids = ['payment', 'bus', 'electricity', 'tools', 'map'];
    if (!ids.every(actions.containsKey)) return;
    final reservation = actions.values
        .where((item) => item.preferBrowser && isSeatReservation(item.target))
        .firstOrNull;
    final defaults = [
      for (final (order, id) in ids.indexed)
        TileConfiguration(
          id: actions[id]!.tileId,
          order: order,
          isVisible: true,
        ),
    ];
    if (tiles.length == defaults.length) {
      if (reservation == null || !defaults.every(tiles.contains)) return;
    } else if ((tiles.length != 3 && tiles.length != 6) ||
        !TileConfigurationList.defaultConfig().configurations.every(
          tiles.contains,
        )) {
      return;
    }
    if (tiles.length == 6) {
      final visible = state.config.getVisibleTiles();
      if (visible.length != 6 ||
          !isSeatReservation(actions[visible[3].id]?.target) ||
          !const {
            'swjw.xauat.edu.cn',
            'gmis.xauat.edu.cn',
          }.contains(actions[visible[4].id]?.target?.host) ||
          visible[5].id != 'payment.qrcode') {
        return;
      }
    }
    final settings = ref.read(actionSettingsProvider);
    final current = tiles.map((tile) => tile.id).toSet();
    if (actions.values.any(
      (item) => current.contains(item.tileId) && settings.hasSavedSize(item),
    )) {
      return;
    }
    state = state.copyWith(
      config: state.config.copyWith(
        configurations: [
          ...defaults,
          if (reservation != null)
            TileConfiguration(
              id: reservation.tileId,
              order: defaults.length,
              isVisible: true,
            ),
        ],
      ),
    );
    try {
      await _saveConfiguration();
    } catch (error) {
      AppLogger.warning('保存首页默认布局失败: $error');
    }
  }

  bool get isEditMode => state.isEditMode;
  TileConfigurationList get config => state.config;
  bool get isLoading => state.isLoading;

  Future<void> _loadConfiguration() async {
    if (_disposed) return;
    try {
      state = state.copyWith(isLoading: true);
      var loadedConfig = await _readConfigurations();
      if (_disposed) return;

      final availableTiles = _readAvailableTiles();
      final existingIds = loadedConfig.configurations.map((t) => t.id).toSet();

      var hasChanges = false;
      final newConfigs = List<TileConfiguration>.from(
        loadedConfig.configurations,
      );

      for (final id in availableTiles) {
        if (!existingIds.contains(id)) {
          newConfigs.add(
            TileConfiguration(
              id: id,
              order: newConfigs.length,
              isVisible: false,
            ),
          );
          hasChanges = true;
        }
      }

      if (hasChanges) {
        loadedConfig = loadedConfig.copyWith(configurations: newConfigs);
        await _saveConfigurations(loadedConfig);
        if (_disposed) return;
      }

      state = state.copyWith(config: loadedConfig, isLoading: false);
      await _applyDefaults(ref.read(actionsProvider));
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          config: TileConfigurationList.defaultConfig(),
          isLoading: false,
        );
      }
    }
  }

  Future<void> toggleEditMode() async {
    if (state.isEditMode) {
      await forceExitEditMode();
    } else {
      state = state.copyWith(isEditMode: true);

      if (PlatformUtils.isIOS || PlatformUtils.isAndroid) {
        await HapticFeedback.mediumImpact();
      }

      _resetInactivityTimer();
    }
  }

  Future<void> reorderTile(String tileId, int oldIndex, int newIndex) async {
    try {
      state = state.copyWith(
        config: state.config.reorderTile(tileId, oldIndex, newIndex),
      );
      _resetInactivityTimer();
    } catch (_) {
      await _loadConfiguration();
      rethrow;
    }
  }

  Future<void> toggleVisibility(String tileId) async {
    try {
      if (!config.configurations.any((tile) => tile.id == tileId)) {
        state = state.copyWith(
          config: config.copyWith(
            configurations: [
              ...config.configurations,
              TileConfiguration(
                id: tileId,
                order: config.configurations.length,
                isVisible: false,
              ),
            ],
          ),
        );
      }
      state = state.copyWith(config: state.config.toggleVisibility(tileId));
      if (!state.isEditMode) await _saveConfiguration();

      if (PlatformUtils.isIOS || PlatformUtils.isAndroid) {
        await HapticFeedback.selectionClick();
      }

      _resetInactivityTimer();
    } catch (_) {
      await _loadConfiguration();
      rethrow;
    }
  }

  Future<void> _saveConfiguration() async {
    await _saveConfigurations(state.config);
  }

  void beginResize() {
    if (!state.isEditMode) return;
    _resizeGestures++;
    _cancelInactivityTimer();
  }

  void endResize() {
    if (_resizeGestures > 0) _resizeGestures--;
    _resetInactivityTimer();
  }

  void _resetInactivityTimer() {
    _cancelInactivityTimer();

    if (state.isEditMode && _resizeGestures == 0) {
      _inactivityTimer = Timer(_inactivityDuration, () {
        if (state.isEditMode) {
          toggleEditMode();
        }
      });
    }
  }

  void _cancelInactivityTimer() {
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
  }

  Future<void> forceExitEditMode() async {
    if (state.isEditMode) {
      await _saveConfiguration();
      if (_disposed) return;
      _resizeGestures = 0;
      state = state.copyWith(isEditMode: false);
      _cancelInactivityTimer();
      await _applyDefaults(ref.read(actionsProvider));
    }
  }

  List<TileConfiguration> get visibleTiles => state.config.getVisibleTiles();
  List<TileConfiguration> get allTiles => state.config.configurations;

  bool isTileVisible(String tileId) {
    for (final tile in state.config.configurations) {
      if (tile.id == tileId) {
        return tile.isVisible;
      }
    }
    return false;
  }

  Future<void> reload() async {
    await _loadConfiguration();
  }
}
