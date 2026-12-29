import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_diagnostics_controller.dart';
import 'package:ios_club_app/ui/pages/developer_page/developer_common.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

enum _DetailTab { tree, json, raw }

class DeveloperEntryDetailView extends ConsumerStatefulWidget {
  const DeveloperEntryDetailView({
    super.key,
    required this.source,
    required this.entry,
  });

  final DeveloperSourceResult source;
  final DeveloperDataEntry entry;

  @override
  ConsumerState<DeveloperEntryDetailView> createState() =>
      _DeveloperEntryDetailViewState();
}

class _DeveloperEntryDetailViewState
    extends ConsumerState<DeveloperEntryDetailView>
    with WidgetsBindingObserver {
  _DetailTab _tab = _DetailTab.tree;
  final Map<String, String> _revealed = <String, String>{};
  String? _revealedCredential;
  DeveloperDiagnosticsController? _controller;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(developerDiagnosticsControllerProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant DeveloperEntryDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.id != widget.entry.id ||
        oldWidget.source.descriptor.id != widget.source.descriptor.id) {
      _revealed.clear();
      _revealedCredential = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _revealed.clear();
    _revealedCredential = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _revokeReveals(notifyController: true);
    }
  }

  void _revokeReveals({required bool notifyController}) {
    if (_revealed.isNotEmpty || _revealedCredential != null) {
      setState(() {
        _revealed.clear();
        _revealedCredential = null;
      });
    }
    if (notifyController) {
      _controller?.revokeReveals();
    }
  }

  void _revealPersonal(String pointer) {
    final value = _controller?.revealPersonal(
      widget.source.descriptor.id,
      widget.entry.id,
      pointer,
    );
    if (value == null) {
      McFeedback.showError(
        context,
        message: context.l10n.developerRevealUnavailable,
      );
      return;
    }
    setState(() => _revealed[pointer] = value);
  }

  void _hideReveals() {
    setState(() {
      _revealed.clear();
      _revealedCredential = null;
    });
  }

  void _hidePersonal(String pointer) {
    if (!_revealed.containsKey(pointer)) return;
    setState(() => _revealed.remove(pointer));
  }

  Future<void> _revealCredential() async {
    final l10n = context.l10n;
    final confirmed = await showMcConfirmDialog(
      context: context,
      title: l10n.developerRevealCredentialConfirmTitle,
      message: l10n.developerRevealCredentialConfirmMessage,
      confirmText: l10n.developerReveal,
      cancelText: l10n.cancel,
    );
    if (confirmed != true || !mounted) return;
    final value = await _controller?.revealCredential(
      sourceId: widget.source.descriptor.id,
      entryId: widget.entry.id,
    );
    if (!mounted) return;
    if (value == null || value.isEmpty) {
      McFeedback.showError(context, message: l10n.developerRevealFailed);
      return;
    }
    setState(() => _revealedCredential = value);
  }

  Future<void> _copyValue(Object? value) async {
    final text = value is String
        ? value
        : const JsonEncoder.withIndent('  ').convert(value);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    McFeedback.showMessage(context, message: context.l10n.developerCopied);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      developerDiagnosticsControllerProvider.select(
        (state) => state.revealEpoch,
      ),
      (previous, next) {
        if (_revealed.isNotEmpty || _revealedCredential != null) {
          setState(() {
            _revealed.clear();
            _revealedCredential = null;
          });
        }
      },
    );

    final l10n = context.l10n;
    final colors = context.mc.colors;
    final entry = widget.entry;
    final statusColor = switch (entry.status) {
      DeveloperReadStatus.success => colors.success,
      DeveloperReadStatus.failed => colors.danger,
      _ => colors.secondaryLabel,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        McCard.flat(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    developerStatusIcon(entry.status),
                    size: 18,
                    color: statusColor,
                  ),
                  const SizedBox(width: McSpacing.xs),
                  Expanded(
                    child: Text(
                      entry.name,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: McSpacing.xs),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  Text(
                    '${l10n.developerStatus}: '
                    '${developerStatusLabel(l10n, entry.status)}',
                    style: McTextStyles.label(
                      context,
                    ).copyWith(color: colors.secondaryLabel),
                  ),
                  Text(
                    '${l10n.developerSensitivity}: '
                    '${developerSensitivityLabel(l10n, entry.sensitivity)}',
                    style: McTextStyles.label(
                      context,
                    ).copyWith(color: colors.secondaryLabel),
                  ),
                  if (entry.type != null)
                    Text(
                      '${l10n.developerType}: ${entry.type}',
                      style: McTextStyles.label(
                        context,
                      ).copyWith(color: colors.secondaryLabel),
                    ),
                  Text(
                    '${l10n.developerCollectedAt}: '
                    '${formatDeveloperTimestamp(entry.collectedAt)}',
                    style: McTextStyles.label(
                      context,
                    ).copyWith(color: colors.secondaryLabel),
                  ),
                  if (entry.updatedAt != null)
                    Text(
                      '${l10n.developerUpdatedAt}: '
                      '${formatDeveloperTimestamp(entry.updatedAt)}',
                      style: McTextStyles.label(
                        context,
                      ).copyWith(color: colors.secondaryLabel),
                    ),
                  if (entry.key != null)
                    Text(
                      '${l10n.developerKey}: ${entry.key}',
                      style: McTextStyles.label(
                        context,
                      ).copyWith(color: colors.secondaryLabel),
                    ),
                ],
              ),
              if (entry.truncated) ...[
                const SizedBox(height: McSpacing.xs),
                Text(
                  '${l10n.developerTruncated} · '
                  '${l10n.developerTruncatedDetail('${entry.originalSize ?? entry.sizeBytes}', '${entry.originalCount ?? entry.itemCount ?? '—'}')}',
                  style: McTextStyles.label(
                    context,
                  ).copyWith(color: colors.warning),
                ),
              ],
              if (entry.errorMessage != null) ...[
                const SizedBox(height: McSpacing.xs),
                Text(
                  '${l10n.developerError}: ${entry.errorMessage}',
                  style: McTextStyles.label(
                    context,
                  ).copyWith(color: colors.danger),
                ),
              ],
              if (entry.credentialKey != null) ...[
                const SizedBox(height: McSpacing.xs),
                Text(
                  l10n.developerCredentialMetadataOnly,
                  style: McTextStyles.label(
                    context,
                  ).copyWith(color: colors.warning),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  McButton.secondary(
                    key: const ValueKey('developer_copy_entry_button'),
                    size: McButtonSize.small,
                    onPressed: () => _copyValue(entry.value),
                    child: Text(l10n.developerCopyEntry),
                  ),
                  if (entry.credentialKey != null)
                    McButton.primary(
                      key: const ValueKey('developer_reveal_credential_button'),
                      size: McButtonSize.small,
                      onPressed: _revealCredential,
                      child: Text(l10n.developerRevealCredential),
                    ),
                  if (_revealed.isNotEmpty || _revealedCredential != null)
                    McButton.ghost(
                      key: const ValueKey('developer_hide_reveal_button'),
                      size: McButtonSize.small,
                      onPressed: _hideReveals,
                      child: Text(l10n.developerHide),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (_revealedCredential != null) ...[
          const SizedBox(height: McSpacing.sm),
          McCard.elevated(
            key: const ValueKey('developer_credential_revealed'),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.developerRevealCredential,
                  style: McTextStyles.label(
                    context,
                  ).copyWith(fontWeight: FontWeight.w600, color: colors.danger),
                ),
                const SizedBox(height: 6),
                SelectableText(_revealedCredential!),
              ],
            ),
          ),
        ],
        const SizedBox(height: McSpacing.sm),
        McSegmentedControl<_DetailTab>(
          key: const ValueKey('developer_detail_tabs'),
          groupValue: _tab,
          onValueChanged: (value) {
            if (value != null) setState(() => _tab = value);
          },
          children: {
            _DetailTab.tree: Text(l10n.developerTreeTab),
            _DetailTab.json: Text(l10n.developerJsonTab),
            _DetailTab.raw: Text(l10n.developerRawTab),
          },
        ),
        const SizedBox(height: McSpacing.sm),
        if (entry.value == null && entry.status == DeveloperReadStatus.empty)
          McEmpty.placeholder(
            icon: CupertinoIcons.tray,
            title: l10n.developerEmptyState,
            description: l10n.developerNoEntries,
          )
        else
          switch (_tab) {
            _DetailTab.tree => _DeveloperTreeView(
              entry: entry,
              revealed: _revealed,
              onReveal: _revealPersonal,
              onHide: _hidePersonal,
              onCopy: _copyValue,
            ),
            _DetailTab.json => _DeferredTextView(
              key: ValueKey('developer_json_view_${entry.id}'),
              data: entry.value,
              pretty: true,
            ),
            _DetailTab.raw => _DeferredTextView(
              key: ValueKey('developer_raw_view_${entry.id}'),
              data: entry.value,
              pretty: false,
            ),
          },
      ],
    );
  }
}

