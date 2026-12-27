import 'dart:async';
import 'dart:math';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/app_logger.dart';
import '../../../features/education/services/auth_session_guard.dart';
import '../../../features/education/services/user_key_sync_service.dart';
import '../../../features/mcp/services/mcp_probe_service.dart';
import '../../../features/user_keys/key_expiry_reminders.dart';
import '../../../features/user_keys/user_key_client.dart';
import '../../../features/user_keys/user_key_copy_store.dart';
import '../../../features/user_keys/user_key_scope.dart';
import '../../../l10n/app_localizations.dart';
import '../../../routes/router.dart';
import '../../../state/user_store.dart';
import 'mcp_connection.dart';
import 'user_key_dialogs.dart';

/// 尚未得到服务端确认的创建请求。
class _PendingCreation {
  _PendingCreation({required this.request, required this.saveCopy});

  final Map<String, dynamic> request;
  final bool saveCopy;

  /// 本次创建需要的共享数据是否已同步。
  bool synced = false;
}

/// 用户密钥管理。密钥原文只存在于本页打开的弹窗中。
///
/// [calendar] 为空时显示全部授权；为 false 时是 MCP 页，服务地址、公开配置和
/// 连接测试对所有人开放，只有个人密钥部分需要受支持的账号。
class UserKeysPage extends ConsumerStatefulWidget {
  const UserKeysPage({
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
  ConsumerState<UserKeysPage> createState() => _UserKeysPageState();
}

class _UserKeysPageState extends ConsumerState<UserKeysPage> {
  final Set<ModalRoute<Object?>> _dialogs = {};
  UserKeyClient? _client;

  /// 账号变化时递增，使之前的操作不再影响界面。
  int _generation = 0;

  /// 未加载成功时为 null，与「没有密钥」区分。
  List<Map<String, dynamic>>? _allKeys;
  List<UserKeySyncStatus>? _syncStatus;

  /// 服务端的权限目录，首次创建或修改时读取。
  List<UserKeyScope>? _scopes;
  _PendingCreation? _pending;
  bool _busy = false;
  bool _needsLogin = false;
  String? _error;

  AppLocalizations get l => AppLocalizations.of(context);

  @override
  void initState() {
    super.initState();
    AuthSessionGuard.revision.addListener(_identityChanged);
    _loadAfterFrame();
  }

  @override
  void dispose() {
    AuthSessionGuard.revision.removeListener(_identityChanged);
    _client?.close();
    // 页面销毁时不能同步改动导航栈，等这一帧结束再收起含有原文的弹窗。
    final dialogs = _dialogs.toList();
    if (dialogs.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close(dialogs));
    }
    super.dispose();
  }

  void _loadAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  /// 只收起本页打开的弹窗，不动其他页面，然后按新的身份重新加载。
  void _identityChanged() {
    _generation++;
    _client?.close();
    _client = null;
    _close(_dialogs.toList());
    setState(() {
      _allKeys = null;
      _syncStatus = null;
      _scopes = null;
      _pending = null;
      _busy = false;
      _needsLogin = false;
      _error = null;
    });
    _loadAfterFrame();
  }

  static void _close(List<ModalRoute<Object?>> dialogs) {
    for (final route in dialogs) {
      if (route.isActive) route.navigator?.removeRoute(route);
    }
  }

  Future<T?> _openDialog<T>({
    required String title,
    required WidgetBuilder content,
    List<McDialogAction<T>> actions = const [],
  }) async {
    final generation = _generation;
    ModalRoute<Object?>? opened;
    try {
      return await showMcDialog<T>(
        context: context,
        title: title,
        actions: actions,
        content: Builder(
          builder: (context) {
            if (opened == null && ModalRoute.of(context) != null) {
              final route = opened = ModalRoute.of(context)!;
              _dialogs.add(route);
              // 弹窗显示之前账号就已变化。
              if (!mounted || generation != _generation) {
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _close([route]),
                );
              }
            }
            return content(context);
          },
        ),
      );
    } finally {
      _dialogs.remove(opened);
    }
  }

