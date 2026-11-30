import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/core/services/network_exception.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/features/education/apis/web_view_login_api.dart';
import 'package:ios_club_app/features/education/models/edu_api_codes.dart';
import 'package:ios_club_app/features/education/models/web_view_login_info.dart';
import 'package:ios_club_app/features/education/services/edu_cookie_service.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/ui/components/page_app_bar.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// 打开 WebView 登录页所需的参数。
class WebViewLoginArgs {
  const WebViewLoginArgs({
    required this.url,
    required this.serviceUrl,
    required this.cookieHost,
    required this.apiBaseUrl,
  });

  /// 学校统一身份认证地址。
  final String url;

  /// CAS 登录成功后的回跳地址。
  final String serviceUrl;

  /// 登录成功后读取 Cookie 的 host。
  final String cookieHost;

  /// 当前学校的教务 API 基址（含 `/v1`）。
  final String apiBaseUrl;
}

/// 在学校统一身份认证页面完成登录，读取教务 Cookie 并换取学号。
class WebViewLoginPage extends ConsumerStatefulWidget {
  const WebViewLoginPage({super.key, required this.args});

  final WebViewLoginArgs args;

  @override
  ConsumerState<WebViewLoginPage> createState() => _WebViewLoginPageState();
}

class _WebViewLoginPageState extends ConsumerState<WebViewLoginPage> {
  WebViewController? _controller;

  bool _checkingSupport = true;
  bool _supported = false;
  bool _validating = false;
  bool _completed = false;
  bool _loadFailed = false;

  double _progress = 0;
  String? _hint;
  String? _currentStudentUrl;
  String? _lastFailedUrl;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    final supported = await EduCookieService.supportsWebViewLogin();
    if (!mounted) {
      return;
    }
    if (!supported) {
      setState(() {
        _checkingSupport = false;
        _supported = false;
      });
      return;
    }

