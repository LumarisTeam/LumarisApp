import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/mcp/mcp_constants.dart';
import '../../../features/mcp/models/mcp_probe_result.dart';
import '../../../features/mcp/services/mcp_config_generator.dart';
import '../../../features/mcp/services/mcp_probe_service.dart';

/// 等宽文本（配置、诊断信息）的统一样式。
TextStyle _monoStyle(BuildContext context, Color color) => McTextStyles.label(
  context,
).copyWith(fontFamily: 'monospace', height: 1.5, color: color);

/// 服务地址与协议，任何人都可以查看。
class McpServerSection extends StatelessWidget {
  const McpServerSection({super.key, required this.onCopy});

  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return McSection(
      header: Text(l10n.mcpServerSection),
      children: [
        McListTile(
          leading: const Icon(CupertinoIcons.link),
          title: Text(l10n.mcpServerAddress),
          subtitle: const SelectableText(
            McpConstants.endpoint,
            style: TextStyle(fontFamily: 'monospace'),
          ),
          trailing: Tooltip(
            message: l10n.copyTooltip,
            child: McButton.ghost(
              padding: const EdgeInsets.all(13),
              onPressed: () => onCopy(McpConstants.endpoint),
              child: Icon(
                CupertinoIcons.doc_on_doc,
                size: 18,
                color: context.mc.colors.secondaryLabel,
              ),
            ),
          ),
        ),
        const McListTile(
          leading: Icon(CupertinoIcons.arrow_2_circlepath),
          title: Text('Streamable HTTP · POST'),
          subtitle: Text(
            'MCP ${McpConstants.protocolVersion}',
            style: TextStyle(fontFamily: 'monospace'),
          ),
        ),
      ],
    );
  }
}

/// 不带密钥的客户端配置，只能访问公开信息。
class McpPublicConfigSection extends StatefulWidget {
  const McpPublicConfigSection({super.key, required this.onCopy});

  final ValueChanged<String> onCopy;

  @override
  State<McpPublicConfigSection> createState() => _McpPublicConfigSectionState();
}

class _McpPublicConfigSectionState extends State<McpPublicConfigSection> {
  bool _cli = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final config = _cli
        ? McpConfigGenerator.buildClaudeCodeCommand(null)
        : McpConfigGenerator.buildJson(null);

    return McSection(
      header: Text(l10n.mcpConfigSection),
      footer: Text(l10n.accessKeysPublicHint),
      children: [
        Padding(
          padding: const EdgeInsets.all(McSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.mcpConfigSubtitle,
                style: McTextStyles.footnote(context),
              ),
              const SizedBox(height: McSpacing.sm),
              McSegmentedControl<bool>(
                groupValue: _cli,
                onValueChanged: (value) => setState(() => _cli = value ?? _cli),
                children: const {
                  false: Padding(
                    padding: EdgeInsets.symmetric(vertical: 7),
                    child: Text('JSON'),
                  ),
                  true: Padding(
                    padding: EdgeInsets.symmetric(vertical: 7),
                    child: Text('Claude Code'),
                  ),
                },
              ),
              const SizedBox(height: McSpacing.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(McRadii.md),
                child: ColoredBox(
                  color: colors.surfaceRaised,
                  // 长行横向滚动而不是折行。
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: McSpacing.sm,
                    ),
                    child: SelectableText(
                      config,
                      style: _monoStyle(context, colors.label),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: McSpacing.sm),
              McButton.secondary(
                expand: true,
                icon: const Icon(CupertinoIcons.doc_on_doc),
                onPressed: () => widget.onCopy(config),
                child: Text(_cli ? l10n.mcpCopyCli : l10n.mcpCopyJson),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 测试连接并就地显示结果；在开始测试时按需读取用户密钥。
class McpConnectionTest extends StatefulWidget {
  const McpConnectionTest({
    super.key,
    this.token,
    this.probeService,
    this.loadToken,
    this.describeError,
  }) : assert(token == null || loadToken == null);

  final Future<String> Function()? loadToken;
  final String Function(Object)? describeError;

  final String? token;
  final McpProbeService? probeService;

  @override
  State<McpConnectionTest> createState() => _McpConnectionTestState();
}

class _McpConnectionTestState extends State<McpConnectionTest> {
  late final McpProbeService _probe = widget.probeService ?? McpProbeService();
  bool _testing = false;
  McpProbeResult? _result;
  String? _error;

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _result = null;
      _error = null;
    });
    try {
      final token = await widget.loadToken?.call() ?? widget.token;
      if (!mounted) return;
      final result = await _probe.probe(token: token);
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              widget.describeError?.call(error) ?? context.l10n.mcpErrorNetwork,
        );
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        McButton.secondary(
          expand: true,
          loading: _testing,
          onPressed: _testing ? null : _test,
          child: Text(_testing ? l10n.mcpTesting : l10n.mcpTestConnection),
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 14),
          Text(error, style: TextStyle(color: context.mc.colors.danger)),
        ],
        if (result != null) ...[
          const SizedBox(height: 14),
          _ProbeResult(result: result),
        ],
      ],
    );
  }
}

class _ProbeResult extends StatelessWidget {
  const _ProbeResult({required this.result});

  final McpProbeResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final failure = result.failure;
    final detail = failure == null ? _serverSummary : result.detail ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              failure == null
                  ? CupertinoIcons.checkmark_circle_fill
                  : CupertinoIcons.exclamationmark_circle_fill,
              size: 18,
              color: failure == null ? colors.success : colors.danger,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                failure == null
                    ? l10n.mcpTestSuccess
                    : switch (failure) {
                        McpProbeFailure.unauthorized ||
                        McpProbeFailure.forbidden => l10n.mcpErrorAuth,
                        McpProbeFailure.rateLimited => l10n.mcpErrorRateLimited,
                        McpProbeFailure.network => l10n.mcpErrorNetwork,
                        McpProbeFailure.server => l10n.mcpErrorServer,
                        McpProbeFailure.protocol ||
                        McpProbeFailure.unexpected => l10n.mcpErrorProtocol,
                      },
                style: McTextStyles.muted(
                  context,
                ).copyWith(fontWeight: FontWeight.w600, color: colors.label),
              ),
            ),
          ],
        ),
        if (detail.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 28, top: McSpacing.xxs),
            child: Text(
              detail,
              style: _monoStyle(context, colors.secondaryLabel),
            ),
          ),
        if (failure == null) ...[
          const SizedBox(height: McSpacing.sm),
          Text(
            l10n.mcpToolCount(result.tools.length),
            style: McTextStyles.muted(
              context,
            ).copyWith(fontWeight: FontWeight.w600, color: colors.label),
          ),
          for (final tool in result.tools) ...[
            const SizedBox(height: McSpacing.xs),
            Text(tool.name, style: _monoStyle(context, colors.label)),
            if (tool.description.isNotEmpty)
              Text(tool.description, style: McTextStyles.footnote(context)),
          ],
        ],
      ],
    );
  }

  String get _serverSummary => [
    [
      result.serverName,
      result.serverVersion,
    ].where((part) => part.isNotEmpty).join(' '),
    if (result.protocolVersion.isNotEmpty) 'MCP ${result.protocolVersion}',
  ].where((part) => part.isNotEmpty).join(' · ');
}
