import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_diagnostics_controller.dart';
import 'package:ios_club_app/features/developer/services/developer_search_service.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/developer_mode_store.dart';
import 'package:ios_club_app/ui/components/page_app_bar.dart';
import 'package:ios_club_app/ui/components/settings_group.dart';
import 'package:ios_club_app/ui/pages/developer_page/developer_common.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

class DeveloperOverviewPage extends ConsumerStatefulWidget {
  const DeveloperOverviewPage({super.key});

  @override
  ConsumerState<DeveloperOverviewPage> createState() =>
      _DeveloperOverviewPageState();
}

class _DeveloperOverviewPageState extends ConsumerState<DeveloperOverviewPage>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  static const int _searchPageSize = 20;
  DeveloperSection? _selectedSection;
  String _query = '';
  int _searchVisibleCount = _searchPageSize;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(developerDiagnosticsControllerProvider.notifier)
          .ensureCollected();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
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

    final filteredDescriptors = _selectedSection == null
        ? descriptors
        : descriptors
              .where((item) => item.section == _selectedSection)
              .toList(growable: false);
    final hits = _query.trim().isEmpty
        ? const <DeveloperSearchHit>[]
        : ref
              .read(developerSearchServiceProvider)
              .search(snapshot, query: _query, section: _selectedSection);

    final mediaPadding = MediaQuery.paddingOf(context);

    return Scaffold(
      appBar: PageAppBar(title: l10n.developerMode),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isTablet = constraints.maxWidth > 600;
            final horizontalPadding = isTablet ? 32.0 : 16.0;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                McSpacing.md,
                horizontalPadding,
                McSpacing.xxl + mediaPadding.bottom,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      McCard.elevated(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  CupertinoIcons.wrench_fill,
                                  size: 20,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    l10n.developerModeSubtitle,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colors.secondaryLabel,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              l10n.developerAvailableSources(
                                availableCount,
                                descriptors.length,
                              ),
                              key: const ValueKey(
                                'developer_available_sources',
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.foreground,
                              ),
                            ),
                            if (failedCount > 0) ...[
                              const SizedBox(height: 4),
                              Text(
                                l10n.developerFailedSources(failedCount),
                                key: const ValueKey('developer_failed_sources'),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colors.danger,
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              snapshot == null
                                  ? l10n.developerNeverCollected
                                  : l10n.developerLastCollected(
                                      formatDeveloperTimestamp(
                                        snapshot.collectedAt,
                                      ),
                                    ),
                              key: const ValueKey('developer_collected_time'),
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.secondaryLabel,
                              ),
                            ),
                            if (state.isCollecting) ...[
                              const SizedBox(height: 8),
                              const LinearProgressIndicator(minHeight: 2),
                              const SizedBox(height: 6),
                              Text(
                                l10n.developerRefreshing,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.secondaryLabel,
                                ),
                              ),
                            ],
                            if (state.errorMessage != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                '${l10n.developerError}: ${state.errorMessage}',
                                key: const ValueKey('developer_error_message'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.danger,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                McButton.primary(
                                  key: const ValueKey(
                                    'developer_refresh_button',
                                  ),
                                  size: McButtonSize.medium,
                                  onPressed: state.isCollecting
                                      ? null
                                      : _refresh,
                                  child: Text(l10n.developerRefresh),
                                ),
                                McButton.secondary(
                                  key: const ValueKey(
                                    'developer_export_button',
                                  ),
                                  size: McButtonSize.medium,
                                  onPressed:
                                      snapshot == null || state.isCollecting
                                      ? null
                                      : _export,
                                  child: Text(l10n.developerExport),
                                ),
                                McButton.danger(
                                  key: const ValueKey('developer_close_button'),
                                  size: McButtonSize.medium,
                                  onPressed: _closeMode,
                                  child: Text(l10n.developerCloseMode),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        key: const ValueKey('developer_search_field'),
                        controller: _searchController,
                        onChanged: (value) => setState(() {
                          _query = value;
                          _searchVisibleCount = _searchPageSize;
                        }),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(
                            CupertinoIcons.search,
                            size: 18,
                          ),
                          hintText: l10n.developerSearchHint,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.developerNotCollectedHint,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.secondaryLabel,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_query.trim().isNotEmpty)
                        ..._buildSearchResults(
                          context,
                          snapshot: snapshot,
                          hits: hits,
                          l10n: l10n,
                        )
                      else ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            McButton.secondary(
                              key: const ValueKey('developer_section_all'),
                              size: McButtonSize.small,
                              onPressed: _selectedSection == null
                                  ? null
                                  : () => setState(() {
                                      _selectedSection = null;
                                      _searchVisibleCount = _searchPageSize;
                                    }),
                              child: Text(l10n.developerAllSections),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SettingsGroup(
                          children: [
                            for (final section in DeveloperSection.values)
                              _buildSectionTile(
                                context,
                                section: section,
                                descriptors: descriptors,
                                results: results,
                                l10n: l10n,
                              ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        SettingsSectionTitle(title: l10n.developerEntriesTitle),
                        const SizedBox(height: 8),
                        if (filteredDescriptors.isEmpty)
                          McEmpty.placeholder(
                            icon: CupertinoIcons.tray,
                            title: l10n.developerNoEntries,
                            description: l10n.developerEmptyState,
                          )
                        else
                          SettingsGroup(
                            children: [
                              for (final descriptor in filteredDescriptors)
                                _buildSourceTile(
                                  context,
                                  descriptor: descriptor,
                                  result: snapshot?.sourceById(descriptor.id),
                                  l10n: l10n,
                                ),
                            ],
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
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
      Text(
        l10n.developerShowingCount(visibleHits.length, hits.length),
        key: const ValueKey('developer_search_showing_count'),
        style: TextStyle(
          fontSize: 12,
          color: context.mc.colors.secondaryLabel,
        ),
      ),
      const SizedBox(height: 8),
      SettingsGroup(
        children: [
          for (final hit in visibleHits)
            McListTile(
              key: ValueKey(
                'developer_search_hit_${hit.source.descriptor.id}_${hit.entry.id}',
              ),
              borderRadius: BorderRadius.zero,
              leading: Icon(
                developerStatusIcon(hit.entry.status),
                size: 18,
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
        const SizedBox(height: 12),
        Center(
          child: McButton.secondary(
            key: const ValueKey('developer_search_load_more_button'),
            size: McButtonSize.medium,
            onPressed: () => setState(
              () => _searchVisibleCount += _searchPageSize,
            ),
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

  Widget _buildSectionTile(
    BuildContext context, {
    required DeveloperSection section,
    required List<DeveloperSourceDescriptor> descriptors,
    required List<DeveloperSourceResult> results,
    required AppLocalizations l10n,
  }) {
    final sectionDescriptors = descriptors
        .where((item) => item.section == section)
        .toList(growable: false);
    final sectionIds = sectionDescriptors.map((item) => item.id).toSet();
    final sectionResults = results
        .where((item) => sectionIds.contains(item.descriptor.id))
        .toList(growable: false);
    final available = sectionResults
        .where((source) => source.status.isAvailable)
        .length;
    final failed = sectionResults.where((source) => source.hasFailure).length;
    final selected = _selectedSection == section;
    final subtitleParts = <String>[
      l10n.developerAvailableSources(available, sectionDescriptors.length),
      if (failed > 0) l10n.developerFailedSources(failed),
    ];
    return McListTile(
      key: ValueKey('developer_section_${section.name}'),
      borderRadius: BorderRadius.zero,
      selected: selected,
      leading: Icon(
        developerSectionIcon(section),
        size: 20,
        color: context.mc.colors.primary,
      ),
      title: Text(developerSectionTitle(l10n, section)),
      subtitle: Text(subtitleParts.join(' · ')),
      showChevron: true,
      onTap: () => setState(() {
        _selectedSection = _selectedSection == section ? null : section;
        _searchVisibleCount = _searchPageSize;
      }),
    );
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
      borderRadius: BorderRadius.zero,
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
