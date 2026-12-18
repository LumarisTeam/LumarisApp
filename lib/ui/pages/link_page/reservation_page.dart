import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/extensions/localization_extensions.dart';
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
    if (!isSeatReservation(widget.action.target)) return;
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
        mode: LaunchMode.inAppBrowserView,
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
          : WebViewWidget(controller: _controller),
    ),
  );
}
