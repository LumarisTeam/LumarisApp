import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/features/developer/services/developer_diagnostics_controller.dart';
import 'package:ios_club_app/ui/components/page_app_bar.dart';
import 'package:ios_club_app/ui/pages/developer_page/developer_entry_detail.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

class DeveloperEntryPage extends ConsumerStatefulWidget {
  const DeveloperEntryPage({
    super.key,
    required this.sourceId,
    required this.entryId,
  });

  final String sourceId;
  final String entryId;

  @override
  ConsumerState<DeveloperEntryPage> createState() => _DeveloperEntryPageState();
}

class _DeveloperEntryPageState extends ConsumerState<DeveloperEntryPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(developerDiagnosticsControllerProvider.notifier)
          .ensureCollected();
    });
  }

  Future<void> _refresh() async {
    await ref.read(developerDiagnosticsControllerProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(developerDiagnosticsControllerProvider);
    final snapshot = state.snapshot;
    final source = snapshot?.sourceById(widget.sourceId);
    final entry = source?.entries
        .where((item) => item.id == widget.entryId)
        .firstOrNull;
    final mediaPadding = MediaQuery.paddingOf(context);

    final body = snapshot == null
        ? McEmpty.placeholder(
            icon: CupertinoIcons.tray,
            title: l10n.developerNoSnapshot,
            description: l10n.developerNotCollectedHint,
            action: McButton.primary(
              key: const ValueKey('developer_entry_refresh_button'),
              size: McButtonSize.medium,
              onPressed: state.isCollecting ? null : _refresh,
              child: Text(l10n.developerRefresh),
            ),
          )
        : source == null || entry == null
        ? McEmpty.placeholder(
            icon: CupertinoIcons.tray,
            title: l10n.developerNoEntries,
            description: l10n.developerNotCollectedHint,
            action: McButton.secondary(
              key: const ValueKey('developer_entry_refresh_button'),
              size: McButtonSize.medium,
              onPressed: state.isCollecting ? null : _refresh,
              child: Text(l10n.developerRefresh),
            ),
          )
        : DeveloperEntryDetailView(
            key: ValueKey('${source.descriptor.id}_${entry.id}'),
            source: source,
            entry: entry,
          );

    return Scaffold(
      appBar: PageAppBar(title: l10n.developerDetail),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            McSpacing.md,
            16,
            McSpacing.xxl + mediaPadding.bottom,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                              color: context.mc.colors.secondaryLabel,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (state.errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${l10n.developerError}: ${state.errorMessage}',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.mc.colors.danger,
                        ),
                      ),
                    ),
                  body,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
