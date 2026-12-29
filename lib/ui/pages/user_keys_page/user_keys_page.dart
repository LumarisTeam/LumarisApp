import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/utils/app_logger.dart';
import '../../../features/education/services/auth_session_guard.dart';
import '../../../features/education/services/user_key_sync_service.dart';
import '../../../features/mcp/services/mcp_config_generator.dart';
import '../../../features/mcp/services/mcp_probe_service.dart';
import '../../../features/user_keys/key_expiry_reminders.dart';
import '../../../features/user_keys/user_key_client.dart';
import '../../../features/user_keys/user_key_copy_store.dart';
import '../../../features/user_keys/user_key_scope.dart';
import '../../../features/user_keys/user_key_session.dart';
import '../../../l10n/app_localizations.dart';
import '../../../routes/router.dart';
import '../../../state/user_store.dart';
import '../../components/modal_components.dart';
import 'mcp_connection.dart';
import 'user_key_sheets.dart';

/// 尚未得到服务端确认的创建请求。
class _PendingCreation {
  _PendingCreation({required this.request, required this.saveCopy});

  final Map<String, dynamic> request;
  final bool saveCopy;

  /// 本次创建需要的授权数据是否已同步。
  bool synced = false;
}

/// 用户密钥管理页。
///
/// [mcp] 为 true 时是 MCP 页，服务地址、公开配置和连接测试对所有人开放，
/// 只有个人密钥部分需要受支持的账号；否则管理全部授权。
class UserKeysPage extends StatelessWidget {
  const UserKeysPage({
    super.key,
    this.mcp = false,
    this.clientFactory,
    this.probeService,
    this.reminders,
  });

  final bool mcp;

  /// 以下三项供测试注入。
  final Dio Function(String origin)? clientFactory;
  final McpProbeService? probeService;
  final KeyExpiryReminderService? reminders;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    void copy(String text) =>
        _copyToClipboard(context, text, l.copiedToClipboard);

    return McPageScaffold(
      title: mcp ? l.accessKeysMcp : l.accessKeysManage,
      navigationBarStyle: McNavigationBarStyle.compact,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          if (mcp) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: McSpacing.md),
              child: Text(
                l.accessKeysMcpIntro,
                style: McTextStyles.footnote(context),
              ),
            ),
            McpServerSection(onCopy: copy),
          ],
          UserKeysPanel(
            calendar: mcp ? false : null,
            clientFactory: clientFactory,
            probeService: probeService,
            reminders: reminders,
          ),
        ],
      ),
    );
  }
}

Future<void> _copyToClipboard(
  BuildContext context,
  String text,
  String message,
) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) McFeedback.showSuccess(context, message: message);
}

/// 个人密钥的列表与操作，嵌在页面里使用。仅在查看、导入或测试时读取密钥原文。
///
/// [calendar] 为空时管理全部授权，为 false 时只管理 MCP 密钥；为 true 时只管理
/// 日历订阅，并收成一个分组，供课表设置页使用。
class UserKeysPanel extends ConsumerStatefulWidget {
  const UserKeysPanel({
    super.key,
    this.calendar,
    this.clientFactory,
    this.probeService,
    this.reminders,
  });

  final bool? calendar;

  /// 以下三项供测试注入。
  final Dio Function(String origin)? clientFactory;
  final McpProbeService? probeService;
  final KeyExpiryReminderService? reminders;

  @override
  ConsumerState<UserKeysPanel> createState() => _UserKeysPanelState();
}

class _UserKeysPanelState extends ConsumerState<UserKeysPanel> {
  final Set<ModalRoute<Object?>> _sheets = {};
  late final UserKeySessions _sessions;

  /// 账号变化时递增，使之前的操作不再影响界面。
  int _generation = 0;

  /// 每次刷新时递增，只有最近一次刷新可以更新加载和错误状态。
  int _loads = 0;
  // null 自动选择首个可用密钥，空字符串表示用户明确选择匿名测试。
  String? _probeKeyId;
  int _actions = 0;
  _PendingCreation? _pending;

  /// 正在刷新列表。已有的列表此时仍可操作。
  bool _loading = false;

  /// 正在执行用户发起的操作，此时不接受其他操作。
  bool _busy = false;
  bool _needsLogin = false;
  String? _error;

  AppLocalizations get l => AppLocalizations.of(context);

  /// 未加载成功过时为 null，与「没有密钥」区分。
  List<Map<String, dynamic>>? get _allKeys => _sessions.current?.keys;
  List<UserKeyScope>? get _scopes => _sessions.current?.scopes;