  /// 执行一次操作并维护忙碌与错误状态，返回是否成功。
  Future<bool> _run(
    Future<void> Function(UserKeyClient client) action, {
    String Function(Object error)? describe,
  }) async {
    if (_busy || !_isSupported) return false;
    final generation = _generation;
    bool current() => mounted && generation == _generation;
    setState(() {
      _busy = true;
      _needsLogin = false;
      _error = null;
    });
    try {
      final client = _client ??= UserKeyClient.create(
        dioFactory: widget.clientFactory,
      );
      await action(client..allowRenewal());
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

  Future<void> _load() => _run((client) async {
    final keys = await client.keys();
    if (!mounted) return;
    setState(() => _allKeys = keys);
    final user = ref.read(userStoreProvider).userData;
    if (user != null) {
      unawaited(ref.read(userKeySyncServiceProvider).rememberKeys(user, keys));
    }
    unawaited(_reconcileReminders(client, keys));
    final status = await client.syncStatus();
    if (mounted) setState(() => _syncStatus = status);
  });

  /// 重新加载，但保留操作本身的错误提示。
  Future<void> _reloadKeepingError() async {
    final generation = _generation;
    final error = _error;
    final needsLogin = _needsLogin;
    await _load();
    if (error == null || !mounted || generation != _generation) return;
    setState(() {
      _error = error;
      _needsLogin = needsLogin;
    });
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

  Future<void> _sync() async {
    var failed = const <String>[];
    final synced = await _run((client) async {
      failed = await client.sync();
      final status = await client.syncStatus();
      if (mounted) setState(() => _syncStatus = status);
    });
    if (!synced || !mounted) return;
    _recordSync(failed);
    if (failed.isNotEmpty) return;
    McFeedback.showSuccess(context, message: l.accessKeysSyncDone);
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
      await _run((client) async {
        final scopes = await client.scopes();
        if (mounted) setState(() => _scopes = scopes);
      });
    }
    return _scopes?.where((scope) => !scope.exclusive).toList();
  }

  Future<void> _create() async {
    final generation = _generation;
    final calendar = widget.calendar == true;
    final canSaveCopy = await UserKeyCopyStore.supported();
    final scopes = calendar
        ? const <UserKeyScope>[]
        : await _selectableScopes();
    if (scopes == null || !mounted || generation != _generation) return;

    final draft = await _openDialog<UserKeyDraft>(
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

    await _run((client) async {
      if (!pending.synced) {
        final failed = await client.sync(scopes: scopes);
        pending.synced = true;
        if (mounted) _recordSync(failed);
      }
      final result = await _createKey(client, pending);
      if (!mounted) return;
      _pending = null;
      final token = result['token'] as String?;
      if (token == null) {
        setState(() => _error = l.accessKeysReplayExpired);
        return;
      }
      created = (
        token: token,
        savedCopy:
            pending.saveCopy &&
            await _saveCopy(client, (result['key'] as Map)['id'], token),
      );
    }, describe: _describeCreation);
    if (!mounted || generation != _generation) return;

    // 弹窗显示期间就刷新列表和到期提醒，用户随时可以离开。
    final reload = _reloadKeepingError();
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
  }) => _openDialog<void>(
    title: metadata == null ? l.accessKeysReady : l.accessKeysDetails,
    content: (_) => UserKeySecretView(
      token: token,
      origin: _client!.origin,
      calendar: calendar,
      name: metadata?['name'] as String?,
      status: metadata == null || isUserKeyActive(metadata, DateTime.now())
          ? null
          : _statusOf(metadata),
      savedCopy: savedCopy,
      probeService: widget.probeService,
      onCopy: _copy,
    ),
    actions: [McDialogAction(label: l.accessKeysDone, isDefaultAction: true)],
  );

  Future<void> _copy(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) McFeedback.showSuccess(context, message: message);
  }

  Future<void> _reveal(Map<String, dynamic> key) async {
    final generation = _generation;
    final id = key['id'] as String;
    String? token;
    await _run((client) async {
      try {
        token = await client.reveal(id);
      } on DioException catch (error) {
        if (error.response?.statusCode != 410) rethrow;
        // 服务器只剩摘要时，用本机旧副本补存密文。
        final local = await _readLocalCopy(client, id);
        if (local == null) rethrow;
        await client.restore(id, local);
        token = await client.reveal(id);
      }
    });
    if (token == null || !mounted || generation != _generation) return;
    await _showSecret(token!, calendar: isCalendarKey(key), metadata: key);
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

    final draft = await _openDialog<UserKeyDraft>(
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
      final confirmed = await _openDialog<bool>(
        title: l.accessKeysAddPermissions,
        content: (context) => Text(
          l.accessKeysAddPermissionsHint(_labels(added)),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15),
        ),
        actions: [
          McDialogAction(label: l.cancel, value: false),
          McDialogAction(
            label: l.accessKeysAddPermissions,
            value: true,
            isDefaultAction: true,
          ),
        ],
      );
      if (confirmed != true || gone()) return;
    }

    var failed = const <String>[];
    final updated = await _run((client) async {
      await client.updateKey(key['id'] as String, changes);
      // 新增的数据还没有快照，立即抓取一次。
      if (added.isEmpty) return;
      failed = await client.sync();
      if (mounted) _recordSync(failed);
    });
    if (gone()) return;
    await _reloadKeepingError();
    if (!updated || failed.isNotEmpty) return;
    if (!mounted || generation != _generation) return;
    McFeedback.showSuccess(context, message: l.accessKeysEdited);
  }

