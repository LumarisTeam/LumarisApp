import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/developer/models/developer_models.dart';
import '../../../features/developer/services/developer_diagnostics_controller.dart';
import '../../../features/developer/services/developer_search_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../routes/router.dart';
import '../../../state/developer_mode_store.dart';
import 'developer_common.dart';

class DeveloperOverviewPage extends ConsumerStatefulWidget {
  const DeveloperOverviewPage({super.key});

  @override
  ConsumerState<DeveloperOverviewPage> createState() =>
      _DeveloperOverviewPageState();
}

class _DeveloperOverviewPageState extends ConsumerState<DeveloperOverviewPage>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _searchFieldKey = GlobalKey();
  final FocusNode _appBarSearchFocusNode = FocusNode();
  static const int _searchPageSize = 20;
  DeveloperSection? _selectedSection;
  String _query = '';
  int _searchVisibleCount = _searchPageSize;
  bool _showAppBarSearchAction = false;
  bool _isAppBarSearchActive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(developerDiagnosticsControllerProvider.notifier)
          .ensureCollected();
      _updateSearchActionVisibility();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _appBarSearchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// 滚动回调触发时本帧还没有布局，等布局完成后再读搜索框的位置。
  void _onScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateSearchActionVisibility();
    });
  }

  void _updateSearchActionVisibility() {
    if (!mounted) return;
    final searchContext = _searchFieldKey.currentContext;
    if (searchContext == null) return;
    final renderObject = searchContext.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return;

    final searchBottom = renderObject
        .localToGlobal(Offset(0, renderObject.size.height))
        .dy;
    final appBarBottom = MediaQuery.viewPaddingOf(context).top + kToolbarHeight;
    final shouldShow = searchBottom <= appBarBottom;

    if (shouldShow != _showAppBarSearchAction) {
      setState(() {
        _showAppBarSearchAction = shouldShow;
        if (!shouldShow &&
            _isAppBarSearchActive &&
            !_appBarSearchFocusNode.hasFocus) {
          _isAppBarSearchActive = false;
        }
      });
    }
  }

  void _onSearchChanged(String value) {
    setState(() {
      _query = value;
      _searchVisibleCount = _searchPageSize;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateSearchActionVisibility();
    });
  }

  void _activateAppBarSearch() {
    setState(() {
      _isAppBarSearchActive = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isAppBarSearchActive) {
        _appBarSearchFocusNode.requestFocus();
      }
    });
  }

  void _deactivateAppBarSearch() {
    _appBarSearchFocusNode.unfocus();
    setState(() {
      _isAppBarSearchActive = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      ref.read(developerDiagnosticsControllerProvider.notifier).revokeReveals();
    }
  }

  Future<void> _refresh() async {
    await ref.read(developerDiagnosticsControllerProvider.notifier).refresh();
  }

  Future<void> _export() async {
    final l10n = context.l10n;
    try {
      final result = await ref
          .read(developerDiagnosticsControllerProvider.notifier)
          .exportSnapshot();
      if (!mounted) return;
      await McFeedback.showSuccess(
        context,
        message: l10n.developerExportSuccess(result.filePath),
      );
    } catch (error) {
      if (!mounted) return;
      final message = ref.read(developerRedactorProvider).redactError(error);
      await McFeedback.showError(
        context,
        message: l10n.developerExportFailed(message),
      );
    }
  }

  Future<void> _closeMode() async {
    final l10n = context.l10n;
    final confirmed = await showMcConfirmDialog(
      context: context,
      title: l10n.developerCloseConfirmTitle,
      message: l10n.developerCloseConfirmMessage,
      confirmText: l10n.developerCloseMode,
      cancelText: l10n.cancel,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    await ref
        .read(developerDiagnosticsControllerProvider.notifier)
        .closeDeveloperMode();
    if (!mounted) return;
    AppRouter.go(AppRoutes.about);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(
      developerModeStoreProvider.select((state) => state.enabled),
    );
    if (!enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) AppRouter.go(AppRoutes.about);
      });
      return const SizedBox.shrink();
    }

    final l10n = context.l10n;
    final colors = context.mc.colors;
    final state = ref.watch(developerDiagnosticsControllerProvider);
    final descriptors = ref
        .watch(developerDataSourceRegistryProvider)
        .map((source) => source.descriptor)
        .toList(growable: false);
    final snapshot = state.snapshot;
    final results = snapshot?.sources ?? const <DeveloperSourceResult>[];
    final availableCount = results
        .where((source) => source.status.isAvailable)
        .length;
    final failedCount = results.where((source) => source.hasFailure).length;

    final groups = <DeveloperSection, List<DeveloperSourceDescriptor>>{};
    for (final descriptor in descriptors) {
      if (_selectedSection == null || descriptor.section == _selectedSection) {
        (groups[descriptor.section] ??= []).add(descriptor);
      }
    }
    final hits = _query.trim().isEmpty
        ? const <DeveloperSearchHit>[]
        : ref
              .read(developerSearchServiceProvider)
              .search(snapshot, query: _query, section: _selectedSection);

    return McPageScaffold(
      navigationBarStyle: McNavigationBarStyle.compact,
      physics: null,
      backgroundColor: colors.groupedBackground,
      title: l10n.developerMode,
      titleWidget: _isAppBarSearchActive
          ? McSearchField(
              key: const ValueKey('developer_appbar_search_field'),
              controller: _searchController,
              focusNode: _appBarSearchFocusNode,
              placeholder: l10n.developerSearchHint,
              onChanged: _onSearchChanged,
            )
          : null,
      actions: _isAppBarSearchActive
          ? [
              McButton.ghost(
                key: const ValueKey('developer_appbar_search_cancel'),
                size: McButtonSize.large,
                padding: const EdgeInsets.symmetric(horizontal: McSpacing.sm),
                onPressed: _deactivateAppBarSearch,
                child: Text(l10n.cancel),
              ),
            ]
          : [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(
                      begin: 0.85,
                      end: 1.0,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: _showAppBarSearchAction
                    ? IconButton(
                        key: const ValueKey('developer_appbar_search_button'),
                        tooltip: l10n.developerSearchHint,
                        onPressed: _activateAppBarSearch,
                        icon: const Icon(CupertinoIcons.search),
                      )
                    : const SizedBox.shrink(
                        key: ValueKey('developer_appbar_search_empty'),
                      ),
              ),
              IconButton(
                key: const ValueKey('developer_refresh_button'),
                tooltip: l10n.developerRefresh,
                onPressed: state.isCollecting ? null : _refresh,
                icon: state.isCollecting
                    ? const McLoading(compact: true)
                    : const Icon(CupertinoIcons.arrow_clockwise),
              ),
            ],
      scrollController: _scrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        McSpacing.md,
        McSpacing.sm,
        McSpacing.md,
        McSpacing.xxl,
      ),
      maxContentWidth: 760,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSummary(
            context,
            state,
            availableCount,
            descriptors.length,
            failedCount,
          ),
          const SizedBox(height: McSpacing.xl),
          Container(
            key: _searchFieldKey,
            child: McSearchField(
              key: const ValueKey('developer_search_field'),
              controller: _searchController,
              placeholder: l10n.developerSearchHint,
              onChanged: _onSearchChanged,
            ),
          ),
          if (results.length < descriptors.length)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: McSpacing.xs),
              child: Text(
                l10n.developerNotCollectedHint,
                style: McTextStyles.footnote(context),
              ),
            ),
          const SizedBox(height: McSpacing.xs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filter(context, null),
                for (final section in DeveloperSection.values)
                  _filter(context, section),
              ],
            ),
          ),
          const SizedBox(height: McSpacing.sm),
          if (_query.trim().isNotEmpty)
            ..._buildSearchResults(
              context,
              snapshot: snapshot,
              hits: hits,
              l10n: l10n,
            )
          else ...[
            if (groups.isEmpty)
              McEmpty.placeholder(
                icon: CupertinoIcons.tray,
                title: l10n.developerNoEntries,
                description: l10n.developerEmptyState,
              ),
            for (final section in DeveloperSection.values)
              if (groups[section] case final sources?)
                _sourceGroup(context, section, sources, snapshot),
            McButton.secondary(
              key: const ValueKey('developer_close_button'),
              onPressed: _closeMode,
              child: Text(
                l10n.developerCloseMode,
                style: TextStyle(color: colors.danger),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummary(
    BuildContext context,
    DeveloperDiagnosticsState state,
    int available,
    int total,
    int failed,
  ) {
    final colors = context.mc.colors;
    final l10n = context.l10n;
    final snapshot = state.snapshot;
    final caption = McTextStyles.footnote(
      context,
    ).copyWith(height: 1.4, color: colors.secondaryLabel);
    final canExport = snapshot != null && !state.isCollecting;
    final exportColor = canExport ? colors.primary : colors.tertiaryLabel;
    return McSection(
      children: [
        Padding(
          padding: const EdgeInsets.all(McSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      CupertinoIcons.waveform_path_ecg,
                      color: colors.primaryForeground,
                      size: 30,
                    ),
                  ),
                  const SizedBox(width: McSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.developerAvailableSources(available, total),
                          key: const ValueKey('developer_available_sources'),
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            color: colors.foreground,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(l10n.developerModeSubtitle, style: caption),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                state.isCollecting
                    ? l10n.developerRefreshing
                    : snapshot == null
                    ? l10n.developerNeverCollected
                    : l10n.developerLastCollected(
                        formatDeveloperTimestamp(snapshot.collectedAt),
                      ),
                key: const ValueKey('developer_collected_time'),
                style: caption,
              ),
              if (failed > 0)
                Text(
                  l10n.developerFailedSources(failed),
                  key: const ValueKey('developer_failed_sources'),
                  style: caption.copyWith(
                    color: colors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (state.errorMessage != null)
                Text(
                  '${l10n.developerError}: ${state.errorMessage}',
                  key: const ValueKey('developer_error_message'),
                  style: caption.copyWith(color: colors.danger),
                ),
            ],
          ),
        ),
        McListTile(
          key: const ValueKey('developer_export_button'),
          enabled: canExport,
          leading: Icon(CupertinoIcons.share, size: 20, color: exportColor),
          title: Text(
            l10n.developerExport,
            style: TextStyle(color: exportColor),
          ),
          onTap: _export,
        ),
      ],
    );
  }

  Widget _filter(BuildContext context, DeveloperSection? section) {
    final colors = context.mc.colors;
    final selected = section == _selectedSection;
    final l10n = context.l10n;
    return Semantics(
      selected: selected,
      child: McButton.ghost(
        key: ValueKey('developer_section_${section?.name ?? "all"}'),
        size: McButtonSize.large,
        padding: const EdgeInsets.only(right: 6),
        onPressed: () => setState(() {
          _selectedSection = selected ? null : section;
          _searchVisibleCount = _searchPageSize;
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.card,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Text(
            section == null
                ? l10n.developerAllSections
                : developerSectionTitle(l10n, section),
            style: McTextStyles.muted(context).copyWith(
              fontWeight: FontWeight.w600,
              color: selected ? colors.primaryForeground : colors.foreground,
            ),
          ),
        ),
      ),
    );
  }

  Widget _sourceGroup(
    BuildContext context,
    DeveloperSection section,
    List<DeveloperSourceDescriptor> sources,
    DeveloperSnapshot? snapshot,
  ) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final results = sources
        .map((source) => snapshot?.sourceById(source.id))
        .nonNulls;
    final available = results
        .where((result) => result.status.isAvailable)
        .length;
    final failed = results.where((result) => result.hasFailure).length;
    return McSection(
      margin: const EdgeInsets.only(bottom: McSpacing.xl),
      header: Text(developerSectionTitle(l10n, section)),
      footer: Text(
        [
          l10n.developerAvailableSources(available, sources.length),
          if (failed > 0) l10n.developerFailedSources(failed),
        ].join(' · '),
        style: failed > 0 ? TextStyle(color: colors.danger) : null,
      ),
      children: [
        for (final source in sources)
          _buildSourceTile(
            context,
            descriptor: source,
            result: snapshot?.sourceById(source.id),
            l10n: l10n,
          ),
      ],
    );
  }

  List<Widget> _buildSearchResults(
    BuildContext context, {
    required DeveloperSnapshot? snapshot,
    required List<DeveloperSearchHit> hits,
    required AppLocalizations l10n,
  }) {
    if (snapshot == null) {
      return [
        McEmpty.placeholder(
          icon: CupertinoIcons.tray,
          title: l10n.developerNoSnapshot,
          description: l10n.developerNotCollectedHint,
        ),
      ];
    }
    if (hits.isEmpty) {
      return [
        McEmpty.placeholder(
          icon: CupertinoIcons.search,
          title: l10n.developerSearchEmpty,
          description: l10n.developerNoEntries,
        ),
      ];
    }
    final visibleHits = hits.take(_searchVisibleCount).toList(growable: false);
    return [
      McSection(
        header: Text(
          l10n.developerShowingCount(visibleHits.length, hits.length),
          key: const ValueKey('developer_search_showing_count'),
        ),
        children: [
          for (final hit in visibleHits)
            McListTile(
              key: ValueKey(
                'developer_search_hit_${hit.source.descriptor.id}_${hit.entry.id}',
              ),
              leading: Icon(
                developerStatusIcon(hit.entry.status),
                color: _statusColor(context, hit.entry.status),
              ),
              title: Text(hit.entry.name),
              subtitle: Text(
                '${developerSourceTitle(l10n, hit.source.descriptor)} · '
                '${developerStatusLabel(l10n, hit.entry.status)}',
              ),
              showChevron: true,
              onTap: () => AppRouter.push(
                AppRoutes.developerEntryPath(
                  hit.source.descriptor.id,
                  hit.entry.id,
                ),
              ),
            ),
        ],
      ),
      if (hits.length > visibleHits.length) ...[
        const SizedBox(height: McSpacing.sm),
        Center(
          child: McButton.secondary(
            key: const ValueKey('developer_search_load_more_button'),
            size: McButtonSize.medium,
            onPressed: () =>
                setState(() => _searchVisibleCount += _searchPageSize),
            child: Text(l10n.developerLoadMore),
          ),
        ),
      ],
    ];
  }

  Color _statusColor(BuildContext context, DeveloperReadStatus status) {
    final colors = context.mc.colors;
    return switch (status) {
      DeveloperReadStatus.success => colors.success,
      DeveloperReadStatus.failed => colors.danger,
      _ => colors.secondaryLabel,
    };
  }

  Widget _buildSourceTile(
    BuildContext context, {
    required DeveloperSourceDescriptor descriptor,
    required DeveloperSourceResult? result,
    required AppLocalizations l10n,
  }) {
    final status = result?.status ?? DeveloperReadStatus.notLoaded;
    final entryCount = result?.entries.length ?? 0;
    final subtitleParts = <String>[
      developerStatusLabel(l10n, status),
      if (result != null) l10n.developerEntryCount(entryCount),
      descriptor.id,
    ];
    return McListTile(
      key: ValueKey('developer_source_${descriptor.id}'),
      leading: Icon(
        developerStatusIcon(status),
        size: 20,
        color: _statusColor(context, status),
      ),
      title: Text(developerSourceTitle(l10n, descriptor)),
      subtitle: Text(subtitleParts.join(' · ')),
      showChevron: true,
      onTap: () => AppRouter.push(AppRoutes.developerSourcePath(descriptor.id)),
    );
  }
}
