import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_collector.dart';
import 'package:ios_club_app/features/developer/services/developer_credentials.dart';
import 'package:ios_club_app/features/developer/services/developer_export_service.dart';
import 'package:ios_club_app/features/developer/services/developer_redactor.dart';
import 'package:ios_club_app/features/developer/services/developer_reveal_vault.dart';
import 'package:ios_club_app/features/developer/services/developer_search_service.dart';
import 'package:ios_club_app/features/developer/sources/developer_sources.dart';
import 'package:ios_club_app/state/developer_mode_store.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';

final developerDataSourceRegistryProvider = Provider<List<DeveloperDataSource>>(
  (ref) => buildDefaultDeveloperSources(),
);

final developerRedactorProvider = Provider<DeveloperRedactor>(
  (ref) => DeveloperRedactor(),
);

final developerRevealVaultProvider = Provider<DeveloperRevealVault>(
  (ref) => DeveloperRevealVault(),
);

final developerCredentialReaderProvider = Provider<DeveloperCredentialReader>(
  (ref) => const DeveloperCredentialReader(),
);

final developerSearchServiceProvider = Provider<DeveloperSearchService>(
  (ref) => const DeveloperSearchService(),
);

final developerExportServiceProvider = Provider<DeveloperExportService>(
  (ref) => DeveloperExportService(),
);

final developerDiagnosticsControllerProvider =
    NotifierProvider<DeveloperDiagnosticsController, DeveloperDiagnosticsState>(
      DeveloperDiagnosticsController.new,
    );

class DeveloperDiagnosticsState {
  const DeveloperDiagnosticsState({
    this.snapshot,
    this.isCollecting = false,
    this.errorMessage,
    this.revealEpoch = 0,
    this.lastExportPath,
  });

  final DeveloperSnapshot? snapshot;
  final bool isCollecting;
  final String? errorMessage;

  /// 每次清空临时查看值时递增，供界面丢弃已展示的个人/凭据原文。
  final int revealEpoch;
  final String? lastExportPath;

  DeveloperDiagnosticsState copyWith({
    DeveloperSnapshot? snapshot,
    bool clearSnapshot = false,
    bool? isCollecting,
    String? errorMessage,
    bool clearError = false,
    int? revealEpoch,
    String? lastExportPath,
    bool clearExportPath = false,
  }) {
    return DeveloperDiagnosticsState(
      snapshot: clearSnapshot ? null : snapshot ?? this.snapshot,
      isCollecting: isCollecting ?? this.isCollecting,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
      revealEpoch: revealEpoch ?? this.revealEpoch,
      lastExportPath: clearExportPath
          ? null
          : lastExportPath ?? this.lastExportPath,
    );
  }
}