class _DeferredTextView extends StatefulWidget {
  const _DeferredTextView({
    super.key,
    required this.data,
    required this.pretty,
  });

  final Object? data;
  final bool pretty;

  @override
  State<_DeferredTextView> createState() => _DeferredTextViewState();
}

class _DeferredTextViewState extends State<_DeferredTextView> {
  String? _text;

  @override
  void initState() {
    super.initState();
    _scheduleFormat();
  }

  @override
  void didUpdateWidget(covariant _DeferredTextView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data || oldWidget.pretty != widget.pretty) {
      _text = null;
      _scheduleFormat();
    }
  }

  void _scheduleFormat() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      String formatted;
      try {
        if (!widget.pretty && widget.data is String) {
          formatted = widget.data as String;
        } else if (widget.pretty) {
          formatted = const JsonEncoder.withIndent('  ').convert(widget.data);
        } else {
          formatted = const JsonEncoder().convert(widget.data);
        }
      } catch (_) {
        formatted = DeveloperSerializerFallback.unsupported;
      }
      setState(() => _text = formatted);
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = _text;
    if (text == null) {
      return const SizedBox(
        height: 48,
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: McLoading(compact: true),
          ),
        ),
      );
    }
    return McCard.flat(
      padding: const EdgeInsets.all(McSpacing.sm),
      child: SizedBox(
        width: double.infinity,
        child: SelectableText(
          text,
          style: McTextStyles.footnote(
            context,
          ).copyWith(fontFamily: 'monospace', height: 1.4),
        ),
      ),
    );
  }
}

