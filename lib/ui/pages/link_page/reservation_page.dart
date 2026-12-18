import 'package:flutter/services.dart';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../core/utils/platform_utils.dart';
import '../../../features/actions/app_action.dart';
import '../../../features/actions/school_actions.dart';
import '../../../features/education/services/auth_session_guard.dart';
import '../../../features/education/services/education_write_guard.dart';
import '../../../features/education/services/reservation_session.dart';
import '../../components/page_app_bar.dart';

class ReservationPage extends StatefulWidget {
  const ReservationPage({super.key, required this.action});

  final AppAction action;

  @override
  State<ReservationPage> createState() => _ReservationPageState();
}

class _ReservationPageState extends State<ReservationPage> {
  late final WebViewController _controller;
  late final EducationSessionContext _session;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _session = EducationWriteGuard.capture();
    AuthSessionGuard.revision.addListener(_checkSession);
    if (PlatformUtils.isIOS) {
      _failed = !_canOpen;
      return;
    }
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..enableZoom(true)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (!mounted || !EducationWriteGuard.isCurrent(_session)) {
              return NavigationDecision.prevent;
            }
            final uri = Uri.tryParse(request.url);
            if (uri == null ||
                uri.scheme != 'https' ||
                uri.userInfo.isNotEmpty ||
                !(uri.host == 'xauat.edu.cn' ||
                    uri.host.endsWith('.xauat.edu.cn'))) {
              if (request.isMainFrame && mounted) {
                setState(() => _failed = true);
              }
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _failed = true);
            }
          },
          onPageFinished: (url) async {
            if (!mounted || !isSeatReservation(Uri.tryParse(url))) return;
            await _controller.runJavaScript('''
            if (location.origin === 'https://libspace.xauat.edu.cn') {
              const viewport = document.querySelector('meta[name="viewport"]');
              if (viewport) viewport.content = 'width=device-width, initial-scale=1, maximum-scale=5, user-scalable=yes';
            }
          ''');
          },
        ),
      );
    _load();
  }

  bool get _canOpen =>
      _session.studentId.isNotEmpty &&
      EducationWriteGuard.isCurrent(_session) &&
      isSeatReservation(widget.action.target);

  void _checkSession() {
    if (!EducationWriteGuard.isCurrent(_session)) {
      setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    AuthSessionGuard.revision.removeListener(_checkSession);
    super.dispose();
  }

  Future<void> _load() async {
    if (!_canOpen) return;
    if (PlatformUtils.isIOS) {
      setState(() => _failed = false);
      return;
    }
    try {
      await ReservationSession.prepare(
        _session,
        () => ReservationSession.clearStorage(_controller),
      );
      if (!mounted || !EducationWriteGuard.isCurrent(_session)) return;
      if (_failed) setState(() => _failed = false);
      await _controller.loadRequest(widget.action.target!);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _openBrowser() async {
    try {
      if (await launchUrl(
        widget.action.target!,
        mode: PlatformUtils.isIOS
            ? LaunchMode.externalApplication
            : LaunchMode.inAppBrowserView,
      )) {
        return;
      }
    } catch (_) {
      if (!mounted) return;
    }
    if (mounted) {
      McFeedback.showMessage(context, message: context.l10n.loadFailed);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: PageAppBar(
      title: widget.action.title(context.l10n),
      actions: [
        IconButton(
          tooltip: context.l10n.protocolOpenInBrowser,
          icon: const Icon(CupertinoIcons.compass),
          onPressed: _openBrowser,
        ),
      ],
    ),
    body: SafeArea(
      child: _failed
          ? Center(
              child: TextButton(
                onPressed: _load,
                child: Text(
                  '${context.l10n.loadFailed} · ${context.l10n.retry}',
                ),
              ),
            )
          : PlatformUtils.isIOS
          ? _IosReservationView(
              target: widget.action.target!,
              onFailed: () => setState(() => _failed = true),
            )
          : WebViewWidget(controller: _controller),
    ),
  );
}

class _IosReservationView extends StatefulWidget {
  const _IosReservationView({required this.target, required this.onFailed});

  final Uri target;
  final VoidCallback onFailed;

  @override
  State<_IosReservationView> createState() => _IosReservationViewState();
}

class _IosReservationViewState extends State<_IosReservationView> {
  static int _nextId = 0;
  static const _viewType = 'ios_club_app/reservation';
  final String _id = (++_nextId).toString();
  late final MethodChannel _channel = MethodChannel('$_viewType/$_id');

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (mounted && call.method == 'failed') widget.onFailed();
    });
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UiKitView(
    viewType: _viewType,
    creationParamsCodec: const StandardMessageCodec(),
    creationParams: {'url': widget.target.toString(), 'id': _id},
  );
}