class DeveloperDiagnosticsController
    extends Notifier<DeveloperDiagnosticsState> {
  DeveloperCollector? _collector;
  bool _disposed = false;
  int _requestId = 0;

  @override
  DeveloperDiagnosticsState build() {
    ref.listen<DeveloperModeState>(developerModeStoreProvider, (
      previous,
      next,
    ) {
      final wasEnabled = previous?.enabled ?? false;
      if (wasEnabled && !next.enabled) {
        _discardAll();
        unawaited(_cleanupExports());
      }
    });

    final vault = ref.read(developerRevealVaultProvider);
    AuthSessionGuard.revision.addListener(_onSessionChanged);
    ref.onDispose(() {
      _disposed = true;
      _requestId++;
      AuthSessionGuard.revision.removeListener(_onSessionChanged);
      _collector?.invalidateInFlight();
      vault.clear();
    });
    return const DeveloperDiagnosticsState();
  }

  DeveloperRevealVault get _vault => ref.read(developerRevealVaultProvider);

  bool get _enabled => !_disposed && readDeveloperModeEnabled();

  void _onSessionChanged() {
    if (_disposed) return;
    _discardAll();
    unawaited(_cleanupExports());
  }

  Future<void> _cleanupExports() async {
    try {
      await ref.read(developerExportServiceProvider).cleanupManagedFiles();
    } catch (_) {
      // 清理失败不影响会话切换/关闭流程。
    }
  }

  void _discardAll() {
    _requestId++;
    _collector?.invalidateInFlight();
    _vault.clear();
    state = state.copyWith(
      clearSnapshot: true,
      isCollecting: false,
      clearError: true,
      revealEpoch: state.revealEpoch + 1,
      clearExportPath: true,
    );
  }

  DeveloperCollector _ensureCollector() {
    final existing = _collector;
    if (existing != null) return existing;
    final collector = DeveloperCollector(
      sources: ref.read(developerDataSourceRegistryProvider),
      redactor: ref.read(developerRedactorProvider),
      revealVault: _vault,
      isEnabled: () => _enabled,
    );
    _collector = collector;
    return collector;
  }

  /// 重新采集当前快照；关闭模式或上下文变化时自动丢弃结果。
  Future<void> refresh() async {
    if (_disposed) return;
    if (!readDeveloperModeEnabled()) {
      _discardAll();
      return;
    }
    if (state.isCollecting) return;
    final requestId = ++_requestId;
    state = state.copyWith(isCollecting: true, clearError: true);
    try {
      final outcome = await _ensureCollector().collect();
      if (_disposed || requestId != _requestId) return;
      final snapshot = outcome.snapshot;
      if (outcome.discarded ||
          snapshot == null ||
          !readDeveloperModeEnabled() ||
          snapshot.contextKey !=
              DeveloperCollectionContext.capture().contextKey) {
        _vault.clear();
        state = state.copyWith(
          clearSnapshot: true,
          isCollecting: false,
          clearError: true,
          revealEpoch: state.revealEpoch + 1,
          clearExportPath: true,
        );
        return;
      }
      state = state.copyWith(
        snapshot: snapshot,
        isCollecting: false,
        clearError: true,
        revealEpoch: state.revealEpoch + 1,
      );
    } catch (error) {
      if (_disposed || requestId != _requestId) return;
      final redactor = ref.read(developerRedactorProvider);
      state = state.copyWith(
        isCollecting: false,
        errorMessage: redactor.redactError(error),
      );
    }
  }

  /// 首次进入或上下文变化时确保有可用快照。
  Future<void> ensureCollected() async {
    if (!_enabled) return;
    final snapshot = state.snapshot;
    if (snapshot != null &&
        snapshot.contextKey ==
            DeveloperCollectionContext.capture().contextKey &&
        !state.isCollecting) {
      return;
    }
    await refresh();
  }

  bool _snapshotContextValid() {
    final snapshot = state.snapshot;
    return snapshot != null &&
        snapshot.contextKey == DeveloperCollectionContext.capture().contextKey;
  }

  /// 单项查看已脱敏的个人字段原文；仅从内存 vault 读取。
  String? revealPersonal(String sourceId, String entryId, String pointer) {
    if (!_enabled || !_snapshotContextValid()) return null;
    final snapshot = state.snapshot!;
    final source = snapshot.sourceById(sourceId);
    if (source == null) return null;
    final entry = source.entries
        .where((item) => item.id == entryId)
        .firstOrNull;
    if (entry == null || !entry.revealablePaths.contains(pointer)) return null;
    if (!_vault.hasReveal(sourceId, entryId, pointer)) return null;
    return _vault.revealText(sourceId, entryId, pointer);
  }

  /// 按需只读查看单项凭据原文；不缓存、不进入快照/搜索/导出。
  Future<String?> revealCredential({
    required String sourceId,
    required String entryId,
  }) async {
    if (!_enabled || !_snapshotContextValid()) return null;
    final source = state.snapshot!.sourceById(sourceId);
    if (source == null) return null;
    final entry = source.entries
        .where((item) => item.id == entryId)
        .firstOrNull;
    final credentialKey = entry?.credentialKey;
    if (credentialKey == null) return null;
    final epoch = state.revealEpoch;
    try {
      final value = await ref
          .read(developerCredentialReaderProvider)
          .readValue(credentialKey);
      if (!_enabled ||
          _disposed ||
          state.revealEpoch != epoch ||
          !_snapshotContextValid() ||
          value == null ||
          value.isEmpty) {
        return null;
      }
      return value;
    } catch (_) {
      return null;
    }
  }

  /// 清空临时查看值并通知界面丢弃已展示内容。
  void revokeReveals() {
    if (_disposed) return;
    _vault.clear();
    state = state.copyWith(revealEpoch: state.revealEpoch + 1);
  }

  /// 导出当前脱敏快照到受管理临时目录。
  Future<DeveloperExportResult> exportSnapshot() async {
    if (!_enabled) {
      throw StateError('developer_mode_disabled');
    }
    final snapshot = state.snapshot;
    if (snapshot == null ||
        snapshot.contextKey !=
            DeveloperCollectionContext.capture().contextKey) {
      throw StateError('context_changed');
    }
    final result = await ref
        .read(developerExportServiceProvider)
        .exportToFile(snapshot: snapshot, isEnabled: () => _enabled);
    if (_disposed) {
      throw StateError('developer_mode_disabled');
    }
    state = state.copyWith(lastExportPath: result.filePath);
    return result;
  }

  /// 关闭开发者模式（持久化开关并清理快照/临时查看/受管理导出文件）。
  Future<void> closeDeveloperMode() async {
    _discardAll();
    await ref.read(developerModeStoreProvider.notifier).disable();
    await _cleanupExports();
  }
}
