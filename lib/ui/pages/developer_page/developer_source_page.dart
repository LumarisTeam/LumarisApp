import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_diagnostics_controller.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/ui/components/page_app_bar.dart';
import 'package:ios_club_app/ui/components/settings_group.dart';
import 'package:ios_club_app/ui/pages/developer_page/developer_common.dart';
import 'package:ios_club_app/ui/pages/developer_page/developer_entry_detail.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

class DeveloperSourcePage extends ConsumerStatefulWidget {
  const DeveloperSourcePage({super.key, required this.sourceId});

  final String sourceId;

  @override
  ConsumerState<DeveloperSourcePage> createState() =>
      _DeveloperSourcePageState();
}

class _DeveloperSourcePageState extends ConsumerState<DeveloperSourcePage>
    with WidgetsBindingObserver {
  static const int _pageSize = 50;

  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  int _visibleCount = _pageSize;
  String? _selectedEntryId;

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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final descriptors = ref.watch(developerDataSourceRegistryProvider);
    final descriptor = descriptors
        .where((item) => item.descriptor.id == widget.sourceId)
        .map((item) => item.descriptor)
        .firstOrNull;
    final state = ref.watch(developerDiagnosticsControllerProvider);
    final snapshot = state.snapshot;
    final result = snapshot?.sourceById(widget.sourceId);
    final colors = context.mc.colors;
    final title = descriptor == null
        ? widget.sourceId
        : developerSourceTitle(l10n, descriptor);

    if (descriptor == null) {
      return Scaffold(
        appBar: PageAppBar(title: l10n.developerSourceDetail),
        body: SafeArea(
          child: Center(
            child: McEmpty.placeholder(
              icon: CupertinoIcons.question_circle,
              title: l10n.developerNoEntries,
              description: widget.sourceId,
            ),
          ),
        ),
      );
    }

    final entries = result == null
        ? const <DeveloperDataEntry>[]
        : _query.trim().isEmpty
        ? result.entries
        : ref
              .read(developerSearchServiceProvider)
              .search(snapshot, query: _query, sourceId: widget.sourceId)
              .map((hit) => hit.entry)
              .toList(growable: false);
    final visibleEntries = entries.take(_visibleCount).toList(growable: false);
    final selectedEntry = result == null || _selectedEntryId == null
        ? null
        : result.entries
              .where((entry) => entry.id == _selectedEntryId)
              .firstOrNull;

    final mediaPadding = MediaQuery.paddingOf(context);

    return Scaffold(
      appBar: PageAppBar(title: title),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = McResponsive.isWideTwoPane(context);
            final horizontalPadding = wide ? 24.0 : 16.0;

            final listColumn = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildDescriptorCard(
                  context,
                  descriptor,
                  result,
                  refreshDisabled: state.isCollecting,
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('developer_source_search_field'),
                  controller: _searchController,
                  onChanged: (value) => setState(() {
                    _query = value;
                    _visibleCount = _pageSize;
                  }),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                    hintText: l10n.developerSearchHint,
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                if (state.isCollecting)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
                    ),
                  ),
                if (state.errorMessage != null) ...[
                  Text(
                    '${l10n.developerError}: ${state.errorMessage}',
                    style: TextStyle(fontSize: 12, color: colors.danger),
                  ),
                  const SizedBox(height: 8),
                ],
                if (snapshot == null)
                  McEmpty.placeholder(
                    icon: CupertinoIcons.tray,
                    title: l10n.developerNoSnapshot,
                    description: l10n.developerNotCollectedHint,
                    action: McButton.primary(
                      size: McButtonSize.medium,
                      onPressed: state.isCollecting ? null : _refresh,
                      child: Text(l10n.developerRefresh),
                    ),
                  )
                else if (result == null)
                  McEmpty.placeholder(
                    icon: CupertinoIcons.tray,
                    title: l10n.developerNoEntries,
                    description: l10n.developerStatusNotLoaded,
                    action: McButton.primary(
                      size: McButtonSize.medium,
                      onPressed: state.isCollecting ? null : _refresh,
                      child: Text(l10n.developerRefresh),
                    ),
                  )
                else ...[
                  if (entries.isNotEmpty) ...[
                    Text(
                      l10n.developerShowingCount(
                        visibleEntries.length,
                        entries.length,
                      ),
                      key: const ValueKey('developer_showing_count'),
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.secondaryLabel,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SettingsGroup(
                      children: [
                        for (final entry in visibleEntries)
                          _buildEntryTile(
                            context,
                            entry: entry,
                            sourceId: widget.sourceId,
                            selected: wide && entry.id == _selectedEntryId,
                            wide: wide,
                          ),
                      ],
                    ),
                    if (entries.length > visibleEntries.length) ...[
                      const SizedBox(height: 12),
                      Center(
                        child: McButton.secondary(
                          key: const ValueKey('developer_load_more_button'),
                          size: McButtonSize.medium,
                          onPressed: () =>
                              setState(() => _visibleCount += _pageSize),
                          child: Text(l10n.developerLoadMore),
                        ),
                      ),
                    ],
                  ] else if (result.entries.isNotEmpty)
                    McEmpty.placeholder(
                      icon: CupertinoIcons.tray,
                      title: l10n.developerNoEntries,
                      description: l10n.developerEmptyState,
                    )
                  else if (result.status == DeveloperReadStatus.empty ||
                      result.entries.isEmpty &&
                          result.status == DeveloperReadStatus.success)
                    McEmpty.placeholder(
                      icon: CupertinoIcons.tray,
                      title: l10n.developerNoEntries,
                      description: l10n.developerEmptyState,
                    )
                  else if (result.entries.isEmpty &&
                      result.status == DeveloperReadStatus.failed)
                    McEmpty.placeholder(
                      icon: CupertinoIcons.exclamationmark_triangle,
                      title: l10n.developerStatusFailed,
                      description: result.message ?? l10n.developerNoEntries,
                      action: McButton.secondary(
                        size: McButtonSize.medium,
                        onPressed: state.isCollecting ? null : _refresh,
                        child: Text(l10n.developerRefresh),
                      ),
                    )
                  else if (result.entries.isEmpty)
                    McEmpty.placeholder(
                      icon: CupertinoIcons.tray,
                      title: developerStatusLabel(l10n, result.status),
                      description: result.message ?? l10n.developerNoEntries,
                      action: McButton.secondary(
                        size: McButtonSize.medium,
                        onPressed: state.isCollecting ? null : _refresh,
                        child: Text(l10n.developerRefresh),
                      ),
                    ),
                ],
              ],
            );

            if (wide) {
              final detail = result != null && selectedEntry != null
                  ? DeveloperEntryDetailView(
                      key: ValueKey(
                        '${result.descriptor.id}_${selectedEntry.id}',
                      ),
                      source: result,
                      entry: selectedEntry,
                    )
                  : McCard.flat(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        l10n.developerSelectEntry,
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.secondaryLabel,
                        ),
                      ),
                    );
              final bottomPadding = McSpacing.xxl + mediaPadding.bottom;
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  McSpacing.md,
                  horizontalPadding,
                  0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1400),
                    child: SizedBox(
                      height: (constraints.maxHeight - McSpacing.md).clamp(
                        0.0,
                        double.infinity,
                      ),
                      child: McTwoPane(
                        primary: SingleChildScrollView(
                          key: const ValueKey('developer_source_list_scroll'),
                          padding: EdgeInsets.only(bottom: bottomPadding),
                          child: listColumn,
                        ),
                        secondary: SingleChildScrollView(
                          key: const ValueKey('developer_detail_scroll'),
                          padding: EdgeInsets.only(bottom: bottomPadding),
                          child: detail,
                        ),
                        secondaryWidth: 440,
                      ),
                    ),
                  ),
                ),
              );
            }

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
                  child: listColumn,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildEntryTile(
    BuildContext context, {
    required DeveloperDataEntry entry,
    required String sourceId,
    required bool selected,
    required bool wide,
  }) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final subtitle = <String>[
      developerStatusLabel(l10n, entry.status),
      if (entry.type != null) entry.type!,
      if (entry.key != null) entry.key!,
      if (entry.itemCount != null) l10n.developerEntryCount(entry.itemCount!),
      '${developerEntrySizeBytes(entry)} B',
      if (entry.truncated) l10n.developerTruncated,
    ].join(' · ');
    return McListTile(
      key: ValueKey('developer_entry_${entry.id}'),
      borderRadius: BorderRadius.zero,
      selected: selected,
      leading: Icon(
        developerStatusIcon(entry.status),
        size: 18,
        color: switch (entry.status) {
          DeveloperReadStatus.success => colors.success,
          DeveloperReadStatus.failed => colors.danger,
          _ => colors.secondaryLabel,
        },
      ),
      title: Text(entry.name),
      subtitle: Text(subtitle),
      showChevron: !wide,
      onTap: () {
        if (wide) {
          setState(() => _selectedEntryId = entry.id);
        } else {
          AppRouter.push(AppRoutes.developerEntryPath(sourceId, entry.id));
        }
      },
    );
  }

  Widget _buildDescriptorCard(
    BuildContext context,
    DeveloperSourceDescriptor descriptor,
    DeveloperSourceResult? result, {
    required bool refreshDisabled,
  }) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final status = result?.status ?? DeveloperReadStatus.notLoaded;
    final rows = <MapEntry<String, String>>[
      MapEntry(l10n.developerStatus, developerStatusLabel(l10n, status)),
      MapEntry(
        l10n.developerSensitivity,
        developerSensitivityLabel(l10n, descriptor.sensitivity),
      ),
      MapEntry(l10n.developerLocation, descriptor.location),
      MapEntry(l10n.developerReadApi, descriptor.readApi),
      if (descriptor.sideEffectNotes.isNotEmpty)
        MapEntry(l10n.developerSideEffects, descriptor.sideEffectNotes),
      if (descriptor.platformNotes.isNotEmpty)
        MapEntry(l10n.developerPlatformNotes, descriptor.platformNotes),
      if (result != null)
        MapEntry(
          l10n.developerCollectedAt,
          formatDeveloperTimestamp(result.collectedAt),
        ),
      if (result?.updatedAt != null)
        MapEntry(
          l10n.developerUpdatedAt,
          formatDeveloperTimestamp(result!.updatedAt),
        ),
      if (result?.truncated == true)
        MapEntry(l10n.developerTruncated, l10n.developerTruncated),
      if (result?.message != null)
        MapEntry(l10n.developerError, result!.message!),
    ];
    return McCard.flat(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                developerStatusIcon(status),
                size: 18,
                color: switch (status) {
                  DeveloperReadStatus.success => colors.success,
                  DeveloperReadStatus.failed => colors.danger,
                  _ => colors.secondaryLabel,
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  descriptor.id,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.secondaryLabel,
                  ),
                ),
              ),
              McButton.secondary(
                key: const ValueKey('developer_source_refresh_button'),
                size: McButtonSize.small,
                onPressed: refreshDisabled ? null : _refresh,
                child: Text(l10n.developerRefresh),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${row.key}: ${row.value}',
                style: TextStyle(
                  fontSize: 12,
                  color: row.key == l10n.developerError
                      ? colors.danger
                      : colors.secondaryLabel,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