abstract final class DeveloperSerializerFallback {
  static const String unsupported = '[unsupported]';
}

class _DeveloperTreeView extends StatelessWidget {
  const _DeveloperTreeView({
    required this.entry,
    required this.revealed,
    required this.onReveal,
    required this.onHide,
    required this.onCopy,
  });

  final DeveloperDataEntry entry;
  final Map<String, String> revealed;
  final ValueChanged<String> onReveal;
  final ValueChanged<String> onHide;
  final ValueChanged<Object?> onCopy;

  @override
  Widget build(BuildContext context) {
    return McCard.flat(
      padding: const EdgeInsets.symmetric(
        vertical: 6,
        horizontal: McSpacing.xxs,
      ),
      child: _DeveloperTreeRow(
        label: entry.name,
        value: entry.value,
        pointer: '',
        depth: 0,
        isRoot: true,
        revealablePaths: entry.revealablePaths.toSet(),
        revealed: revealed,
        onReveal: onReveal,
        onHide: onHide,
        onCopy: onCopy,
      ),
    );
  }
}

class _DeveloperTreeRow extends StatefulWidget {
  const _DeveloperTreeRow({
    required this.label,
    required this.value,
    required this.pointer,
    required this.depth,
    required this.revealablePaths,
    required this.revealed,
    required this.onReveal,
    required this.onHide,
    required this.onCopy,
    this.isRoot = false,
  });

  final String label;
  final Object? value;
  final String pointer;
  final int depth;
  final bool isRoot;
  final Set<String> revealablePaths;
  final Map<String, String> revealed;
  final ValueChanged<String> onReveal;
  final ValueChanged<String> onHide;
  final ValueChanged<Object?> onCopy;

  @override
  State<_DeveloperTreeRow> createState() => _DeveloperTreeRowState();
}

