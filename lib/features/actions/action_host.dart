import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/extensions/localization_extensions.dart';
import '../../core/utils/app_logger.dart';
import '../../core/utils/platform_utils.dart';
import '../../routes/router.dart';
import '../../state/user_store.dart';
import 'action_channel.dart';
import 'action_executor.dart';
import 'action_settings.dart';
import 'app_action.dart';

class ActionHost extends ConsumerStatefulWidget {
  const ActionHost({required this.child, this.initialRequest, super.key});
  final Widget child;
  final String? initialRequest;

  static String? startPayment(
    ProviderContainer container,
    Map<String, String>? request,
  ) {
    final token = request?['request'];
    if (token == null ||
        request?['id'] != 'payment.qrcode' ||
        !container.read(userStoreProvider).isLogin) {
      return null;
    }
    final action = container.read(actionsProvider)['payment.qrcode'];
    final source = _source(request?['source']);
    if (action == null ||
        (source == ActionSource.external &&
            !container.read(actionSettingsProvider).allows(action))) {
      return null;
    }
    final router = container.read(appRouterProvider);
    router.go(AppRoutes.quickPayment, extra: source);
    return token;
  }

  static ActionSource _source(Object? value) => switch (value) {
    'launcher' => ActionSource.launcher,
    'control' => ActionSource.control,
    _ => ActionSource.external,
  };
  @override
  ConsumerState<ActionHost> createState() => _ActionHostState();
}

class _ActionHostState extends ConsumerState<ActionHost>
    with WidgetsBindingObserver {
  static const channel = ActionChannel.channel;
  Object? _returnOwner;
  bool _backgroundOnResume = false;
  String? _dispatching;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    channel.setMethodCallHandler((call) async {
      if (call.method == 'open') unawaited(open(call.arguments));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await open(await channel.invokeMethod('ready', widget.initialRequest));
      } on PlatformException catch (error) {
        AppLogger.warning('快捷入口初始化失败: $error');
      }
    });
  }

  Future<void> open(dynamic request) async {
    if (!mounted || request is! Map || request['id'] is! String) return;
    final String id = request['id'];
    if (_dispatching == id) return;
    _dispatching = id;
    WidgetsBinding.instance.addPostFrameCallback((_) => _dispatching = null);
    WidgetsBinding.instance.scheduleFrame();
    final source = ActionHost._source(request['source']);
    final owner = Object();
    final result = await ref
        .read(actionExecutorProvider)
        .run(
          id,
          source,
          // 只有实际打开目标的请求才能接管返回行为。
          onNavigated: () {
            _returnOwner = owner;
            _backgroundOnResume = false;
          },
        );
    if (!mounted || result == ActionResult.active) return;
    if (result == ActionResult.denied ||
        result == ActionResult.unavailable ||
        result == ActionResult.failed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(switch (result) {
            ActionResult.denied =>
              '${context.l10n.permissionDenied} · ${context.l10n.actionAllow}',
            ActionResult.failed => context.l10n.loadFailed,
            _ => context.l10n.actionUnavailable,
          }),
        ),
      );
      return;
    }
    if (PlatformUtils.isIOS) return;
    if (result == ActionResult.cancelled) {
      if (_returnOwner != null) return;
    } else if (_returnOwner != owner) {
      return;
    }
    _returnOwner = null;
    if (source != ActionSource.external && source != ActionSource.control) {
      return;
    }
    if (result == ActionResult.browser) {
      // Custom Tab 启动即返回，等光序重新取得前台后再移入后台。
      _backgroundOnResume = true;
    } else {
      await ActionChannel.background();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_backgroundOnResume) return;
    _backgroundOnResume = false;
    unawaited(ActionChannel.background());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actions = ref.watch(actionsProvider);
    final settings = ref.watch(actionSettingsProvider);
    final text = context.l10n;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await channel.invokeMethod('sync', {
          'icons': {
            for (final action in actions.values)
              action.id: PlatformUtils.isIOS
                  ? settings.iconChoice(action) ?? action.emoji ?? action.id
                  : settings.glyph(action),
          },
          'titles': {
            for (final action in actions.values) action.id: action.title(text),
          },
          'slots': [
            for (final id in settings.slots)
              if (actions.containsKey(id))
                {'id': id, 'title': actions[id]!.title(text)}
              else
                <String, String>{},
          ],
          'choices': {
            for (final action in actions.values)
              if (settings.allows(action)) action.id: action.title(text),
          },
          if (PlatformUtils.isIOS) 'menuOrder': settings.menu,
          'menu': {
            for (final id in settings.menu)
              if (actions.containsKey(id)) id: actions[id]!.title(text),
          },
        });
      } on PlatformException catch (error) {
        AppLogger.warning('同步快捷入口失败: $error');
      }
    });
    return widget.child;
  }
}
