import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/mcp/services/mcp_config_generator.dart';
import '../../../features/mcp/services/mcp_probe_service.dart';
import '../../../features/user_keys/user_key_check_row.dart';
import '../../../features/user_keys/user_key_scope.dart';
import 'mcp_connection.dart';

/// 日历订阅地址；密钥就是查询串中的凭证。
Uri calendarFeedUri(String origin, String token) => Uri.parse(
  origin,
).replace(path: '/v1/calendar/feed.ics', queryParameters: {'token': token});

/// 创建或修改密钥时用户确认的内容。
typedef UserKeyDraft = ({
  String name,
  String purpose,
  List<String> scopes,
  bool saveCopy,
});

/// 创建或修改密钥的表单，确认后以 [UserKeyDraft] 关闭弹窗。
///
/// [scopes] 为空时权限固定，用于日历订阅。
class UserKeyForm extends StatefulWidget {
  const UserKeyForm({
    super.key,
    required this.calendar,
    this.scopes = const [],
    this.canSaveCopy = false,
    this.editing,
  });

  final bool calendar;
  final List<UserKeyScope> scopes;
  final bool canSaveCopy;

  /// 正在修改的密钥；为 null 时是创建。
  final Map<String, dynamic>? editing;

  @override
  State<UserKeyForm> createState() => _UserKeyFormState();
}

class _UserKeyFormState extends State<UserKeyForm> {
  /// 与服务端一致，按 UTF-16 长度计算。
  static const int _maxNameLength = 80;
  static const int _maxPurposeLength = 200;

  TextEditingController? _name;
  late final TextEditingController _purpose = TextEditingController(
    text: widget.editing?['purpose'] as String? ?? '',
  );
  late Set<String> _selected = _initialScopes();
  bool _saveCopy = false;

  Set<String> _initialScopes() {
    if (widget.editing case final key?) return userKeyScopes(key).toSet();
    if (widget.calendar) return {UserKeyScope.calendar};
    // 默认只勾选最常用的两项，其余由用户主动选择。
    return {
      for (final scope in widget.scopes)
        if (scope.scope == UserKeyScope.courses ||
            scope.scope == UserKeyScope.exams)
          scope.scope,
    };
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _name ??= TextEditingController(
      text:
          widget.editing?['name'] as String? ??
          (widget.calendar ? context.l10n.accessKeysCalendar : 'MCP'),
    );
  }