    try {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (url) {
              if (!mounted) return;
              setState(() {
                _loadFailed = false;
                _hint = context.l10n.webViewLoginHint;
              });
            },
            onPageFinished: (url) => unawaited(_onPageChanged(url)),
            onUrlChange: (change) => unawaited(_onPageChanged(change.url)),
            onProgress: (progress) {
              if (!mounted) return;
              final value = progress / 100;
              if (value != _progress) {
                setState(() => _progress = value);
              }
            },
            onWebResourceError: (error) {
              if (!(error.isForMainFrame ?? true)) return;
              if (!mounted) return;
              setState(() {
                _loadFailed = true;
                _hint = context.l10n.webViewLoginNetworkError;
              });
            },
          ),
        )
        ..loadRequest(Uri.parse(widget.args.url));

      if (!mounted) return;
      setState(() {
        _checkingSupport = false;
        _supported = true;
        _controller = controller;
        _hint = context.l10n.webViewLoginHint;
      });
    } catch (e, stackTrace) {
      AppLogger.error('创建 WebView 失败', error: e, stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _checkingSupport = false;
        _supported = false;
      });
    }
  }

  Future<void> _onPageChanged(String? url) async {
    if (url == null || _validating || _completed) return;

    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (uri.host.toLowerCase() != widget.args.cookieHost.toLowerCase()) return;
    if (!uri.path.startsWith('/student')) return;

    _currentStudentUrl = url;
    if (_lastFailedUrl == url) return;

    await _validate(url);
  }

  Future<void> _validate(String url) async {
    if (_validating || _completed) return;

    final l10n = context.l10n;
    setState(() {
      _validating = true;
      _hint = l10n.webViewLoginValidating;
    });

    try {
      final cookie = await _readCookieWithRetry(url);
      if (!mounted) return;
      if (cookie == null) {
        setState(() {
          _hint = l10n.webViewLoginWaitingCookie;
        });
        return;
      }

      final studentId = await WebViewLoginApi.validateCookie(
        baseUrl: widget.args.apiBaseUrl,
        cookie: cookie,
      );
      if (!mounted) return;

      _completed = true;
      context.pop(WebViewLoginResult(studentId: studentId, cookie: cookie));
    } on NetworkException catch (e) {
      if (!mounted) return;
      _lastFailedUrl = url;
      setState(() {
        _hint = _mapError(e);
      });
    } catch (e, stackTrace) {
      AppLogger.error('WebView 登录校验失败', error: e, stackTrace: stackTrace);
      if (!mounted) return;
      _lastFailedUrl = url;
      setState(() {
        _hint = context.l10n.webViewLoginNetworkError;
      });
    } finally {
      if (mounted) {
        setState(() => _validating = false);
      }
    }
  }

  Future<String?> _readCookieWithRetry(String url) async {
    for (var attempt = 0; attempt < 10; attempt++) {
      final cookie = await EduCookieService.readEduCookie(currentUrl: url);
      if (cookie != null) {
        return cookie;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return null;
  }

  String _mapError(NetworkException error) {
    final l10n = context.l10n;
    final statusCode = error.statusCode;
    final apiCode = error.apiCode;

    if (apiCode == EduApiCodes.authFailed || statusCode == 401) {
      return l10n.webViewLoginInvalidSession;
    }
    if (apiCode == EduApiCodes.rateLimited || statusCode == 429) {
      return l10n.webViewLoginRateLimited;
    }
    if (apiCode == EduApiCodes.internalError ||
        apiCode == EduApiCodes.upstreamError ||
        (statusCode != null && statusCode >= 500)) {
      return l10n.webViewLoginServiceUnavailable;
    }
    if (apiCode == EduApiCodes.paramError || statusCode == 400) {
      return l10n.webViewLoginUnsupported;
    }
    return l10n.webViewLoginNetworkError;
  }

  void _retryValidation() {
    final url = _currentStudentUrl;
    if (url == null || _validating) return;
    _lastFailedUrl = null;
    unawaited(_validate(url));
  }

  void _reload() {
    final controller = _controller;
    if (controller == null) {
      unawaited(_prepare());
      return;
    }
    setState(() {
      _lastFailedUrl = null;
      _loadFailed = false;
      _hint = context.l10n.webViewLoginHint;
    });
    unawaited(controller.reload());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: PageAppBar(
        title: l10n.webViewLoginTitle,
        actions: <Widget>[
          IconButton(
            onPressed: _checkingSupport || !_supported ? null : _reload,
            icon: const Icon(CupertinoIcons.refresh),
            tooltip: l10n.webViewLoginRetry,
          ),
        ],
      ),
      body: _buildBody(l10n),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (_checkingSupport) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!_supported) {
      return _buildMessage(
        icon: CupertinoIcons.exclamationmark_circle,
        message: l10n.webViewLoginUnsupported,
        onRetry: null,
      );
    }

    final controller = _controller;
    if (controller == null) {
      return _buildMessage(
        icon: CupertinoIcons.exclamationmark_circle,
        message: l10n.webViewLoginNetworkError,
        onRetry: _reload,
      );
    }

    return Stack(
      children: <Widget>[
        Column(
          children: <Widget>[
            if (_progress > 0 && _progress < 1)
              LinearProgressIndicator(value: _progress),
            Expanded(child: WebViewWidget(controller: controller)),
          ],
        ),
        if (_validating)
          const Positioned.fill(
            child: AbsorbPointer(
              child: ColoredBox(
                color: Colors.black45,
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(child: _buildHintBar(l10n)),
        ),
      ],
    );
  }

  Widget _buildHintBar(AppLocalizations l10n) {
    final colors = context.mc.colors;
    final showRetry = !_validating && _currentStudentUrl != null;
    final showReload = _loadFailed && !_validating;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: colors.background.withValues(alpha: 0.92),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              _hint ?? l10n.webViewLoginHint,
              style: TextStyle(fontSize: 13, color: colors.secondaryLabel),
              textAlign: TextAlign.center,
            ),
          ),
          if (showRetry)
            TextButton(
              onPressed: _retryValidation,
              child: Text(l10n.webViewLoginRetry),
            )
          else if (showReload)
            TextButton(onPressed: _reload, child: Text(l10n.webViewLoginRetry)),
        ],
      ),
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String message,
    required VoidCallback? onRetry,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 40),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...<Widget>[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onRetry,
                child: Text(context.l10n.webViewLoginRetry),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