class _DeveloperTreeRowState extends State<_DeveloperTreeRow> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.isRoot;
  }

  String _childPointer(String key) {
    final escaped = key.replaceAll('~', '~0').replaceAll('/', '~1');
    return '${widget.pointer}/$escaped';
  }

  String _scalarText(Object? value, String pointer) {
    if (widget.revealed.containsKey(pointer)) {
      return widget.revealed[pointer]!;
    }
    if (value is String) return value;
    if (value == null) return 'null';
    if (value is bool || value is num) return value.toString();
    try {
      return const JsonEncoder().convert(value);
    } catch (_) {
      return DeveloperSerializerFallback.unsupported;
    }
  }

  Widget _copyButton(Object? value, String pointer, String label) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: () => widget.onCopy(value),
      child: GestureDetector(
        key: ValueKey('developer_copy_$pointer'),
        excludeFromSemantics: true,
        onTap: () => widget.onCopy(value),
        child: Icon(
          CupertinoIcons.doc_on_doc,
          size: 15,
          color: context.mc.colors.secondaryLabel,
        ),
      ),
    );
  }

  Widget _scalarRow(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final isRevealed = widget.revealed.containsKey(widget.pointer);
    final canReveal = widget.revealablePaths.contains(widget.pointer);
    final shown = isRevealed
        ? widget.revealed[widget.pointer]!
        : _scalarText(widget.value, widget.pointer);
    return Padding(
      padding: EdgeInsets.only(
        left: widget.depth * 12.0 + 8,
        right: 8,
        top: 4,
        bottom: 4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.label.isNotEmpty)
                  Text(
                    '${widget.label}: ',
                    style: McTextStyles.footnote(context).copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.secondaryLabel,
                    ),
                  ),
                SelectableText(
                  shown,
                  key: ValueKey('developer_tree_value_${widget.pointer}'),
                  style: McTextStyles.footnote(context).copyWith(
                    color: isRevealed ? colors.primary : colors.foreground,
                  ),
                ),
              ],
            ),
          ),
          if (canReveal)
            Semantics(
              button: true,
              label: isRevealed ? l10n.developerHide : l10n.developerReveal,
              excludeSemantics: true,
              onTap: isRevealed
                  ? () => widget.onHide(widget.pointer)
                  : () => widget.onReveal(widget.pointer),
              child: GestureDetector(
                key: ValueKey('developer_reveal_${widget.pointer}'),
                excludeFromSemantics: true,
                onTap: isRevealed
                    ? () => widget.onHide(widget.pointer)
                    : () => widget.onReveal(widget.pointer),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: McSpacing.xxs,
                    vertical: 2,
                  ),
                  child: Text(
                    isRevealed ? l10n.developerHide : l10n.developerReveal,
                    style: TextStyle(fontSize: 11.5, color: colors.primary),
                  ),
                ),
              ),
            ),
          const SizedBox(width: McSpacing.xs),
          _copyButton(widget.value, widget.pointer, l10n.developerCopyField),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    final value = widget.value;
    if (value is! Map && value is! List) {
      return _scalarRow(context);
    }
    final l10n = context.l10n;
    final entries = <MapEntry<String, Object?>>[];
    if (value is Map) {
      for (final entry in value.entries) {
        entries.add(MapEntry(entry.key.toString(), entry.value));
      }
    } else if (value is List) {
      for (var i = 0; i < value.length; i++) {
        entries.add(MapEntry('[$i]', value[i]));
      }
    }
    final count = entries.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(
            left: widget.depth * 12.0 + 8,
            right: 8,
            top: 6,
            bottom: 6,
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: l10n.developerTapToExpand,
                  excludeSemantics: true,
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: GestureDetector(
                    key: ValueKey('developer_tree_toggle_${widget.pointer}'),
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Row(
                      children: [
                        Icon(
                          _expanded
                              ? CupertinoIcons.chevron_down
                              : CupertinoIcons.chevron_right,
                          size: 14,
                          color: colors.secondaryLabel,
                        ),
                        const SizedBox(width: McSpacing.xxs),
                        if (widget.label.isNotEmpty)
                          Flexible(
                            child: Text(
                              '${widget.label} ($count)',
                              style: McTextStyles.footnote(context).copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.secondaryLabel,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: McSpacing.xs),
              _copyButton(value, widget.pointer, l10n.developerCopyField),
            ],
          ),
        ),
        if (_expanded)
          for (final entry in entries)
            _DeveloperTreeRow(
              label: value is List ? entry.key : entry.key,
              value: entry.value,
              pointer: _childPointer(
                value is List
                    ? entry.key.replaceAll('[', '').replaceAll(']', '')
                    : entry.key,
              ),
              depth: widget.depth + 1,
              revealablePaths: widget.revealablePaths,
              revealed: widget.revealed,
              onReveal: widget.onReveal,
              onHide: widget.onHide,
              onCopy: widget.onCopy,
            ),
      ],
    );
  }
}
