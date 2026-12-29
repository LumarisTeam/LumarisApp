import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoButton, CupertinoIcons;
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/basic/services/basic_http_client.dart';
import 'package:ios_club_app/features/education/models/login_mode.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/mcp/mcp_constants.dart';
import 'package:ios_club_app/features/mcp/models/mcp_probe_result.dart';
import 'package:ios_club_app/features/mcp/models/mcp_tool.dart';
import 'package:ios_club_app/features/mcp/services/mcp_config_generator.dart';
import 'package:ios_club_app/features/mcp/services/mcp_probe_service.dart';
import 'package:ios_club_app/features/user_keys/key_expiry_reminders.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/ui/pages/user_keys_page/user_key_sheets.dart';
import 'package:ios_club_app/ui/pages/user_keys_page/user_keys_page.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_user_key_server.dart';

class _User extends UserStore {
  _User(this.signedIn);

  final bool signedIn;

  @override
  UserState build() => signedIn
      ? UserState(
          isLogin: true,
          userData: UserData(studentId: '123', cookie: 'stale-in-memory'),
        )
      : const UserState();

  void signIn() => state = UserState(
    isLogin: true,
    userData: UserData(studentId: '123', cookie: 'fresh-cookie'),
  );
}

class _FakeProbe extends McpProbeService {
  _FakeProbe(this.result) : super(client: BasicHttpClient());

  final McpProbeResult result;
  final List<String?> tokens = [];

  @override
  Future<McpProbeResult> probe({String? token}) async {
    tokens.add(token);
    return result;
  }
}

/// 固定为不保存本机副本的平台，避免等待系统身份验证插件。
void testPage(String description, WidgetTesterCallback body) => testWidgets(
  description,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.linux),
);