  Future<void> _revoke(Map<String, dynamic> key) async {
    final generation = _generation;
    final confirmed = await _openDialog<bool>(
      title: l.accessKeysRevoke,
      content: (context) => Text(
        '${key['name']}\n${l.accessKeysRevokeHint}',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 15),
      ),
      actions: [
        McDialogAction(label: l.cancel, value: false),
        McDialogAction(
          label: l.accessKeysRevoke,
          value: true,
          isDestructiveAction: true,
        ),
      ],
    );
    if (confirmed != true || !mounted || generation != _generation) return;

    final id = key['id'] as String;
    final failure = l.accessKeysRevokeFailed(key['name'] as String);
    final revoked = await _run((client) async {
      await client.revoke(id);
      try {
        await UserKeyCopyStore.remove(client.origin, client.subject!, id);
      } catch (error) {
        // 授权已经撤销，残留的副本不能再访问数据。
        AppLogger.warning('删除本机密钥副本失败', error: error);
      }
    }, describe: (error) => '$failure\n${_describe(error)}');
    if (!mounted || generation != _generation) return;

    await _reloadKeepingError();
    if (revoked || !mounted || generation != _generation) return;
    // 请求超时但服务端已经撤销时，以刷新后的列表为准。
    final latest = _allKeys?.where((item) => item['id'] == id).firstOrNull;
    if (latest?['revokedAt'] != null) setState(() => _error = null);
  }

  Future<void> _login() => AppRouter.push<bool>(
    AppRoutes.login,
    extra: {'isOnlyLoginMember': false},
  );

  Future<void> _openCreatePage({required bool calendar}) async {
    await Navigator.of(context).push(
      McPageRoute<void>(
        builder: (_) => UserKeysPage(
          calendar: calendar,
          clientFactory: widget.clientFactory,
          probeService: widget.probeService,
          reminders: widget.reminders,
        ),
      ),
    );
    if (mounted) await _load();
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

    final mcp = widget.calendar == false;
    return McPageScaffold(
      title: switch (widget.calendar) {
        null => l.accessKeysManage,
        true => l.accessKeysCalendar,
        false => l.accessKeysMcp,
      },
      navigationBarStyle: McNavigationBarStyle.compact,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(switch (widget.calendar) {
              null => l.accessKeysManageIntro,
              true => l.accessKeysCalendarIntro,
              false => l.accessKeysMcpIntro,
            }, style: McTextStyles.footnote(context)),
          ),
          if (mcp) McpServerSection(onCopy: _copyPublic),
          ..._buildPersonal(signedIn: signedIn),
          if (mcp) ...[
            McpPublicConfigSection(onCopy: _copyPublic),
            McSection(
              header: Text(l.mcpConnectionSection),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: McpConnectionTest(probeService: widget.probeService),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _copyPublic(String text) => _copy(text, l.copiedToClipboard);

  List<Widget> _buildPersonal({required bool signedIn}) {
    if (!signedIn) {
      return [
        McSection(
          header: Text(l.accessKeysPersonal),
          footer: Text(l.accessKeysSignInHint),
          children: [
            McListTile(
              leading: const Icon(CupertinoIcons.person_crop_circle),
              title: Text(l.loginEduSystem),
              showChevron: true,
              onTap: _login,
            ),
          ],
        ),
      ];
    }
    if (!UserKeyClient.isSupportedAccount) {
      return [
        McSection(
          header: Text(l.accessKeysPersonal),
          children: [
            McListTile(
              leading: const Icon(CupertinoIcons.info_circle),
              title: Text(l.accessKeysUnsupported),
              titleTextStyle: const TextStyle(fontSize: 15),
            ),
          ],
        ),
      ];
    }
    return [
      if (_error != null) _buildError(),
      if (_pending != null) _buildPending(),
      _buildKeys(),
      _buildActions(),
      _buildSharedData(),
    ];
  }

  Widget _buildError() => McSection(
    children: [
      McListTile(
        leading: Icon(
          CupertinoIcons.exclamationmark_circle_fill,
          color: context.mc.colors.danger,
        ),
        title: Text(_error!),
        titleTextStyle: const TextStyle(fontSize: 15),
      ),
      _needsLogin
          ? _buildTextAction(l.loginEduSystem, _login)
          : _buildTextAction(l.accessKeysRetry, _busy ? null : _load),
    ],
  );

  Widget _buildPending() => McSection(
    footer: Text(l.accessKeysPendingHint),
    children: [
      _buildTextAction(
        l.accessKeysRetryCreation,
        _busy ? null : _submitPending,
      ),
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
    ],
  );

  Widget _buildTextAction(String label, VoidCallback? onTap) => McListTile(
    title: Text(label),
    enabled: onTap != null,
    titleTextStyle: onTap == null
        ? null
        : TextStyle(color: context.mc.colors.primary),
    onTap: onTap,
  );

  Widget _buildKeys() {
    final calendar = widget.calendar;
    final keys = _allKeys
        ?.where((key) => calendar == null || isCalendarKey(key) == calendar)
        .toList();
    return McSection(
      header: Text(l.accessKeysPersonal),
      trailing: McSectionAction(
        icon: CupertinoIcons.arrow_2_circlepath,
        label: l.accessKeysRefresh,
        loading: _busy,
        onPressed: _load,
      ),
      footer: Text(l.accessKeysLogoutHint),
      children: [
        if (keys == null)
          McListTile(
            title: Text(_busy ? l.accessKeysLoading : l.accessKeysNotLoaded),
            enabled: false,
          )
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
    final lastUsed = key['lastUsedAt'];
    final purpose = key['purpose'] as String? ?? '';
    final reveal = _busy ? null : () => _reveal(key);

    return McListTile(
      title: Text(key['name'] as String),
      subtitle: Text(
        [
          if (purpose.isNotEmpty) purpose,
          _labels(userKeyScopes(key)),
          _statusOf(key),
          if (dueSoon) l.accessKeysExpiringSoon,
          '${l.accessKeysExpires} ${_formatTime(key['expiresAt'])}',
          '${l.accessKeysLastUsed} '
              '${lastUsed == null ? l.accessKeysNever : _formatTime(lastUsed)}',
        ].join('\n'),
      ),
      onTap: reveal,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildIconAction(
            key: ValueKey('view-key-${key['id']}'),
            icon: CupertinoIcons.eye,
            label: l.accessKeysViewCopy,
            onPressed: reveal,
          ),
          _buildIconAction(
            key: ValueKey('edit-key-${key['id']}'),
            icon: CupertinoIcons.pencil,
            label: l.accessKeysEdit,
            onPressed: _busy ? null : () => _edit(key),
          ),
          _buildIconAction(
            key: ValueKey('revoke-key-${key['id']}'),
            icon: CupertinoIcons.nosign,
            label: l.accessKeysRevoke,
            onPressed: _busy || key['revokedAt'] != null
                ? null
                : () => _revoke(key),
          ),
        ],
      ),
    );
  }

  Widget _buildIconAction({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) => Tooltip(
    message: label,
    child: CupertinoButton(
      key: key,
      padding: EdgeInsets.zero,
      minimumSize: const Size.square(McSpacing.minTouchTarget),
      onPressed: onPressed,
      child: Icon(
        icon,
        size: 20,
        color: onPressed == null
            ? context.mc.colors.quaternaryLabel
            : context.mc.colors.secondaryLabel,
      ),
    ),
  );

  Widget _buildActions() {
    final enabled = !_busy && _pending == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        McButton.primary(
          expand: true,
          onPressed: !enabled
              ? null
              : widget.calendar == null
              ? () => _openCreatePage(calendar: false)
              : _create,
          child: Text(
            widget.calendar == true
                ? l.accessKeysGenerateLink
                : l.accessKeysCreate,
          ),
        ),
        if (widget.calendar == null)
          McButton.secondary(
            expand: true,
            onPressed: enabled ? () => _openCreatePage(calendar: true) : null,
            child: Text(l.accessKeysGenerateLink),
          ),
      ],
    );
  }

  Widget _buildSharedData() {
    final now = DateTime.now();
    final statuses = _syncStatus ?? const [];
    // 最早到期的一项决定何时必须再次同步。
    final expiresAt = statuses
        .map((status) => status.expiresAt)
        .nonNulls
        .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);

    return McSection(
      header: Text(l.accessKeysSharedData),
      children: [
        if (statuses.any((status) => !status.usableAt(now)))
          McListTile(
            leading: Icon(
              CupertinoIcons.exclamationmark_triangle_fill,
              color: context.mc.colors.warning,
            ),
            title: Text(l.accessKeysDataMissing),
            titleTextStyle: const TextStyle(fontSize: 15),
          ),
        for (final status in statuses)
          McListTile(
            title: Text(_labels([status.scope])),
            subtitle: Text(
              status.syncedAt == null
                  ? l.accessKeysNotSynced
                  : '${l.accessKeysLastSynced} '
                        '${_formatTime(status.syncedAt)}',
            ),
          ),
        if (expiresAt != null)
          McListTile(
            title: Text(l.accessKeysDataExpires),
            trailing: Text(_formatTime(expiresAt), textAlign: TextAlign.end),
          ),
        _buildTextAction(l.accessKeysSync, _busy ? null : _sync),
      ],
    );
  }
}