  @override
  void dispose() {
    _name?.dispose();
    _purpose.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop<UserKeyDraft>((
    name: _name!.text.trim(),
    purpose: _purpose.text.trim(),
    scopes: _selected.toList()..sort(),
    saveCopy: _saveCopy,
  ));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final creating = widget.editing == null;
    final name = _name!.text.trim();
    final valid =
        name.isNotEmpty &&
        name.length <= _maxNameLength &&
        _purpose.text.trim().length <= _maxPurposeLength &&
        _selected.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        McField.text(
          key: const ValueKey('key-name'),
          controller: _name,
          label: l10n.accessKeysName,
          onChanged: (_) => setState(() {}),
          validator: (value) => (value ?? '').trim().length > _maxNameLength
              ? l10n.accessKeysNameTooLong
              : null,
        ),
        const SizedBox(height: 8),
        McField.text(
          key: const ValueKey('key-purpose'),
          controller: _purpose,
          label: l10n.accessKeysPurpose,
          onChanged: (_) => setState(() {}),
          validator: (value) => (value ?? '').trim().length > _maxPurposeLength
              ? l10n.accessKeysPurposeTooLong
              : null,
        ),
        Text(l10n.accessKeysPurposeHint, style: McTextStyles.footnote(context)),
        const SizedBox(height: 12),
        if (widget.scopes.isNotEmpty) ...[
          Text(
            l10n.accessKeysPermissions,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          for (final scope in widget.scopes)
            UserKeyCheckRow(
              key: ValueKey('scope-${scope.scope}'),
              label: scope.label(l10n),
              hint: scope.sensitive ? l10n.accessKeysSensitive : null,
              value: _selected.contains(scope.scope),
              onChanged: (value) => setState(
                () => _selected = UserKeyScope.toggle(
                  widget.scopes,
                  _selected,
                  scope,
                  value,
                ),
              ),
            ),
          const SizedBox(height: 8),
        ],
        if (widget.canSaveCopy)
          UserKeyCheckRow(
            label: l10n.accessKeysSaveCopy,
            hint: l10n.accessKeysSaveCopyHint,
            value: _saveCopy,
            onChanged: (value) => setState(() => _saveCopy = value),
          ),
        if (creating) ...[
          const SizedBox(height: 8),
          Text(
            widget.calendar
                ? l10n.accessKeysCalendarConsent
                : l10n.accessKeysMcpConsent,
            style: McTextStyles.footnote(context),
          ),
        ],
        const SizedBox(height: 18),
        McButton.primary(
          expand: true,
          onPressed: valid ? _submit : null,
          child: Text(
            creating ? l10n.accessKeysGenerate : l10n.accessKeysEditSave,
          ),
        ),
        const SizedBox(height: 10),
        McButton.secondary(
          expand: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}

/// 密钥详情：默认遮挡原文，提供复制、添加日历和测试连接。
class UserKeySecretView extends StatefulWidget {
  const UserKeySecretView({
    super.key,
    required this.token,
    required this.origin,
    required this.calendar,
    required this.onCopy,
    this.name,
    this.status,
    this.savedCopy = false,
    this.probeService,
    this.showGuide = false,
    this.launchError,
  });

  final String token;
  final String origin;

  /// 日历订阅显示链接，其余显示 MCP 配置。
  final bool calendar;
  final void Function(String text, String message) onCopy;
  final String? name;

  /// 密钥已失效时的说明。
  final String? status;
  final bool savedCopy;
  final McpProbeService? probeService;

  /// 直接展开手动导入步骤，并说明之前打开日历失败。
  final bool showGuide;
  final String? launchError;

  @override
  State<UserKeySecretView> createState() => _UserKeySecretViewState();
}

class _UserKeySecretViewState extends State<UserKeySecretView> {
  bool _visible = false;
  late bool _showGuide = widget.showGuide || widget.launchError != null;
  late String? _launchError = widget.launchError;

  Uri get _feed => calendarFeedUri(widget.origin, widget.token);

  Future<void> _openCalendar() async {
    final l10n = context.l10n;
    String? error;
    try {
      final opened = await launchUrl(
        _feed.replace(scheme: 'webcal'),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) error = l10n.noCalendarApp;
    } catch (_) {
      // 异常内容可能带有完整链接，不写入日志。
      error = l10n.cannotOpenCalendar;
    }
    if (!mounted) return;
    setState(() {
      _launchError = error;
      if (error != null) _showGuide = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final footnote = McTextStyles.footnote(context);
    final launchError = _launchError;
    const gap = SizedBox(height: 10);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.name case final name?) Text(name),
        if (widget.status case final status?)
          Text(status, style: footnote.copyWith(color: colors.danger)),
        Text(l10n.accessKeysCloudAvailable, style: footnote),
        if (widget.savedCopy)
          Text(l10n.accessKeysSaveCopyHint, style: footnote),
        const SizedBox(height: 14),
        SelectableText(
          _visible ? widget.token : '••••••••••••••••',
          key: const ValueKey('key-secret-value'),
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            color: colors.label,
          ),
        ),
        McButton.ghost(
          onPressed: () => setState(() => _visible = !_visible),
          child: Text(
            _visible ? l10n.accessKeysHideSecret : l10n.accessKeysShowSecret,
          ),
        ),
        McButton.secondary(
          expand: true,
          onPressed: () => widget.onCopy(widget.token, l10n.copiedToClipboard),
          child: Text(l10n.accessKeysCopySecret),
        ),
        gap,
        if (widget.calendar) ...[
          McButton.secondary(
            expand: true,
            onPressed: _openCalendar,
            child: Text(l10n.accessKeysOpenCalendar),
          ),
          gap,
          if (launchError != null) ...[
            Text(launchError, style: footnote.copyWith(color: colors.danger)),
            gap,
          ],
          // 说明的最后一步是粘贴链接，紧接着就是复制按钮。
          if (_showGuide) ...[
            Text(
              [
                l10n.calendarGuidanceStep1,
                l10n.calendarGuidanceStep2,
                l10n.calendarGuidanceStep3,
                l10n.calendarGuidanceStep4,
              ].join('\n'),
              style: footnote,
            ),
            gap,
          ],
          McButton.secondary(
            expand: true,
            onPressed: () =>
                widget.onCopy(_feed.toString(), l10n.linkCopiedToClipboard),
            child: Text(l10n.accessKeysCopyLink),
          ),
          if (_showGuide) ...[
            gap,
            Text(l10n.calendarGuidanceNote, style: footnote),
          ] else
            McButton.ghost(
              onPressed: () => setState(() => _showGuide = true),
              child: Text(l10n.howToImport),
            ),
        ] else ...[
          McButton.secondary(
            expand: true,
            onPressed: () => widget.onCopy(
              McpConfigGenerator.buildJson(widget.token),
              l10n.copiedToClipboard,
            ),
            child: Text(l10n.accessKeysCopyConfig),
          ),
          gap,
          McButton.secondary(
            expand: true,
            onPressed: () => widget.onCopy(
              McpConfigGenerator.buildClaudeCodeCommand(widget.token),
              l10n.copiedToClipboard,
            ),
            child: Text(l10n.mcpCopyCli),
          ),
          gap,
          McpConnectionTest(
            token: widget.token,
            probeService: widget.probeService,
          ),
        ],
        const SizedBox(height: 18),
        McButton.primary(
          expand: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.accessKeysDone),
        ),
      ],
    );
  }
}

/// 执行前的确认，确认后以 true 关闭弹窗。
class UserKeyConfirmation extends StatelessWidget {
  const UserKeyConfirmation({
    super.key,
    required this.message,
    required this.action,
    this.destructive = false,
  });

  final String message;
  final String action;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final button = destructive ? McButton.danger : McButton.primary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(message, style: const TextStyle(fontSize: 15)),
        const SizedBox(height: 18),
        button(
          expand: true,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(action),
        ),
        const SizedBox(height: 10),
        McButton.secondary(
          expand: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(context.l10n.cancel),
        ),
      ],
    );
  }
}