const _probeSuccess = McpProbeResult(
  serverName: 'luminous-mcp-server',
  serverVersion: '1.0.0',
  protocolVersion: '2025-06-18',
  tools: [McpTool(name: 'query_school', description: '学校详情')],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeUserKeyServer server;
  late FakeExpiryTransport transport;
  String? copied;

  setUp(() async {
    server = FakeUserKeyServer();
    transport = FakeExpiryTransport();
    copied = null;
    await signInForTest();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  });

  tearDown(resetSignInForTest);

  /// 日历订阅没有单独的页面，放在与课表设置页相同的滚动容器里。
  Widget page({bool? calendar, McpProbeService? probe}) => calendar == true
      ? Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: UserKeysPanel(
              calendar: true,
              clientFactory: server.client,
              probeService: probe ?? _FakeProbe(_probeSuccess),
              reminders: KeyExpiryReminderService(transport),
            ),
          ),
        )
      : UserKeysPage(
          mcp: calendar == false,
          clientFactory: server.client,
          probeService: probe ?? _FakeProbe(_probeSuccess),
          reminders: KeyExpiryReminderService(transport),
        );

  /// 与应用相同的 material_ui 根组件，不提供旧版 Material 祖先。
  Future<ProviderContainer> pumpPage(
    WidgetTester tester,
    Widget home, {
    bool signedIn = true,
    Locale locale = const Locale('zh'),
    Brightness brightness = Brightness.light,
  }) async {
    final container = ProviderContainer(
      overrides: [userStoreProvider.overrideWith(() => _User(signedIn))],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: McThemeData.materialTheme(
            brightness == Brightness.light ? McColors.light : McColors.dark,
            locale: locale,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final target = find.byKey(ValueKey(key));
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> openKeyAction(
    WidgetTester tester,
    String id, {
    required bool revoke,
  }) async {
    final row = find.byKey(ValueKey('view-key-$id'));
    await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.drag(row, const Offset(-200, 0));
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(UserKeysPanel)));
    expect(find.text(l.accessKeysEdit), findsNothing);
    expect(find.text(l.accessKeysRevoke), findsNothing);
    final button = find.byIcon(
      revoke ? CupertinoIcons.nosign : CupertinoIcons.pencil,
    );
    expect(
      tester.widget<Icon>(button).semanticLabel,
      revoke ? l.accessKeysRevoke : l.accessKeysEdit,
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  /// toast 由定时器移除，测试结束前必须排空。
  Future<void> drainToast(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  group('account states', () {
    for (final calendar in [null, true, false]) {
      testPage(
        'should_offer_login_without_requests_when_signed_out_$calendar',
        (tester) async {
          await pumpPage(tester, page(calendar: calendar), signedIn: false);
          expect(find.text('登录教务系统'), findsOneWidget);
          expect(find.textContaining('登录西建大本科教务账号后'), findsOneWidget);
          expect(find.text('创建密钥'), findsNothing);
          expect(
            find.byKey(const ValueKey('generate-subscription-link')),
            findsNothing,
          );
          expect(server.requests, isEmpty);
        },
      );
    }

    testPage('should_explain_when_account_is_graduate', (tester) async {
      await PrefsService.instance.setInt(
        PrefsKeys.LOGIN_MODE,
        LoginMode.graduate.value,
      );
      await pumpPage(tester, page(calendar: false));
      expect(find.textContaining('当前账号暂不支持个人密钥'), findsOneWidget);
      expect(find.text('创建密钥'), findsNothing);
      expect(server.requests, isEmpty);
    });

    testPage('should_keep_public_mcp_setup_available_when_signed_out', (
      tester,
    ) async {
      final probe = _FakeProbe(_probeSuccess);
      await pumpPage(
        tester,
        page(calendar: false, probe: probe),
        signedIn: false,
      );
      expect(find.text(McpConstants.endpoint), findsOneWidget);

      await tapText(tester, '复制 JSON 配置');
      expect(copied, McpConfigGenerator.buildJson(null));
      await drainToast(tester);

      await tapText(tester, 'Claude Code');
      await tapText(tester, '复制 Claude Code 命令');
      expect(copied, McpConfigGenerator.buildClaudeCodeCommand(null));
      await drainToast(tester);

      await tapText(tester, '测试连接');
      expect(probe.tokens, [null]);
      expect(find.text('连接成功'), findsOneWidget);
      expect(find.text('query_school'), findsOneWidget);
    });

    testPage('should_load_when_login_state_arrives_after_opening', (
      tester,
    ) async {
      server.addKey('later');
      final container = await pumpPage(tester, page(), signedIn: false);
      (container.read(userStoreProvider.notifier) as _User).signIn();
      await tester.pumpAndSettle();
      expect(find.text('later'), findsOneWidget);
    });
  });

  group('MCP test credentials', () {
    testPage('should_use_only_active_non_calendar_keys_on_demand', (
      tester,
    ) async {
      final probe = _FakeProbe(_probeSuccess);
      server
        ..addKey('cal', scopes: ['calendar:read'])
        ..addKey('expired', expiresIn: const Duration(days: -1))
        ..addKey('revoked');
      server.keys.last['revokedAt'] = DateTime.now().toIso8601String();
      server.addKey('one');
      await pumpPage(tester, page(calendar: false, probe: probe));
      final picker = tester.widget<McMenuTile<String>>(
        find.byType(McMenuTile<String>),
      );
      expect(picker.items.map((item) => item.value), ['one', '']);
      expect(server.requests.where((r) => r.path.endsWith('/reveal')), isEmpty);
      await tapText(tester, '测试连接');
      expect(probe.tokens, ['lum_key_XAUAT.one.fake']);
      expect(copied, isNull);
    });

    testPage('should_switch_keys_and_clear_previous_result', (tester) async {
      final probe = _FakeProbe(_probeSuccess);
      server
        ..addKey('one')
        ..addKey('two');
      await pumpPage(tester, page(calendar: false, probe: probe));
      await tapText(tester, '测试连接');
      await tapText(tester, '用户密钥');
      await tapText(tester, 'two');
      expect(find.text('连接成功'), findsNothing);
      await tapText(tester, '测试连接');
      await tapText(tester, '用户密钥');
      await tapText(tester, '匿名测试');
      await tapText(tester, '测试连接');
      expect(probe.tokens, [
        'lum_key_XAUAT.one.fake',
        'lum_key_XAUAT.two.fake',
        null,
      ]);
    });

    testPage('should_discard_a_pending_key_when_account_changes', (
      tester,
    ) async {
      final probe = _FakeProbe(_probeSuccess);
      final pending = Completer<void>();
      server
        ..addKey('one')
        ..hold = (request) =>
            request.path.endsWith('/reveal') ? pending.future : null;
      await pumpPage(tester, page(calendar: false, probe: probe));
      final button = find.text('测试连接');
      await Scrollable.ensureVisible(tester.element(button), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(server.calls('POST', '/v1/me/keys/one/reveal'), hasLength(1));
      server.keys.clear();
      AuthSessionGuard.notifyIdentityChanged();
      pending.complete();
      await tester.pumpAndSettle();
      expect(probe.tokens, isEmpty);
      expect(find.byType(McMenuTile<String>), findsNothing);
    });

    testPage('should_not_probe_anonymously_when_reveal_fails', (tester) async {
      final probe = _FakeProbe(_probeSuccess);
      server
        ..addKey('one')
        ..intercept = (request) => request.path.endsWith('/reveal')
            ? FakeUserKeyServer.fail(request, 503)
            : null;
      await pumpPage(tester, page(calendar: false, probe: probe));
      await tapText(tester, '测试连接');
      expect(probe.tokens, isEmpty);
      expect(
        find.text(
          AppLocalizations.of(
            tester.element(find.byType(UserKeysPanel)),
          ).mcpErrorServer,
        ),
        findsOneWidget,
      );
    });
  });

  group('list', () {
    testPage('should_offer_actions_when_long_pressing_a_key', (tester) async {
      server
        ..addKey('one')
        ..addKey('two');
      await pumpPage(tester, page());
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('one')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pumpAndSettle();
      final preview = find.byKey(const ValueKey('key-preview-one'));
      final card = tester.widget<DecoratedBox>(preview);
      expect((card.decoration as ShapeDecoration).color, isNotNull);
      expect(
        find.descendant(of: preview, matching: find.text('one')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('key-preview-two')), findsNothing);
      expect(find.text('撤销授权'), findsOneWidget);
      expect(server.requests.where((r) => r.path.endsWith('/reveal')), isEmpty);
      await tapText(tester, '修改密钥');
      expect(preview, findsNothing);
      expect(find.byType(UserKeyForm), findsOneWidget);
    });
    testPage('should_list_scopes_and_due_soon_status_in_unified_management', (
      tester,
    ) async {
      server
        ..addKey(
          'cal',
          scopes: ['calendar:read'],
          expiresIn: const Duration(days: 2),
        )
        ..addKey('mcp', expiresIn: const Duration(days: 2));
      await pumpPage(tester, page());
      expect(find.text('用户密钥'), findsOneWidget);
      expect(find.text('cal'), findsOneWidget);
      expect(find.text('mcp'), findsOneWidget);
      expect(find.text('日历订阅'), findsNothing);
      expect(find.text('课程'), findsNothing);
      expect(find.byIcon(CupertinoIcons.chevron_right), findsNWidgets(2));
      expect(find.textContaining('七天内到期'), findsNWidgets(2));
      expect(server.calls('POST', '/v1/me/keys'), isEmpty);
    });

    testPage('should_show_times_in_local_time', (tester) async {
      final used = DateTime.utc(2026, 12, 26, 23, 30, 15, 123);
      server.addKey('a', lastUsedAt: used);
      await pumpPage(tester, page());
      expect(find.textContaining('最近使用'), findsNothing);
      expect(find.textContaining('到期时间'), findsNothing);
      await tapKey(tester, 'view-key-a');
      expect(find.text('课程'), findsOneWidget);
      expect(find.textContaining('到期时间'), findsOneWidget);
      final local = DateFormat.yMd('zh').add_Hm().format(used.toLocal());
      expect(find.textContaining('最近使用 $local'), findsOneWidget);
      expect(find.textContaining('Z'), findsNothing);
    });

    testPage('should_show_empty_state_when_there_are_no_keys', (tester) async {
      await pumpPage(tester, page());
      expect(find.text('还没有密钥'), findsOneWidget);
      expect(find.textContaining('部分已授权的数据还不可用'), findsNothing);
    });

    testPage('should_offer_retry_when_list_fails_and_recover', (tester) async {
      server
        ..addKey('a')
        ..intercept = (request) => request.path == '/v1/me/keys/session'
            ? FakeUserKeyServer.fail(request, 500)
            : null;
      await pumpPage(tester, page());
      expect(find.text('还没有密钥'), findsNothing);
      expect(find.text('列表尚未加载，请刷新'), findsOneWidget);

      server.intercept = null;
      await tapText(tester, '重试');
      expect(find.text('a'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
    });
  });

  group('loading', () {
    bool canReveal(WidgetTester tester, String id) =>
        tester.widget<McListTile>(find.byKey(ValueKey('view-key-$id'))).onTap !=
        null;

    testPage('should_open_the_page_with_a_single_request', (tester) async {
      server.addKey('a');
      await pumpPage(tester, page(calendar: false));
      expect(server.requests.single.path, '/v1/me/keys/session');
      expect(canReveal(tester, 'a'), isTrue);
      expect(find.textContaining('部分已授权的数据还不可用'), findsNothing);

      // 权限目录也已取回，打开表单不再等待。
      await tapText(tester, '创建密钥');
      expect(find.text('确认生成'), findsOneWidget);
      expect(server.requests, hasLength(1));
    });

    testPage('should_fall_back_when_refresh_hits_an_older_server', (
      tester,
    ) async {
      server.addKey('a');
      await pumpPage(tester, page());
      server
        ..supportsOverview = false
        ..addKey('b');
      await tester.tap(find.byIcon(CupertinoIcons.arrow_2_circlepath));
      await tester.pumpAndSettle();
      expect(server.calls('GET', '/v1/me/keys'), hasLength(1));
      expect(server.calls('GET', '/v1/me/sync'), hasLength(1));
      expect(canReveal(tester, 'b'), isTrue);
    });

    testPage('should_enable_keys_before_the_status_arrives', (tester) async {
      final status = Completer<void>();
      server
        ..supportsOverview = false
        ..addKey('a')
        ..hold = (request) =>
            request.path == '/v1/me/sync' ? status.future : null;
      await pumpPage(tester, page());
      expect(canReveal(tester, 'a'), isTrue);
      expect(find.text('尚未更新'), findsNothing);
      await tapKey(tester, 'view-key-a');
      expect(find.text('用户密钥详情'), findsOneWidget);

      status.complete();
      await tester.pumpAndSettle();
      expect(find.text('尚未更新'), findsNothing);
      expect(find.text('共享数据'), findsNothing);
    });

    testPage('should_show_the_last_list_while_refreshing_on_reopen', (
      tester,
    ) async {
      server.addKey('a');
      await pumpPage(
        tester,
        Builder(
          builder: (context) => CupertinoButton(
            onPressed: () => Navigator.of(
              context,
            ).push(McPageRoute<void>(builder: (_) => page())),
            child: const Text('home'),
          ),
        ),
      );
      await tester.tap(find.text('home'));
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();

      final refresh = Completer<void>();
      server
        ..addKey('b')
        ..hold = (request) =>
            request.path == '/v1/me/keys' ? refresh.future : null;
      await tester.tap(find.text('home'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('a'), findsOneWidget);
      expect(find.text('b'), findsNothing);
      expect(canReveal(tester, 'a'), isTrue);

      refresh.complete();
      await tester.pumpAndSettle();
      expect(find.text('b'), findsOneWidget);
      expect(server.calls('POST', '/v1/me/keys/session'), hasLength(1));
    });

    for (final timedOut in [false, true]) {
      testPage('should_ignore_old_list_when_revoked_with_timeout_$timedOut', (
        tester,
      ) async {
        server.addKey('a');
        if (timedOut) {
          server.intercept = (request) {
            if (request.method != 'DELETE') return null;
            server.keys.single['revokedAt'] = '2026-12-26T00:00:00Z';
            return FakeUserKeyServer.timeout(request);
          };
        }
        await pumpPage(tester, page());
        final late = Completer<void>();
        server.hold = (request) =>
            request.path == '/v1/me/keys' ? late.future : null;
        // 这次刷新在撤销之前发出，之后才返回。
        await tester.tap(find.byIcon(CupertinoIcons.arrow_2_circlepath));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(server.calls('GET', '/v1/me/keys'), hasLength(1));
        server.hold = null;
        await tester.drag(
          find.byKey(const ValueKey('view-key-a')),
          const Offset(-200, 0),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.byIcon(CupertinoIcons.nosign));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('撤销授权').last);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(server.keys.single['revokedAt'], isNotNull);

        late.complete();
        await tester.pumpAndSettle();
        expect(find.textContaining('已撤销'), findsOneWidget);
        expect(find.textContaining('仍然有效'), findsNothing);
        expect(server.calls('GET', '/v1/me/keys'), hasLength(2));
      });
    }

    testPage('should_not_create_a_key_after_leaving_during_sync', (
      tester,
    ) async {
      final sync = Completer<void>();
      server.hold = (request) =>
          request.path == '/v1/me/sync' ? sync.future : null;
      await pumpPage(
        tester,
        Builder(
          builder: (context) => CupertinoButton(
            onPressed: () => Navigator.of(
              context,
            ).push(McPageRoute<void>(builder: (_) => page(calendar: false))),
            child: const Text('home'),
          ),
        ),
      );
      await tester.tap(find.text('home'));
      await tester.pumpAndSettle();
      await tapText(tester, '创建密钥');
      final confirm = find.text('确认生成');
      await Scrollable.ensureVisible(tester.element(confirm), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(server.calls('POST', '/v1/me/sync'), hasLength(1));

      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(find.byType(UserKeysPage), findsNothing);
      sync.complete();
      await tester.pumpAndSettle();
      expect(server.calls('POST', '/v1/me/keys'), isEmpty);
    });
  });

  group('school session', () {
    testPage('should_use_the_stored_session_instead_of_memory', (tester) async {
      await pumpPage(tester, page());
      expect(
        server.calls('POST', '/v1/me/keys/session').single.data['cookie'],
        'fresh-cookie',
      );
      expect(loginAttempts, 0);
    });

    testPage('should_renew_once_and_retry_when_school_session_expired', (
      tester,
    ) async {
      await signInForTest(cookie: 'expired', renewedCookie: 'fresh-cookie');
      server.addKey('a');
      final revision = AuthSessionGuard.revision.value;
      await pumpPage(tester, page());
      expect(find.text('a'), findsOneWidget);
      expect(loginAttempts, 1);
      expect(
        server
            .calls('POST', '/v1/me/keys/session')
            .map((r) => r.data['cookie']),
        ['expired', 'fresh-cookie'],
      );
      expect(AuthSessionGuard.revision.value, revision);
    });

    testPage('should_ask_to_login_when_renewal_fails', (tester) async {
      await signInForTest(cookie: 'expired');
      await pumpPage(tester, page());
      expect(find.textContaining('学校登录已失效'), findsOneWidget);
      expect(find.text('登录教务系统'), findsOneWidget);
      expect(loginAttempts, 1);
    });

    testPage('should_open_a_new_session_when_management_session_expired', (
      tester,
    ) async {
      // 列表和快照状态同时读取，都被拒绝时也只重建一次。
      final rejected = <String>{};
      server
        ..supportsOverview = false
        ..addKey('a')
        ..intercept = (request) =>
            request.method == 'GET' && rejected.add(request.path)
            ? FakeUserKeyServer.fail(request, 401, 'management_session_expired')
            : null;
      await pumpPage(tester, page());
      expect(find.text('a'), findsOneWidget);
      expect(rejected, {'/v1/me/keys', '/v1/me/sync'});
      expect(server.calls('POST', '/v1/me/keys/session'), hasLength(2));
      expect(loginAttempts, 0);
    });
  });

  group('shared data', () {
    testPage('should_not_show_shared_data_status_or_sync_action', (
      tester,
    ) async {
      server.addKey('a');
      await pumpPage(tester, page());
      expect(find.text('共享数据'), findsNothing);
      expect(find.textContaining('部分已授权的数据还不可用'), findsNothing);
      expect(find.text('更新共享数据'), findsNothing);
      expect(find.text('数据有效至'), findsNothing);
      expect(server.calls('POST', '/v1/me/sync'), isEmpty);
    });

    testPage('should_not_warn_when_data_has_expired', (tester) async {
      server
        ..addKey('a')
        ..snapshots['courses:read'] = (
          syncedAt: DateTime.utc(2026),
          expiresAt: DateTime.utc(2026, 1, 31),
        );
      await pumpPage(tester, page());
      expect(find.textContaining('部分已授权的数据还不可用'), findsNothing);
      expect(find.text('更新共享数据'), findsNothing);
    });

    testPage('should_tolerate_servers_without_the_status_endpoint', (
      tester,
    ) async {
      server
        ..addKey('a')
        ..supportsOverview = false
        ..intercept = (request) =>
            request.path == '/v1/me/sync' && request.method == 'GET'
            ? FakeUserKeyServer.fail(request, 404)
            : null;
      await pumpPage(tester, page());
      expect(server.calls('GET', '/v1/me/sync'), hasLength(1));
      expect(find.text('a'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
      expect(find.textContaining('上次更新'), findsNothing);
      expect(find.text('更新共享数据'), findsNothing);
    });
  });

  group('creation', () {
    Future<void> create(WidgetTester tester) async {
      await tapKey(tester, 'generate-subscription-link');
      await tapText(tester, '确认生成');
    }

    Iterable<Map<String, dynamic>> creates() => server
        .calls('POST', '/v1/me/keys')
        .map((r) => Map<String, dynamic>.from(r.data as Map));

    testPage('should_reuse_operation_id_after_creation_response_times_out', (
      tester,
    ) async {
      server.intercept = (request) =>
          request.path == '/v1/me/keys' &&
              request.method == 'POST' &&
              creates().length == 1
          ? FakeUserKeyServer.timeout(request)
          : null;
      await pumpPage(tester, page(calendar: true));
      await create(tester);
      expect(creates(), hasLength(1));

      await tapText(tester, '重试同一次创建');
      expect(creates(), hasLength(2));
      expect(creates().first, creates().last);
      expect(
        creates().first['operationId'],
        matches(RegExp(r'^[a-f0-9]{32}$')),
      );
      expect(server.calls('POST', '/v1/me/sync'), hasLength(1));
      expect(find.text('已生成'), findsOneWidget);
      await tapText(tester, '完成');
      expect(creates(), hasLength(2));
      expect(find.text('重试同一次创建'), findsNothing);
    });

    testPage('should_sync_again_with_same_operation_when_sync_required', (
      tester,
    ) async {
      server.intercept = (request) =>
          request.path == '/v1/me/keys' &&
              request.method == 'POST' &&
              creates().length == 1
          ? FakeUserKeyServer.fail(request, 409, 'sync_required')
          : null;
      await pumpPage(tester, page(calendar: true));
      await create(tester);
      expect(server.calls('POST', '/v1/me/sync'), hasLength(2));
      expect(creates().first, creates().last);
      expect(find.text('已生成'), findsOneWidget);
    });

    for (final (status, code) in [(400, null), (409, 'idempotency_conflict')]) {
      testPage('should_drop_creation_rejected_with_$status', (tester) async {
        server.intercept = (request) =>
            request.path == '/v1/me/keys' && request.method == 'POST'
            ? FakeUserKeyServer.fail(request, status, code)
            : null;
        await pumpPage(tester, page(calendar: true));
        await create(tester);
        expect(creates(), hasLength(1));
        expect(find.text('重试同一次创建'), findsNothing);
        expect(
          find.textContaining(status == 400 ? '服务器没有接受这次创建' : '与之前的请求冲突'),
          findsOneWidget,
        );

        server.intercept = null;
        await create(tester);
        expect(
          creates().first['operationId'],
          isNot(creates().last['operationId']),
        );
        expect(find.text('已生成'), findsOneWidget);
      });
    }

    testPage('should_allow_discarding_an_unconfirmed_creation', (tester) async {
      server.intercept = (request) =>
          request.path == '/v1/me/keys' && request.method == 'POST'
          ? FakeUserKeyServer.timeout(request)
          : null;
      await pumpPage(tester, page(calendar: true));
      await create(tester);
      await tapText(tester, '放弃这次创建');
      expect(find.text('重试同一次创建'), findsNothing);
      await tapKey(tester, 'generate-subscription-link');
      expect(find.text('确认生成'), findsOneWidget);
    });

    testPage('should_reject_names_longer_than_80_utf16_units', (tester) async {
      await pumpPage(tester, page(calendar: true));
      await tapKey(tester, 'generate-subscription-link');
      await tester.enterText(find.byKey(const ValueKey('key-name')), '😀' * 41);
      await tester.pumpAndSettle();
      expect(find.textContaining('名称最多 80 个字符'), findsOneWidget);
      await tapText(tester, '确认生成');
      expect(creates(), isEmpty);

      await tester.enterText(find.byKey(const ValueKey('key-name')), '😀' * 40);
      await tester.pumpAndSettle();
      await tapText(tester, '确认生成');
      expect(creates(), hasLength(1));
    });

    testPage('should_keep_new_reminder_when_page_closes_while_scheduling', (
      tester,
    ) async {
      final scheduling = Completer<void>();
      transport.afterSchedule = () => scheduling.future;
      server.addKey('a');
      await pumpPage(tester, page());
      expect(transport.values, hasLength(1));

      await tester.pumpWidget(const SizedBox());
      scheduling.complete();
      await tester.pumpAndSettle();
      expect(transport.values, hasLength(1));
    });
  });

  group('calendar section', () {
    testPage('should_create_and_list_links_in_place', (tester) async {
      await pumpPage(tester, page(calendar: true));
      expect(find.byType(McSection), findsOneWidget);
      expect(find.textContaining('请先生成订阅链接'), findsOneWidget);
      expect(find.text('更新共享数据'), findsNothing);

      await tapKey(tester, 'generate-subscription-link');
      expect(find.byKey(const ValueKey('scope-courses:read')), findsNothing);
      await tapText(tester, '确认生成');
      expect(server.calls('POST', '/v1/me/keys').single.data['scopes'], [
        'calendar:read',
      ]);
      expect(find.text('复制订阅链接'), findsOneWidget);
      await tapText(tester, '完成');

      expect(find.byKey(const ValueKey('view-key-created')), findsOneWidget);
      expect(find.byType(McSection), findsOneWidget);
      expect(find.textContaining('请先生成订阅链接'), findsNothing);
      expect(find.text('更新共享数据'), findsNothing);
    });

    testPage('should_only_list_calendar_links_that_are_not_revoked', (
      tester,
    ) async {
      server
        ..addKey('mcp')
        ..addKey('phone', scopes: ['calendar:read'])
        ..addKey('old', scopes: ['calendar:read']);
      server.keys.last['revokedAt'] = '2026-12-26T00:00:00Z';
      await pumpPage(tester, page(calendar: true));
      // 订阅链接与用户密钥各一行。
      expect(find.text('phone'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('calendar-link-phone')), findsOneWidget);
      expect(find.byKey(const ValueKey('view-key-phone')), findsOneWidget);
      expect(find.text('mcp'), findsNothing);
      expect(find.text('old'), findsNothing);
    });

    testPage('should_place_links_keys_and_actions_in_order', (tester) async {
      server.addKey('phone', name: '手机日历', scopes: ['calendar:read']);
      await pumpPage(tester, page(calendar: true));

      final link = find.byKey(const ValueKey('calendar-link-phone'));
      final import = find.byKey(const ValueKey('import-key-phone'));
      final keyRow = find.byKey(const ValueKey('view-key-phone'));
      final generate = find.byKey(const ValueKey('generate-subscription-link'));
      final refresh = find.byIcon(CupertinoIcons.arrow_2_circlepath);

      expect(link, findsOneWidget);
      expect(import, findsOneWidget);
      expect(find.text('订阅链接'), findsOneWidget);
      expect(keyRow, findsOneWidget);
      expect(find.text('更新共享数据'), findsNothing);
      expect(generate, findsOneWidget);
      final action = tester.widget<McSectionAction>(generate);
      expect(action.icon, CupertinoIcons.add);
      expect(action.label, '生成订阅链接');
      expect(refresh, findsOneWidget);

      // 链接在最上，下面是用户密钥。
      expect(
        tester.getTopLeft(link).dy,
        lessThan(tester.getTopLeft(keyRow).dy),
      );
      // 导入按钮位于链接行右侧。
      expect(
        tester.getTopRight(import).dx,
        greaterThan(tester.getTopLeft(link).dx),
      );
      // 生成订阅链接与刷新在同一行右侧。
      expect(
        (tester.getCenter(generate).dy - tester.getCenter(refresh).dy).abs(),
        lessThan(4),
      );
    });

    testPage('should_import_calendar_link_directly_from_row', (tester) async {
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final launched = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        launched.add((call.arguments as Map)['url'] as String);
        return true;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      server.addKey('phone', name: '手机日历', scopes: ['calendar:read']);
      await pumpPage(tester, page(calendar: true));

      await tapKey(tester, 'import-key-phone');

      final link = Uri.parse(launched.single);
      expect(link.scheme, 'webcal');
      expect(link.path, '/v1/calendar/feed.ics');
      expect(link.queryParameters['token'], 'lum_key_XAUAT.phone.fake');
      expect(find.text('用户密钥详情'), findsNothing);
    });

    testPage('should_show_manual_import_guide_when_import_cannot_open', (
      tester,
    ) async {
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => false,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      server.addKey('phone', name: '手机日历', scopes: ['calendar:read']);
      await pumpPage(tester, page(calendar: true));

      await tapKey(tester, 'import-key-phone');

      expect(find.text('用户密钥详情'), findsOneWidget);
      expect(find.text('没有找到日历应用，请手动导入'), findsOneWidget);
      expect(find.textContaining('通过URL添加'), findsOneWidget);
      expect(find.text('复制订阅链接'), findsOneWidget);
    });

    testPage('should_not_show_manual_sync_when_status_cannot_be_loaded', (
      tester,
    ) async {
      server
        ..addKey('phone', scopes: ['calendar:read'])
        ..supportsOverview = false
        ..intercept = (request) =>
            request.path == '/v1/me/sync' && request.method == 'GET'
            ? FakeUserKeyServer.fail(request, 404)
            : null;
      await pumpPage(tester, page(calendar: true));
      expect(server.calls('GET', '/v1/me/sync'), hasLength(1));
      expect(find.text('更新共享数据'), findsNothing);
      expect(server.calls('POST', '/v1/me/sync'), isEmpty);
    });

    testPage('should_create_keys_directly_from_management', (tester) async {
      await pumpPage(tester, page());
      expect(find.text('统一管理日历订阅与 MCP 授权。'), findsNothing);
      expect(find.text('生成订阅链接'), findsNothing);
      await tapText(tester, '创建密钥');
      expect(find.byType(UserKeysPage, skipOffstage: false), findsOneWidget);
      expect(find.byType(UserKeyForm), findsOneWidget);
      await tapText(tester, '确认生成');
      expect(server.calls('POST', '/v1/me/keys').single.data['scopes'], [
        'courses:read',
        'exams:read',
      ]);
    });

    testPage('should_cancel_revocation_when_sheet_is_dismissed', (
      tester,
    ) async {
      server.addKey('a', scopes: ['calendar:read']);
      await pumpPage(tester, page(calendar: true));
      await openKeyAction(tester, 'a', revoke: true);
      expect(find.textContaining('此密钥将停止提供数据'), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.textContaining('此密钥将停止提供数据'), findsNothing);
      expect(server.calls('DELETE', '/v1/me/keys/a'), isEmpty);
    });
  });

  group('permissions', () {
    testPage('should_create_key_with_selected_scopes_and_purpose', (
      tester,
    ) async {
      await pumpPage(tester, page(calendar: false));
      await tapText(tester, '创建密钥');
      // 日历只能单独使用，不出现在可勾选的列表中；敏感数据有说明。
      expect(find.byKey(const ValueKey('scope-calendar:read')), findsNothing);
      expect(find.text('内容较敏感，只交给信任的软件'), findsOneWidget);
      expect(find.text('以后新增的数据'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('key-purpose')),
        ' 宿舍电脑的 Claude ',
      );
      await tapKey(tester, 'scope-courses:read');
      await tapKey(tester, 'scope-exams:read');
      expect(
        tester
            .widget<McButton>(find.widgetWithText(McButton, '确认生成'))
            .onPressed,
        isNull,
      );
      // 座位号依赖考试安排，勾选时一并勾上。
      await tapKey(tester, 'scope-exams.seat:read');
      await tapKey(tester, 'scope-scores:read');
      await tapText(tester, '确认生成');

      final request = server.calls('POST', '/v1/me/keys').single.data as Map;
      const scopes = ['exams.seat:read', 'exams:read', 'scores:read'];
      expect(request['scopes'], scopes);
      expect(request['purpose'], '宿舍电脑的 Claude');
      expect(server.calls('POST', '/v1/me/sync').single.data['scopes'], scopes);
      expect(find.text('复制 MCP 配置'), findsOneWidget);
      await tapText(tester, '完成');
      expect(find.text('宿舍电脑的 Claude'), findsOneWidget);
      expect(find.text('考试座位号、考试安排、成绩、绩点和学分'), findsNothing);
      await tapKey(tester, 'view-key-created');
      expect(find.text('考试座位号、考试安排、成绩、绩点和学分'), findsOneWidget);
    });

    testPage('should_deselect_seats_when_exams_are_deselected', (tester) async {
      await pumpPage(tester, page(calendar: false));
      await tapText(tester, '创建密钥');
      await tapKey(tester, 'scope-exams.seat:read');
      await tapKey(tester, 'scope-exams:read');
      await tapText(tester, '确认生成');
      expect(server.calls('POST', '/v1/me/keys').single.data['scopes'], [
        'courses:read',
      ]);
    });

    testPage('should_create_key_and_name_data_that_failed_to_sync', (
      tester,
    ) async {
      server.failing.add('exams:read');
      await pumpPage(tester, page(calendar: false));
      await tapText(tester, '创建密钥');
      await tapText(tester, '确认生成');
      expect(find.text('已生成'), findsOneWidget);
      await tapText(tester, '完成');
      expect(find.textContaining('暂时没有更新成功：考试安排'), findsOneWidget);
      expect(find.text('尚未更新'), findsNothing);
    });

    testPage('should_confirm_before_adding_scopes_and_sync_them', (
      tester,
    ) async {
      server.addKey('a', name: '电脑');
      await pumpPage(tester, page());
      await openKeyAction(tester, 'a', revoke: false);
      await tapKey(tester, 'scope-scores:read');
      await tapText(tester, '保存修改');
      expect(find.textContaining('将增加：成绩、绩点和学分'), findsOneWidget);
      await tapText(tester, '取消');
      expect(server.calls('PATCH', '/v1/me/keys/a'), isEmpty);

      await openKeyAction(tester, 'a', revoke: false);
      await tapKey(tester, 'scope-scores:read');
      await tapText(tester, '保存修改');
      await tapText(tester, '增加权限');
      expect(server.calls('PATCH', '/v1/me/keys/a').single.data, {
        'scopes': ['courses:read', 'scores:read'],
      });
      expect(server.calls('POST', '/v1/me/sync'), hasLength(1));
      expect(server.snapshots.keys, contains('scores:read'));
      await drainToast(tester);
    });

    testPage('should_remove_scopes_without_confirmation_or_sync', (
      tester,
    ) async {
      server.addKey('a', scopes: ['courses:read', 'scores:read']);
      await pumpPage(tester, page());
      await openKeyAction(tester, 'a', revoke: false);
      await tapKey(tester, 'scope-scores:read');
      await tapText(tester, '保存修改');
      expect(server.calls('PATCH', '/v1/me/keys/a').single.data, {
        'scopes': ['courses:read'],
      });
      expect(server.calls('POST', '/v1/me/sync'), isEmpty);
      expect(find.text('密钥已更新'), findsOneWidget);
      await drainToast(tester);
    });

    testPage('should_only_edit_notes_of_calendar_and_revoked_keys', (
      tester,
    ) async {
      server
        ..addKey('cal', scopes: ['calendar:read'])
        ..addKey('old');
      server.keys.last['revokedAt'] = '2026-12-26T00:00:00Z';
      await pumpPage(tester, page());
      for (final id in ['cal', 'old']) {
        await openKeyAction(tester, id, revoke: false);
        expect(find.text('可以读取的数据'), findsNothing);
        await tester.enterText(
          find.byKey(const ValueKey('key-purpose')),
          '备注 $id',
        );
        await tester.pumpAndSettle();
        await tapText(tester, '保存修改');
        expect(server.calls('PATCH', '/v1/me/keys/$id').single.data, {
          'purpose': '备注 $id',
        });
        await drainToast(tester);
      }
    });

    testPage('should_send_nothing_when_nothing_changed', (tester) async {
      server.addKey('a');
      await pumpPage(tester, page());
      await openKeyAction(tester, 'a', revoke: false);
      await tapText(tester, '保存修改');
      expect(server.calls('PATCH', '/v1/me/keys/a'), isEmpty);
    });

    testPage('should_show_error_when_scopes_cannot_be_loaded', (tester) async {
      server
        ..supportsOverview = false
        ..intercept = (request) => request.path == '/v1/me/keys/scopes'
            ? FakeUserKeyServer.fail(request, 500)
            : null;
      await pumpPage(tester, page(calendar: false));
      await tapText(tester, '创建密钥');
      expect(find.text('确认生成'), findsNothing);
      expect(find.text('重试'), findsOneWidget);
    });
  });

  group('details', () {
    testPage('should_retrieve_show_and_copy_original_key', (tester) async {
      server.addKey('same', name: '电脑');
      const secret = 'lum_key_XAUAT.same.fake';
      await pumpPage(tester, page());
      await tapKey(tester, 'view-key-same');
      expect(server.requests.where((r) => r.path.endsWith('/reveal')), [
        isA<RequestOptions>().having(
          (r) => r.path,
          'path',
          '/v1/me/keys/same/reveal',
        ),
      ]);
      expect(find.text(secret), findsNothing);
      await tapText(tester, '显示密钥');
      expect(find.text(secret), findsOneWidget);
      await tapText(tester, '复制密钥');
      expect(copied, secret);
      await tapText(tester, '复制 MCP 配置');
      final configuration = jsonDecode(copied!) as Map<String, dynamic>;
      expect(
        configuration['mcpServers']['luminous']['headers']['Authorization'],
        'Bearer $secret',
      );
      await tapText(tester, '复制 Claude Code 命令');
      expect(copied, McpConfigGenerator.buildClaudeCodeCommand(secret));
      await drainToast(tester);

      // 退出或切换账号会收起弹窗并移除原文。
      AuthSessionGuard.invalidate();
      await tester.pumpAndSettle();
      expect(find.text(secret), findsNothing);
      expect(find.text('用户密钥详情'), findsNothing);
      expect(find.byType(UserKeysPage), findsOneWidget);
    });

    for (final failure in [null, McpProbeFailure.unauthorized]) {
      testPage('should_show_connection_result_in_details_$failure', (
        tester,
      ) async {
        server.addKey('a');
        final probe = _FakeProbe(
          failure == null ? _probeSuccess : McpProbeResult(failure: failure),
        );
        await pumpPage(tester, page(probe: probe));
        await tapKey(tester, 'view-key-a');
        await tapText(tester, '测试连接');
        expect(tester.takeException(), isNull);
        expect(probe.tokens, ['lum_key_XAUAT.a.fake']);
        expect(
          find.textContaining(failure == null ? '连接成功' : '鉴权失败'),
          findsOneWidget,
        );
      });
    }

    testPage('should_copy_calendar_link_with_the_same_original_key', (
      tester,
    ) async {
      server.addKey('same', scopes: ['calendar:read']);
      await pumpPage(tester, page());
      await tapKey(tester, 'view-key-same');
      await tapText(tester, '复制订阅链接');
      final link = Uri.parse(copied!);
      expect(link.origin, 'https://xauatapi.xauat.site');
      expect(link.path, '/v1/calendar/feed.ics');
      expect(link.queryParameters['token'], 'lum_key_XAUAT.same.fake');
      expect(find.text('复制 MCP 配置'), findsNothing);
      await drainToast(tester);
    });

    for (final throws in [false, true]) {
      testPage(
        'should_explain_manual_import_when_calendar_cannot_open_$throws',
        (tester) async {
          const channel = MethodChannel('plugins.flutter.io/url_launcher');
          final launched = <String>[];
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            (call) async {
              launched.add((call.arguments as Map)['url'] as String);
              if (throws) throw PlatformException(code: 'no-activity');
              return false;
            },
          );
          addTearDown(
            () => tester.binding.defaultBinaryMessenger
                .setMockMethodCallHandler(channel, null),
          );
          server.addKey('same', scopes: ['calendar:read']);
          await pumpPage(tester, page());
          await tapKey(tester, 'view-key-same');
          expect(find.textContaining('通过URL添加'), findsNothing);
          await tapText(tester, '添加到系统日历');
          expect(launched.single, startsWith('webcal://'));
          expect(
            find.text(throws ? '无法打开日历应用' : '没有找到日历应用，请手动导入'),
            findsOneWidget,
          );
          expect(find.textContaining('通过URL添加'), findsOneWidget);
          expect(find.text('复制订阅链接'), findsOneWidget);
        },
      );
    }

    testPage(
      'should_explain_legacy_digest_only_key_without_creating_replacement',
      (tester) async {
        server
          ..addKey('old', scopes: ['calendar:read'])
          ..intercept = (request) => request.path.endsWith('/reveal')
              ? FakeUserKeyServer.fail(request, 410, 'secret_not_retained')
              : null;
        await pumpPage(tester, page());
        await tapKey(tester, 'view-key-old');
        expect(find.textContaining('旧密钥只剩摘要'), findsOneWidget);
        expect(find.text('用户密钥详情'), findsOneWidget);
        expect(find.text('日历订阅'), findsOneWidget);
        expect(find.text('显示密钥'), findsNothing);
        expect(server.calls('POST', '/v1/me/keys'), isEmpty);
      },
    );
  });

  group('revocation', () {
    Future<void> revoke(WidgetTester tester) async {
      await openKeyAction(tester, 'a', revoke: true);
      await tapText(tester, '撤销授权');
    }

    testPage('should_say_key_is_still_active_when_revocation_fails', (
      tester,
    ) async {
      server
        ..addKey('a', name: '泄露的链接')
        ..intercept = (request) => request.method == 'DELETE'
            ? FakeUserKeyServer.fail(request, 503)
            : null;
      await pumpPage(tester, page());
      await revoke(tester);
      expect(server.calls('GET', '/v1/me/keys'), hasLength(1));
      expect(find.textContaining('「泄露的链接」仍然有效'), findsOneWidget);

      server.intercept = null;
      await revoke(tester);
      expect(find.textContaining('仍然有效'), findsNothing);
      expect(find.textContaining('已撤销'), findsOneWidget);
    });

    testPage('should_trust_the_list_when_a_timed_out_revocation_applied', (
      tester,
    ) async {
      server
        ..addKey('a')
        ..intercept = (request) {
          if (request.method != 'DELETE') return null;
          server.keys.single['revokedAt'] = '2026-12-26T00:00:00Z';
          return FakeUserKeyServer.timeout(request);
        };
      await pumpPage(tester, page());
      await revoke(tester);
      expect(find.textContaining('仍然有效'), findsNothing);
      expect(find.textContaining('已撤销'), findsOneWidget);
    });
  });

  group('identity change', () {
    testPage('should_reload_the_list_after_identity_changes', (tester) async {
      server.addKey('before');
      await pumpPage(tester, page());
      server.keys.clear();
      server.addKey('after');
      AuthSessionGuard.notifyIdentityChanged();
      await tester.pumpAndSettle();
      expect(find.text('before'), findsNothing);
      expect(find.text('after'), findsOneWidget);
    });

    testPage('should_keep_stacked_pages_when_identity_changes', (tester) async {
      server.addKey('a');
      await pumpPage(
        tester,
        Builder(
          builder: (context) => CupertinoButton(
            onPressed: () => Navigator.of(
              context,
            ).push(McPageRoute<void>(builder: (_) => page())),
            child: const Text('home'),
          ),
        ),
      );
      await tester.tap(find.text('home'));
      await tester.pumpAndSettle();
      expect(find.byType(UserKeysPage, skipOffstage: false), findsOneWidget);
      await tapKey(tester, 'view-key-a');
      expect(find.text('用户密钥详情'), findsOneWidget);

      AuthSessionGuard.notifyIdentityChanged();
      await tester.pumpAndSettle();
      expect(find.text('用户密钥详情'), findsNothing);
      expect(find.byType(UserKeysPage, skipOffstage: false), findsOneWidget);
      expect(find.text('home', skipOffstage: false), findsOneWidget);
    });
  });

  group('layout', () {
    for (final (size, scale) in [
      (const Size(320, 640), 1.0),
      (const Size(393, 852), 2.0),
      (const Size(800, 1000), 1.0),
    ]) {
      testPage('should_not_overflow_at_${size.width}_scale_$scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        server
          ..addKey('a', name: 'A fairly long client name for this row')
          ..intercept = (request) => request.method == 'DELETE'
              ? FakeUserKeyServer.fail(request, 503)
              : null;
        await pumpPage(
          tester,
          page(calendar: false),
          locale: const Locale('de'),
          brightness: Brightness.dark,
        );
        await tapText(tester, 'Verbindung testen');
        await openKeyAction(tester, 'a', revoke: true);
        await tapText(tester, 'Zugriff widerrufen');
        expect(find.textContaining('weiterhin aktiv'), findsOneWidget);
        await tapText(tester, 'Schlüssel erstellen');
        await tapKey(tester, 'scope-exams.seat:read');
        await tapText(tester, 'Abbrechen');
        await openKeyAction(tester, 'a', revoke: false);
        await tapText(tester, 'Abbrechen');
        await tapKey(tester, 'view-key-a');
        await tapText(tester, 'Verbindung testen');
        await tapText(tester, 'Fertig');
        expect(tester.takeException(), isNull);
      });

      testPage('should_fit_calendar_section_at_${size.width}_scale_$scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        server.addKey('a', scopes: ['calendar:read']);
        await pumpPage(
          tester,
          page(calendar: true),
          locale: const Locale('de'),
        );
        await tapKey(tester, 'view-key-a');
        await tapText(tester, 'Fertig');
        await openKeyAction(tester, 'a', revoke: false);
        final sheet = find.byType(UserKeyForm);
        // 手机上贴着屏幕底部，平板和桌面居中。
        expect(
          size.height - tester.getBottomLeft(sheet).dy,
          size.width < 600 ? lessThan(60) : greaterThan(60),
        );
        // 键盘弹出时表单仍可填写和保存。
        tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.4);
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('key-purpose')), 'x');
        await tester.pumpAndSettle();
        await tapText(tester, 'Änderungen speichern');
        expect(server.calls('PATCH', '/v1/me/keys/a').single.data, {
          'purpose': 'x',
        });
        await drainToast(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