  @override
  void initState() {
    super.initState();
    _sessions = ref.read(userKeySessionsProvider)..addListener(_dataChanged);
    AuthSessionGuard.revision.addListener(_identityChanged);
    _loadAfterFrame();
  }

  @override
  void dispose() {
    AuthSessionGuard.revision.removeListener(_identityChanged);
    _sessions.removeListener(_dataChanged);
    // 页面销毁时不能同步改动导航栈，等这一帧结束再收起含有原文的弹窗。
    final sheets = _sheets.toList();
    if (sheets.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close(sheets));
    }
    super.dispose();
  }

  void _dataChanged() => setState(() {});

  void _loadAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  /// 只收起这里打开的弹窗，不动其他页面，然后按新的身份重新加载。
  void _identityChanged() {
    _generation++;
    _close(_sheets.toList());
    setState(() {
      _probeKeyId = null;
      _pending = null;
      _loading = false;
      _busy = false;
      _needsLogin = false;
      _error = null;
    });
    _loadAfterFrame();
  }

  static void _close(List<ModalRoute<Object?>> sheets) {
    for (final route in sheets) {
      if (route.isActive) route.navigator?.removeRoute(route);
    }
  }

  Future<T?> _openSheet<T>({
    required String title,
    required WidgetBuilder content,
  }) async {
    final generation = _generation;
    ModalRoute<Object?>? opened;
    try {
      return await showMcBottomSheet<T>(
        context: context,
        scrollable: true,
        // 平板和桌面没有顶部拖动条，需要自己留出间距。
        contentPadding: EdgeInsets.fromLTRB(
          20,
          McResponsive.isPhone(context) ? 4 : 24,
          20,
          24,
        ),
        builder: (context) {
          if (opened == null && ModalRoute.of(context) != null) {
            final route = opened = ModalRoute.of(context)!;
            _sheets.add(route);
            // 弹窗显示之前账号就已变化。
            if (!mounted || generation != _generation) {
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _close([route]),
              );
            }
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ModalHeader(title: title),
              content(context),
            ],
          );
        },
      );
    } finally {
      _sheets.remove(opened);
    }
  }

  /// 说明后果并请用户确认，关闭弹窗等同于取消。
  Future<bool> _confirm({
    required String action,
    required String message,
    bool destructive = false,
  }) async =>
      await _openSheet<bool>(
        title: action,
        content: (_) => UserKeyConfirmation(
          message: message,
          action: action,
          destructive: destructive,
        ),
      ) ??
      false;

  /// 执行一次操作并维护忙碌与错误状态，返回是否成功。
  Future<bool> _run(
    Future<void> Function(UserKeySession session) action, {
    String Function(Object error)? describe,
  }) async {
    if (_busy || !_isSupported) return false;
    _actions++;
    final generation = _generation;
    bool current() => mounted && generation == _generation;
    setState(() {
      _busy = true;
      _needsLogin = false;
      _error = null;
    });
    try {
      await action(_openSession());
      return current();
    } on UserKeyAccountChanged {
      return false;
    } catch (error) {
      if (current()) {
        setState(() {
          _needsLogin = error is SchoolSessionUnavailable;
          _error = describe?.call(error) ?? _describe(error);
        });
      }
      return false;
    } finally {
      if (current()) setState(() => _busy = false);
    }
  }

  UserKeySession _openSession() =>
      _sessions.open(dioFactory: widget.clientFactory)..client.allowRenewal();

  String _describe(Object error) {
    if (error is SchoolSessionUnavailable) return l.accessKeysSessionExpired;
    final known = switch (UserKeyClient.errorCode(error)) {
      'secret_not_retained' => l.accessKeysLegacyUnavailable,
      'key_decryption_unavailable' => l.accessKeysDecryptionUnavailable,
      'upstream_unavailable' => l.accessKeysUpstreamUnavailable,
      'sync_required' => l.accessKeysSyncRequired,
      'idempotency_conflict' => l.accessKeysCreateConflict,
      'key_inactive' => l.accessKeysInactive,
      _ => null,
    };
    if (known != null) return known;
    if (error is! DioException) return l.accessKeysError;
    final status = error.response?.statusCode;
    if (status == null) return l.mcpErrorNetwork;
    if (status == 429) return l.mcpErrorRateLimited;
    if (status >= 500) return l.mcpErrorServer;
    return l.accessKeysError;
  }

  bool get _isSupported =>
      ref.read(userStoreProvider).isLogin && UserKeyClient.isSupportedAccount;

  /// 写请求后重新核对列表，保留操作本身的错误提示。
  Future<void> _load({bool afterMutation = false}) async {
    if (!_isSupported) return;
    final generation = _generation;
    final load = ++_loads;
    final action = _actions;
    bool current() => mounted && generation == _generation && load == _loads;
    setState(() {
      _loading = true;
      if (afterMutation) return;
      _needsLogin = false;
      _error = null;
    });
    try {
      final session = _openSession();
      await session.refresh(afterMutation: afterMutation);
      final keys = session.keys;
      if (!current() || keys == null) return;
      final user = ref.read(userStoreProvider).userData;
      if (user != null) {
        unawaited(
          ref.read(userKeySyncServiceProvider).rememberKeys(user, keys),
        );
      }
      unawaited(_reconcileReminders(session.client, keys));
    } on UserKeyAccountChanged {
      // 身份变化后会重新加载。
    } catch (error) {
      // 较早发出的后台刷新不能覆盖用户刚刚执行操作的结果。
      if (!current() || action != _actions || _error != null) return;
      setState(() {
        _needsLogin = error is SchoolSessionUnavailable;
        _error = _describe(error);
      });
    } finally {
      if (current()) setState(() => _loading = false);
    }
  }

  /// 在后台核对本机提醒。离开页面不影响排期，只有账号变化才会中止。
  Future<void> _reconcileReminders(
    UserKeyClient client,
    List<Map<String, dynamic>> keys,
  ) async {
    try {
      await (widget.reminders ?? KeyExpiryReminderService.device).reconcile(
        client.origin,
        client.subject!,
        KeyExpiryNotice.fromKeys(keys),
        isCurrent: () => client.isCurrent,
      );
    } catch (error) {
      // 页面上仍会显示到期状态。
      AppLogger.warning('核对密钥到期提醒失败', error: error);
    }
  }

  /// 记录同步时间，并说明 [failed] 中没有更新成功的数据。
  void _recordSync(List<String> failed) {
    final user = ref.read(userStoreProvider).userData;
    if (user != null) {
      ref
          .read(userKeySyncServiceProvider)
          .recordSuccess(user, partial: failed.isNotEmpty);
    }
    if (failed.isNotEmpty) {
      setState(() => _error = l.accessKeysSyncPartial(_labels(failed)));
    }
  }

  String _labels(Iterable<String> scopes) => scopes
      .map(
        (scope) =>
            _scopes
                ?.where((item) => item.scope == scope)
                .firstOrNull
                ?.label(l) ??
            UserKeyScope.labelOf(l, scope),
      )
      .join(l.localeName.startsWith(RegExp('zh|ja')) ? '、' : ', ');

  /// 可以勾选的权限；读取失败时页面显示错误并返回 null。
  Future<List<UserKeyScope>?> _selectableScopes() async {
    if (_scopes == null) {
      await _run((session) async {
        session.scopes = await session.client.scopes();
      });
    }
    return _scopes?.where((scope) => !scope.exclusive).toList();
  }

  Future<void> _create({required bool calendar}) async {
    final generation = _generation;
    final canSaveCopy = await UserKeyCopyStore.supported();
    if (!mounted || generation != _generation) return;
    final scopes = calendar
        ? const <UserKeyScope>[]
        : await _selectableScopes();
    if (scopes == null || !mounted || generation != _generation) return;

    final draft = await _openSheet<UserKeyDraft>(
      title: calendar ? l.accessKeysGenerateLink : l.accessKeysCreate,
      content: (_) => UserKeyForm(
        calendar: calendar,
        scopes: scopes,
        canSaveCopy: canSaveCopy,
      ),
    );
    if (draft == null || !mounted || generation != _generation) return;

    final random = Random.secure();
    _pending = _PendingCreation(
      saveCopy: draft.saveCopy,
      request: {
        'name': draft.name,
        'purpose': draft.purpose,
        'scopes': draft.scopes,
        'expiresInDays': calendar ? 365 : 90,
        'operationId': List.generate(
          16,
          (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join(),
      },
    );
    await _submitPending();
  }

  Future<void> _submitPending() async {
    final pending = _pending;
    if (pending == null) return;
    final generation = _generation;
    final scopes = pending.request['scopes'] as List<String>;
    ({String token, bool savedCopy})? created;

    await _run((session) async {
      final client = session.client;
      if (!pending.synced) {
        final failed = await client.sync(scopes: scopes);
        // 会话由各页面共用，离开页面不会中断请求；此时不能再创建用户看不到的密钥。
        if (!mounted ||
            generation != _generation ||
            ModalRoute.isCurrentOf(context) == false) {
          return;
        }
        pending.synced = true;
        _recordSync(failed);
      }
      final result = await _createKey(client, pending);
      final key = result['key'] as Map<String, dynamic>;
      session.patchKey(key['id'] as String, key);
      if (!mounted || generation != _generation) return;
      _pending = null;
      final token = result['token'] as String?;
      if (token == null) {
        setState(() => _error = l.accessKeysReplayExpired);
        return;
      }
      created = (
        token: token,
        savedCopy:
            pending.saveCopy && await _saveCopy(client, key['id'], token),
      );
    }, describe: _describeCreation);
    if (!mounted || generation != _generation) return;

    // 弹窗显示期间就刷新列表和到期提醒，用户随时可以离开。
    final reload = _load(afterMutation: true);
    if (created case final created?) {
      await _showSecret(
        created.token,
        calendar: scopes.contains(UserKeyScope.calendar),
        savedCopy: created.savedCopy,
      );
    }
    await reload;
  }

  /// 数据快照可能在重试前已被清理，此时补一次同步，沿用同一个操作 ID。
  Future<Map<String, dynamic>> _createKey(
    UserKeyClient client,
    _PendingCreation pending,
  ) async {
    try {
      return await client.createKey(pending.request);
    } on DioException catch (error) {
      if (UserKeyClient.errorCode(error) != 'sync_required') rethrow;
      pending.synced = false;
      await client.sync(scopes: pending.request['scopes'] as List<String>);
      if (!mounted ||
          !client.isCurrent ||
          ModalRoute.isCurrentOf(context) == false) {
        rethrow;
      }
      pending.synced = true;
      return client.createKey(pending.request);
    }
  }

  /// 服务端明确拒绝的请求重试也不会成功，不再保留；结果不明的继续保留。
  String _describeCreation(Object error) {
    final code = UserKeyClient.errorCode(error);
    if (code == 'sync_required') _pending?.synced = false;
    if (code == 'idempotency_conflict') _pending = null;
    if (error is DioException && error.response?.statusCode == 400) {
      _pending = null;
      return l.accessKeysCreateRejected;
    }
    return _describe(error);
  }

  Future<bool> _saveCopy(UserKeyClient client, Object? id, String token) async {
    try {
      await UserKeyCopyStore.save(
        client.origin,
        client.subject!,
        id as String,
        token,
      );
      return true;
    } catch (error) {
      AppLogger.warning('保存本机密钥副本失败', error: error);
      return false;
    }
  }

  Future<void> _showSecret(
    String token, {
    required bool calendar,
    bool savedCopy = false,
    Map<String, dynamic>? metadata,
    bool showGuide = false,
    String? launchError,
  }) {
    // 等待原文期间可能已返回上一页，不能把弹窗显示在其他页面上。
    if (ModalRoute.isCurrentOf(context) == false) return Future.value();
    final origin = _sessions.current!.client.origin;
    return _openSheet<void>(
      title: metadata == null ? l.accessKeysReady : l.accessKeysDetails,
      content: (_) => UserKeySecretView(
        token: token,
        origin: origin,
        calendar: calendar,
        details: metadata == null ? null : _buildDetails(metadata),
        savedCopy: savedCopy,
        probeService: widget.probeService,
        showGuide: showGuide,
        launchError: launchError,
        onCopy: (text, message) => _copyToClipboard(context, text, message),
      ),
    );
  }

  Future<String> _revealToken(UserKeyClient client, String id) async {
    try {
      return await client.reveal(id);
    } on DioException catch (error) {
      if (error.response?.statusCode != 410) rethrow;
      // 服务器只剩摘要时，用本机旧副本补存密文。
      final local = await _readLocalCopy(client, id);
      if (local == null) rethrow;
      await client.restore(id, local);
      return client.reveal(id);
    }
  }

  Future<void> _reveal(Map<String, dynamic> key) async {
    final generation = _generation;
    final id = key['id'] as String;
    String? token;
    await _run((session) async {
      token = await _revealToken(session.client, id);
    });
    if (!mounted || generation != _generation) return;
    // 原文无法取回时仍可查看列表中已有的权限和时间。
    if (token == null) {
      if (_error == null || ModalRoute.isCurrentOf(context) == false) return;
      final error = _error!;
      if (!_needsLogin) setState(() => _error = null);
      await _openSheet<void>(
        title: l.accessKeysDetails,
        content: (sheetContext) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildDetails(key),
            Text(error, style: McTextStyles.footnote(context)),
            McButton.secondary(
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: Text(l.accessKeysDone),
            ),
          ],
        ),
      );
      return;
    }
    await _showSecret(token!, calendar: isCalendarKey(key), metadata: key);
  }

  /// 取得原文后直接唤起系统日历；无法打开时展开手动导入步骤。
  Future<void> _importCalendar(Map<String, dynamic> key) async {
    final generation = _generation;
    final id = key['id'] as String;
    String? token;
    String? origin;
    await _run((session) async {
      origin = session.client.origin;
      token = await _revealToken(session.client, id);
    });
    if (token == null || origin == null || !mounted) return;
    if (generation != _generation) return;

    String? launchError;
    try {
      final opened = await launchUrl(
        calendarFeedUri(origin!, token!).replace(scheme: 'webcal'),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) launchError = l.noCalendarApp;
    } catch (_) {
      // 异常内容可能带有完整链接，不写入日志。
      launchError = l.cannotOpenCalendar;
    }
    if (!mounted || generation != _generation) return;
    if (launchError == null) return;
    await _showSecret(
      token!,
      calendar: true,
      metadata: key,
      showGuide: true,
      launchError: launchError,
    );
  }

  Future<String?> _readLocalCopy(UserKeyClient client, String id) async {
    final reason = l.accessKeysVerify;
    try {
      final subject = client.subject!;
      if (!await UserKeyCopyStore.supported() ||
          !await UserKeyCopyStore.hasCopy(client.origin, subject, id)) {
        return null;
      }
      return await UserKeyCopyStore.read(client.origin, subject, id, reason);
    } catch (_) {
      // 保留服务端返回的说明。
      return null;
    }
  }

  Future<void> _edit(Map<String, dynamic> key) async {
    final generation = _generation;
    bool gone() => !mounted || generation != _generation;
    // 日历密钥的权限固定，失效的密钥也不能再改权限。
    final fixed = isCalendarKey(key) || !isUserKeyActive(key, DateTime.now());
    final scopes = fixed ? const <UserKeyScope>[] : await _selectableScopes();
    if (scopes == null || gone()) return;

    final draft = await _openSheet<UserKeyDraft>(
      title: l.accessKeysEdit,
      content: (_) => UserKeyForm(
        calendar: isCalendarKey(key),
        scopes: scopes,
        editing: key,
      ),
    );
    if (draft == null || gone()) return;

    final before = userKeyScopes(key).toSet();
    final after = draft.scopes.toSet();
    final added = after.difference(before);
    final changes = <String, dynamic>{
      if (draft.name != key['name']) 'name': draft.name,
      if (draft.purpose != (key['purpose'] ?? '')) 'purpose': draft.purpose,
      if (added.isNotEmpty || before.length != after.length)
        'scopes': draft.scopes,
    };
    if (changes.isEmpty) return;
    if (added.isNotEmpty) {
      final confirmed = await _confirm(
        action: l.accessKeysAddPermissions,
        message: l.accessKeysAddPermissionsHint(_labels(added)),
      );
      if (!confirmed || gone()) return;
    }

    var failed = const <String>[];
    final updated = await _run((session) async {
      final client = session.client;
      final id = key['id'] as String;
      session.patchKey(id, await client.updateKey(id, changes));
      // 新增的数据还没有快照，立即抓取一次。
      if (added.isEmpty) return;
      failed = await client.sync();
      if (mounted) _recordSync(failed);
    });
    if (gone()) return;
    await _load(afterMutation: true);
    if (!updated || failed.isNotEmpty) return;
    if (!mounted || generation != _generation) return;
    McFeedback.showSuccess(context, message: l.accessKeysEdited);
  }

  Future<void> _revoke(Map<String, dynamic> key) async {
    final generation = _generation;
    final confirmed = await _confirm(
      action: l.accessKeysRevoke,
      message: '${key['name']}\n${l.accessKeysRevokeHint}',
      destructive: true,
    );
    if (!confirmed || !mounted || generation != _generation) return;

    final id = key['id'] as String;
    final failure = l.accessKeysRevokeFailed(key['name'] as String);
    final revoked = await _run((session) async {
      final client = session.client;
      await client.revoke(id);
      session.patchKey(id, {
        'revokedAt': DateTime.now().toUtc().toIso8601String(),
      });
      // 只有移动端会保存本机副本，其他平台无需打开安全存储。
      if (!UserKeyCopyStore.isPlatformSupported) return;
      try {
        await UserKeyCopyStore.remove(client.origin, client.subject!, id);
      } catch (error) {
        // 授权已经撤销，残留的副本不能再访问数据。
        AppLogger.warning('删除本机密钥副本失败', error: error);
      }
    }, describe: (error) => '$failure\n${_describe(error)}');
    if (!mounted || generation != _generation) return;

    final action = _actions;
    await _load(afterMutation: true);
    if (revoked ||
        !mounted ||
        generation != _generation ||
        action != _actions) {
      return;
    }
    // 请求超时但服务端已经撤销时，以刷新后的列表为准。
    final latest = _allKeys?.where((item) => item['id'] == id).firstOrNull;
    if (latest?['revokedAt'] != null) setState(() => _error = null);
  }

  Future<void> _login() => AppRouter.push<bool>(
    AppRoutes.login,
    extra: {'isOnlyLoginMember': false},
  );

  List<Map<String, dynamic>> get _probeKeys {
    final now = DateTime.now();
    return [
      for (final key in _allKeys ?? const <Map<String, dynamic>>[])
        if (!isCalendarKey(key) && isUserKeyActive(key, now)) key,
    ];
  }

  Future<String> _loadProbeToken(String id) async {
    final session = _openSession();
    void checkKey() {
      if (!mounted || session != _sessions.current || !_isSupported) {
        throw const UserKeyAccountChanged();
      }
      if (!_probeKeys.any((key) => key['id'] == id)) {
        throw StateError('Inactive key');
      }
    }

    checkKey();
    final token = await _revealToken(session.client, id);
    checkKey();
    return McpConfigGenerator.normalizeToken(token) ??
        (throw StateError('Empty key'));
  }

  Widget _buildConnectionTest() {
    final keys = _isSupported ? _probeKeys : const <Map<String, dynamic>>[];
    final selected = _probeKeyId == '' || keys.isEmpty
        ? ''
        : keys.any((key) => key['id'] == _probeKeyId)
        ? _probeKeyId!
        : keys.first['id'] as String;
    final names = <String, int>{};
    for (final key in keys) {
      names.update(key['name'] as String, (n) => n + 1, ifAbsent: () => 1);
    }
    String label(Map<String, dynamic> key) {
      final name = key['name'] as String;
      if (names[name] == 1) return name;
      final id = key['id'] as String;
      return '$name · ${id.substring(max(0, id.length - 6))}';
    }

    return McSection(
      header: Text(l.mcpConnectionSection),
      children: [
        if (keys.isNotEmpty)
          McMenuTile<String>(
            key: ValueKey(('probe-key', _generation)),
            title: Text(l.accessKeysManage),
            items: [
              for (final key in keys)
                McPopoverMenuItem(
                  value: key['id'] as String,
                  label: label(key),
                ),
              McPopoverMenuItem(value: '', label: l.mcpAnonymousTest),
            ],
            selectedValue: selected,
            onSelected: (id) => setState(() => _probeKeyId = id),
          ),
        Padding(
          padding: const EdgeInsets.all(McSpacing.md),
          child: McpConnectionTest(
            key: ValueKey((_generation, selected)),
            probeService: widget.probeService,
            loadToken: selected.isEmpty
                ? null
                : () => _loadProbeToken(selected),
            describeError: _describe,
          ),
        ),
      ],
    );
  }

  String _formatTime(Object? value) {
    final locale = Localizations.localeOf(context).toString();
    final time = value is DateTime ? value : DateTime.parse(value as String);
    return DateFormat.yMd(locale).add_Hm().format(time.toLocal());
  }

  String _statusOf(Map<String, dynamic> key) => key['revokedAt'] != null
      ? l.accessKeysRevoked
      : isUserKeyActive(key, DateTime.now())
      ? l.accessKeysActive
      : l.accessKeysExpired;

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(
      userStoreProvider.select((state) => state.isLogin),
    );
    // 冷启动直接进入本页时，登录态稍后才从本机读出。
    ref.listen<bool>(userStoreProvider.select((state) => state.isLogin), (
      previous,
      next,
    ) {
      if (next && _allKeys == null) _loadAfterFrame();
    });

    if (widget.calendar == true) return _buildCalendar(signedIn: signedIn);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        if (!signedIn)
          McSection(
            header: Text(l.accessKeysPersonal),
            footer: Text(l.accessKeysSignInHint),
            children: [_buildLogin()],
          )
        else if (!UserKeyClient.isSupportedAccount)
          McSection(
            header: Text(l.accessKeysPersonal),
            children: [_buildUnsupported()],
          )
        else ...[
          if (_error != null) McSection(children: _buildError()),
          if (_pending != null)
            McSection(
              footer: Text(l.accessKeysPendingHint),
              children: _buildPending(),
            ),
          _buildKeys(),
          McButton.primary(
            expand: true,
            onPressed: _canCreate ? () => _create(calendar: false) : null,
            child: Text(l.accessKeysCreate),
          ),
        ],
        if (widget.calendar == false) ...[
          McpPublicConfigSection(
            onCopy: (text) =>
                _copyToClipboard(context, text, l.copiedToClipboard),
          ),
          _buildConnectionTest(),
        ],
      ],
    );
  }

  /// 日历订阅只占一个分组，已撤销的链接留在「用户密钥」页查看。
  Widget _buildCalendar({required bool signedIn}) {
    final header = Text(l.calendarSubscription);
    if (!signedIn) {
      return McSection(
        header: header,
        footer: Text('${l.accessKeysCalendarIntro}\n${l.accessKeysSignInHint}'),
        children: [_buildLogin()],
      );
    }
    if (!UserKeyClient.isSupportedAccount) {
      return McSection(header: header, children: [_buildUnsupported()]);
    }

    final keys = _allKeys
        ?.where((key) => isCalendarKey(key) && key['revokedAt'] == null)
        .toList();
    final now = DateTime.now();
    return McSection(
      header: header,
      trailing: _buildCalendarActions(),
      footer: Text(
        _pending != null
            ? l.accessKeysPendingHint
            : keys == null || keys.isEmpty
            ? l.accessKeysCalendarIntro
            : l.accessKeysLogoutHint,
      ),
      children: [
        if (_error != null) ..._buildError(),
        if (_pending != null) ..._buildPending(),
        if (keys == null)
          _buildNotLoaded()
        else ...[
          if (keys.isNotEmpty)
            for (final key in keys) _buildCalendarLink(key, now),
          if (keys.isEmpty)
            McListTile(title: Text(l.accessKeysEmpty), enabled: false)
          else
            for (final key in keys) _buildKey(key),
        ],
      ],
    );
  }

  /// 生成订阅链接与刷新并排在分组标题右侧。
  Widget _buildCalendarActions() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      McSectionAction(
        key: const ValueKey('generate-subscription-link'),
        icon: CupertinoIcons.add,
        label: l.accessKeysGenerateLink,
        onPressed: _canCreate ? () => _create(calendar: true) : null,
      ),
      _buildRefresh(),
    ],
  );

  Widget _buildCalendarLink(Map<String, dynamic> key, DateTime now) {
    final active = isUserKeyActive(key, now);
    return McListTile(
      key: ValueKey('calendar-link-${key['id']}'),
      leading: const Icon(CupertinoIcons.link),
      title: Text(l.subscriptionLink),
      subtitle: Text(key['name'] as String),
      trailing: McButton.secondary(
        key: ValueKey('import-key-${key['id']}'),
        size: McButtonSize.small,
        onPressed: _busy || !active ? null : () => _importCalendar(key),
        child: Text(l.accessKeysImport),
      ),
    );
  }

  Widget _buildLogin() => McListTile(
    leading: const Icon(CupertinoIcons.person_crop_circle),
    title: Text(l.loginEduSystem),
    showChevron: true,
    onTap: _login,
  );

  Widget _buildUnsupported() => McListTile(
    leading: const Icon(CupertinoIcons.info_circle),
    title: Text(l.accessKeysUnsupported),
    titleTextStyle: McTextStyles.subhead(context),
  );

  List<Widget> _buildError() => [
    McListTile(
      leading: Icon(
        CupertinoIcons.exclamationmark_circle_fill,
        color: context.mc.colors.danger,
      ),
      title: Text(_error!),
      titleTextStyle: McTextStyles.subhead(context),
    ),
    _needsLogin
        ? _buildTextAction(l.loginEduSystem, _login)
        : _buildTextAction(l.accessKeysRetry, _busy || _loading ? null : _load),
  ];

  List<Widget> _buildPending() => [
    _buildTextAction(l.accessKeysRetryCreation, _busy ? null : _submitPending),
    _buildTextAction(
      l.accessKeysDiscardCreation,
      _busy
          ? null
          : () {
              setState(() => _pending = null);
              // 请求可能已经生效，刷新后用户能在列表里看到。
              _load();
            },
    ),
  ];

  Widget _buildTextAction(
    String label,
    VoidCallback? onTap, {
    String? subtitle,
  }) => McListTile(
    title: Text(label),
    subtitle: subtitle == null ? null : Text(subtitle),
    enabled: onTap != null,
    titleTextStyle: onTap == null
        ? null
        : TextStyle(color: context.mc.colors.primary),
    onTap: onTap,
  );

  Widget _buildRefresh() => McSectionAction(
    icon: CupertinoIcons.arrow_2_circlepath,
    label: l.accessKeysRefresh,
    loading: _busy || _loading,
    onPressed: _load,
  );

  Widget _buildNotLoaded() => McListTile(
    title: Text(_loading ? l.accessKeysLoading : l.accessKeysNotLoaded),
    enabled: false,
  );

  Widget _buildKeys() {
    final calendar = widget.calendar;
    final keys = _allKeys
        ?.where((key) => calendar == null || isCalendarKey(key) == calendar)
        .toList();
    return McSection(
      header: Text(l.accessKeysPersonal),
      trailing: _buildRefresh(),
      footer: Text(l.accessKeysLogoutHint),
      children: [
        if (keys == null)
          _buildNotLoaded()
        else if (keys.isEmpty)
          McListTile(title: Text(l.accessKeysEmpty), enabled: false)
        else
          for (final key in keys) _buildKey(key),
      ],
    );
  }

  Widget _buildKey(Map<String, dynamic> key) {
    final now = DateTime.now();
    final active = isUserKeyActive(key, now);
    final dueSoon =
        active &&
        KeyExpiryReminderService.dueSoon(
          DateTime.parse(key['expiresAt'] as String),
          now,
        );
    final purpose = key['purpose'] as String? ?? '';
    final generation = _generation;
    final id = key['id'] as String;
    // 长按菜单可能在切换账号或刷新列表后才关闭。
    void run(Future<void> Function(Map<String, dynamic>) action) {
      if (!mounted || generation != _generation || _busy) return;
      final latest = _allKeys?.where((item) => item['id'] == id).firstOrNull;
      if (latest != null) action(latest);
    }

    final tile = McListTile(
      key: ValueKey('view-key-$id'),
      titleTextStyle: McTextStyles.navTitle(context),
      onTap: _busy ? null : () => run(_reveal),
      showChevron: true,
      title: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            key['name'] as String,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (dueSoon)
            McBadge.warning(child: Text(l.accessKeysExpiringSoon))
          else if (active)
            McBadge.success(child: Text(l.accessKeysActive))
          else
            McBadge.neutral(child: Text(_statusOf(key))),
        ],
      ),
      subtitle: purpose.isEmpty ? null : Text(purpose),
    );
    final actions = [
      McSwipeActionItem(
        showLabel: false,
        label: l.accessKeysEdit,
        icon: CupertinoIcons.pencil,
        onPressed: () => run(_edit),
      ),
      if (key['revokedAt'] == null)
        McSwipeActionItem(
          showLabel: false,
          label: l.accessKeysRevoke,
          icon: CupertinoIcons.nosign,
          isDestructive: true,
          onPressed: () => run(_revoke),
        ),
    ];
    return McSwipeAction(
      key: ValueKey((generation, id)),
      enabled: !_busy,
      borderRadius: BorderRadius.zero,
      actionWidth: 64,
      rightActions: actions,
      child: McPopoverMenu<VoidCallback>(
        enabled: !_busy,
        openOnTap: false,
        openOnLongPress: true,
        liftChild: true,
        offset: const Offset(0, 14),
        showCheckmark: false,
        width: 250,
        items: [
          McPopoverMenuItem(
            value: () => run(_reveal),
            label: l.accessKeysViewCopy,
            icon: CupertinoIcons.eye,
          ),
          for (final action in actions)
            McPopoverMenuItem(
              value: action.onPressed,
              label: action.label,
              icon: action.icon,
              isDestructive: action.isDestructive,
            ),
        ],
        onSelected: (action) => action(),
        // 浮起的副本在根 Overlay 中，无法沿用原分组绘制的卡片背景。
        child: Builder(
          builder: (context) {
            if (context.findAncestorWidgetOfExactType<McSwipeAction>() !=
                null) {
              return tile;
            }
            final theme = context.mc;
            return DecoratedBox(
              key: ValueKey('key-preview-$id'),
              decoration: ShapeDecoration(
                color: theme.card,
                shape: theme.cardShape(),
                shadows: theme.cardShadow,
              ),
              child: tile,
            );
          },
        ),
      ),
    );
  }

  Widget _buildDetails(Map<String, dynamic> key) {
    final lastUsed = key['lastUsedAt'];
    final permissions = _labels(userKeyScopes(key));
    final footnote = McTextStyles.footnote(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(
          key['name'] as String,
          style: McTextStyles.navTitle(
            context,
          ).copyWith(fontWeight: FontWeight.w600),
        ),
        if (!isUserKeyActive(key, DateTime.now()))
          Text(
            _statusOf(key),
            style: footnote.copyWith(color: context.mc.colors.danger),
          ),
        if (permissions.isNotEmpty) ...[
          Text(l.accessKeysPermissions, style: footnote),
          Text(permissions, style: McTextStyles.subhead(context)),
        ],
        Text(
          '${l.accessKeysExpires} ${_formatTime(key['expiresAt'])}',
          style: footnote,
        ),
        Text(
          '${l.accessKeysLastUsed} ${lastUsed == null ? l.accessKeysNever : _formatTime(lastUsed)}',
          style: footnote,
        ),
        const SizedBox(height: 6),
      ],
    );
  }

  bool get _canCreate => !_busy && _pending == null;
}
