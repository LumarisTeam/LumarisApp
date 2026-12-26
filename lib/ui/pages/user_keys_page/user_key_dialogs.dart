import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/mcp/services/mcp_config_generator.dart';
import '../../../features/mcp/services/mcp_probe_service.dart';
import '../../../features/user_keys/user_key_check_row.dart';
import 'mcp_connection.dart';

/// 创建密钥时用户确认的内容。
typedef UserKeyDraft = ({String name, List<String> scopes, bool saveCopy});

/// 创建密钥的表单，确认后以 [UserKeyDraft] 关闭弹窗。
class UserKeyCreateForm extends StatefulWidget {
  const UserKeyCreateForm({
    super.key,
    required this.calendar,
    required this.canSaveCopy,
  });

  final bool calendar;
  final bool canSaveCopy;

  @override
  State<UserKeyCreateForm> createState() => _UserKeyCreateFormState();
}

class _UserKeyCreateFormState extends State<UserKeyCreateForm> {
  /// 与服务端一致，按 UTF-16 长度计算。
  static const int _maxNameLength = 80;

  TextEditingController? _name;
  bool _course = true;
  bool _exam = true;
  bool _saveCopy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _name ??= TextEditingController(
      text: widget.calendar ? context.l10n.accessKeysCalendar : 'MCP',
    );
  }

  @override
  void dispose() {
    _name?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = _name!.text.trim();
    final valid =
        name.isNotEmpty &&
        name.length <= _maxNameLength &&
        (widget.calendar || _course || _exam);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        McField.text(
          controller: _name,
          label: l10n.accessKeysName,
          onChanged: (_) => setState(() {}),
          validator: (value) => (value ?? '').trim().length > _maxNameLength
              ? l10n.accessKeysNameTooLong
              : null,
        ),
        const SizedBox(height: 8),
        if (!widget.calendar) ...[
          UserKeyCheckRow(
            label: l10n.accessKeysCourses,
            value: _course,
            onChanged: (value) => setState(() => _course = value),
          ),
          UserKeyCheckRow(
            label: l10n.accessKeysExams,
            value: _exam,
            onChanged: (value) => setState(() => _exam = value),
          ),
        ],
        if (widget.canSaveCopy)
          UserKeyCheckRow(
            label: l10n.accessKeysSaveCopy,
            hint: l10n.accessKeysSaveCopyHint,
            value: _saveCopy,
            onChanged: (value) => setState(() => _saveCopy = value),
          ),
        const SizedBox(height: 8),
        Text(
          widget.calendar
              ? l10n.accessKeysCalendarConsent
              : l10n.accessKeysMcpConsent,
          style: McTextStyles.footnote(context),
        ),
        const SizedBox(height: 18),
        McButton.primary(
          expand: true,
          onPressed: valid
              ? () => Navigator.of(context).pop<UserKeyDraft>((
                  name: name,
                  scopes: widget.calendar
                      ? const ['calendar:read']
                      : [if (_course) 'courses:read', if (_exam) 'exams:read'],
                  saveCopy: _saveCopy,
                ))
              : null,
          child: Text(l10n.accessKeysGenerate),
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
    required this.onCopy,
    this.name,
    this.status,
    this.savedCopy = false,
    this.probeService,
  });

  final String token;
  final String origin;
  final void Function(String text, String message) onCopy;
  final String? name;

  /// 密钥已失效时的说明。
  final String? status;
  final bool savedCopy;
  final McpProbeService? probeService;

  @override
  State<UserKeySecretView> createState() => _UserKeySecretViewState();
}

class _UserKeySecretViewState extends State<UserKeySecretView> {
  bool _visible = false;
  bool _showGuide = false;
  String? _launchError;

  bool get _calendar => widget.token.startsWith('lum_cal_');

  Uri get _feed => Uri.parse(widget.origin).replace(
    path: '/v1/calendar/feed.ics',
    queryParameters: {'token': widget.token},
  );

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
        if (_calendar) ...[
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
      ],
    );
  }
}
