import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/apis/web_view_login_api.dart';
import 'package:ios_club_app/features/education/models/edu_api_codes.dart';
import 'package:ios_club_app/features/education/models/login_mode.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/models/web_view_login_info.dart';
import 'package:ios_club_app/features/education/services/auth_service.dart';
import 'package:ios_club_app/features/education/services/edu_cookie_service.dart';
import 'package:ios_club_app/features/education/services/education_refresh_service.dart';
import 'package:ios_club_app/features/education/services/login_mode_service.dart';
import 'package:ios_club_app/core/services/network_exception.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/auth_state_notifier.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/ui/pages/login_page/web_view_login_page.dart';
import 'package:ios_club_app/ui/components/school_selector.dart';
import 'package:ios_club_app/ui/components/loading_state_view.dart';
import 'package:ios_club_app/ui/components/optimized_image.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ios_club_app/core/services/secure_storage_service.dart';

import '../../../core/utils/error_message_resolver.dart';

/// 登录页的两种形态：WebView 统一身份认证 / 账号密码。
enum LoginScreenMode { webview, password }

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _obscureText = true;
  bool _isLoading = false;
  bool _hasAcceptedAgreement = false;
  late School _selectedSchool;
  late LoginMode _loginMode;

  /// 解析完成前为 null，页面显示一个小的加载态。
  LoginScreenMode? _mode;

  /// Android 系统 WebView 不支持 `GET_COOKIE_INFO` 时自动回退密码登录。
  bool _webViewFallbackToPassword = false;

  /// 只有西建大有研究生系统；其它学校的后端不认这个选择。
  bool get _supportsGraduateMode =>
      _selectedSchool.code.toUpperCase() == School.defaultCode;

  @override
  void initState() {
    super.initState();
    _selectedSchool =
        ref.read(settingsStoreProvider.notifier).currentSchool ??
        School.fallbackList.first;
    // 记住上一次登录选择的系统类型，方便再次登录时直接沿用。
    _loginMode = _supportsGraduateMode
        ? LoginModeService.current
        : LoginMode.undergraduate;
    unawaited(_resolveMode());
  }

  Future<void> _resolveMode() async {
    var mode = LoginScreenMode.password;
    var fallback = false;

    if (PlatformUtils.isIOS || PlatformUtils.isMacOS) {
      mode = LoginScreenMode.webview;
    } else if (PlatformUtils.isAndroid) {
      final supported = await EduCookieService.supportsWebViewLogin();
      if (supported) {
        mode = LoginScreenMode.webview;
      } else {
        mode = LoginScreenMode.password;
        fallback = true;
      }
    }

    if (!mounted) return;
    setState(() {
      _mode = mode;
      _webViewFallbackToPassword = fallback;
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    switch (_mode) {
      case LoginScreenMode.webview:
        await _loginWithWebView();
      case LoginScreenMode.password:
        await _loginWithPassword();
      case null:
        return;
    }
  }

  Future<void> _loginWithPassword() async {
    if (_usernameController.text.isEmpty || _passwordController.text.isEmpty) {
      McFeedback.showMessage(context, message: context.l10n.emptyCredentials);
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      AppLogger.debug('[LoginPage] 开始登录');

      // 登录教务系统账号（添加超时保护：最多20秒）
      AppLogger.debug('[LoginPage] 登录教务系统');
      final eduLoginSuccess = await _loginToEduSystem().timeout(
        const Duration(seconds: 20),
        onTimeout: () {
          AppLogger.warning('[LoginPage] 教务系统登录超时');
          if (mounted) {
            McFeedback.showMessage(
              context,
              message: context.l10n.loginTimeoutEdu,
            );
          }
          return false;
        },
      );

      // 检查登录结果
      if (!eduLoginSuccess) {
        return;
      }

      // 保存登录信息
      final saveLoginInfoSuccess = await _saveLoginInfo();

      if (!saveLoginInfoSuccess && mounted) {
        McFeedback.showMessage(
          context,
          message: context.l10n.loginSecurityStorageUnavailable,
        );
      }

      // 登录成功同时记录协议已同意
      await ref
          .read(settingsStoreProvider.notifier)
          .setHasAcceptedAgreement(true);

      // 登录成功，返回上一页并传递成功标志
      if (mounted) {
        AppRouter.pop(true);
      }

      AppLogger.debug('[LoginPage] 登录成功');
    } on TimeoutException catch (e) {
      AppLogger.warning('[LoginPage] 登录超时: $e');
      if (mounted) {
        McFeedback.showMessage(context, message: context.l10n.loginTimeout);
      }
    } catch (e, stackTrace) {
      AppLogger.error('[LoginPage] 登录失败', error: e, stackTrace: stackTrace);
      if (mounted) {
        final AppLocalizations l10n = context.l10n;
        McFeedback.showMessage(
          context,
          message: resolveEduErrorMessage(
            e,
            l10n,
            fallback: l10n.unknownError,
            isLogin: true,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loginWithWebView() async {
    final l10n = context.l10n;
    if (_supportsGraduateMode && _loginMode == LoginMode.graduate) {
      McFeedback.showMessage(context, message: l10n.graduateWebViewUnsupported);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final info = await WebViewLoginApi.getLoginUrl(
        baseUrl: _selectedSchool.website,
      );
      if (!mounted) return;

      final result = await AppRouter.push<WebViewLoginResult>(
        AppRoutes.loginWebview,
        extra: WebViewLoginArgs(
          url: info.url,
          serviceUrl: info.serviceUrl,
          cookieHost: info.cookieHost,
          apiBaseUrl: _selectedSchool.website,
        ),
      );
      if (!mounted) return;
      if (result == null) {
        // 用户取消，不动现有会话。
        return;
      }

      // 校验成功后才清旧会话，避免用户中途取消时把现有登录态清掉。
      await ref
          .read(settingsStoreProvider.notifier)
          .prepareSchoolForLogin(_selectedSchool);
      await PrefsService.instance.remove(PrefsKeys.GUEST_COURSE_DATA);

      final persisted = await AuthService.loginWithWebView(
        studentId: result.studentId,
        cookie: result.cookie,
      );
      if (!mounted) return;
      if (!persisted) {
        McFeedback.showMessage(context, message: l10n.loginFailed);
        return;
      }

      await ref
          .read(userStoreProvider.notifier)
          .setUserData(
            UserData(studentId: result.studentId, cookie: result.cookie),
          );
      await ref
          .read(settingsStoreProvider.notifier)
          .setHasAcceptedAgreement(true);

      // 数据刷新失败不影响登录结果。
      await EducationRefreshService.refreshWithExistingSession();

      if (!mounted) return;
      ref.read(authStateNotifierProvider.notifier).reset();
      AppRouter.pop(true);
    } on NetworkException catch (e) {
      if (mounted) {
        McFeedback.showMessage(context, message: _mapWebViewError(e, l10n));
      }
    } catch (e, stackTrace) {
      AppLogger.error(
        '[LoginPage] WebView 登录失败',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        McFeedback.showMessage(context, message: l10n.unknownError);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _mapWebViewError(NetworkException error, AppLocalizations l10n) {
    final statusCode = error.statusCode;
    final apiCode = error.apiCode;

    if (apiCode == EduApiCodes.rateLimited || statusCode == 429) {
      return l10n.webViewLoginRateLimited;
    }
    if (apiCode == EduApiCodes.paramError ||
        statusCode == 400 ||
        statusCode == 404) {
      return l10n.webViewLoginUnsupported;
    }
    if ((statusCode != null && statusCode >= 500) ||
        apiCode == EduApiCodes.internalError ||
        apiCode == EduApiCodes.upstreamError) {
      return l10n.webViewLoginServiceUnavailable;
    }
    return l10n.webViewLoginNetworkError;
  }

  /// 登录教务系统
  /// 返回 true 表示登录 API 调用成功（数据刷新失败不影响登录状态）
  Future<bool> _loginToEduSystem() async {
    await ref
        .read(settingsStoreProvider.notifier)
        .prepareSchoolForLogin(_selectedSchool);
    await PrefsService.instance.remove(PrefsKeys.GUEST_COURSE_DATA);

    final loginResult = await AuthService.loginFromData(
      _usernameController.text,
      _passwordController.text,
      mode: _supportsGraduateMode ? _loginMode : LoginMode.undergraduate,
    );

    if (!loginResult) {
      if (mounted) {
        McFeedback.showMessage(context, message: context.l10n.loginFailed);
      }
      return false;
    }

    // 数据刷新失败不影响登录结果
    await EducationRefreshService.refreshWithExistingSession();

    return true;
  }

  /// 保存登录信息
  Future<bool> _saveLoginInfo() async {
    final prefs = PrefsService.instance;
    final secureStorage = SecureStorageService.instance;
    var saveSuccess = true;

    await prefs.setString(PrefsKeys.USERNAME, _usernameController.text);
    saveSuccess =
        await secureStorage.write(
          key: PrefsKeys.USERNAME,
          value: _usernameController.text,
        ) &&
        saveSuccess;
    saveSuccess =
        await secureStorage.write(
          key: PrefsKeys.PASSWORD,
          value: _passwordController.text,
        ) &&
        saveSuccess;

    final userDataString = prefs.getString(PrefsKeys.USER_DATA);

    if (userDataString != null) {
      final userData = jsonDecode(userDataString);
      await ref
          .read(userStoreProvider.notifier)
          .setUserData(UserData.fromJson(userData));
    }

    return saveSuccess;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    // 输入框本身设为透明（见 _buildCupertinoLikeTextField），分组背景由容器绘制，
    // 这样圆角才能显现出来；颜色沿用主题里输入框的填充色。
    final groupBackgroundColor = colors.input;
    final schools =
        ref.watch(schoolListProvider).valueOrNull ?? School.fallbackList;
    final bool canSubmit =
        _hasAcceptedAgreement &&
        _mode != null &&
        !(_mode == LoginScreenMode.webview &&
            _supportsGraduateMode &&
            _loginMode == LoginMode.graduate);

    if (_isLoading) {
      return Scaffold(
        body: Center(
          child: LoadingStateView(
            title: l10n.loggingIn,
            subtitle: l10n.loggingInSubtitle,
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => AppRouter.pop(),
          icon: Icon(
            CupertinoIcons.chevron_back,
            color: Theme.of(context).textTheme.bodyLarge?.color,
          ),
        ),
      ),
      extendBodyBehindAppBar: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(height: 20),
            // Logo
            McSmoothCorners.clip(
              borderRadius: McRadii.tileBorder,
              child: LazyLoadImage.assets(
                'assets/icon.webp',
                width: 100,
                height: 100,
              ),
            ),
            const SizedBox(height: 24),
            // Title
            Text(
              l10n.loginTitle,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _mode == LoginScreenMode.webview
                  ? l10n.webViewLoginHint
                  : l10n.loginSubtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Theme.of(
                  context,
                ).textTheme.bodyMedium?.color?.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 40),

            // School Selector
            Container(
              decoration: BoxDecoration(
                color: groupBackgroundColor,
                borderRadius: McRadii.navigationBorder,
              ),
              child: SchoolSelector(
                selectedSchool: _selectedSchool,
                schools: schools,
                onChanged: (school) {
                  setState(() {
                    _selectedSchool = school;
                    if (school.code.toUpperCase() != School.defaultCode) {
                      // 其它学校没有研究生系统，切走后强制回到本科生
                      _loginMode = LoginMode.undergraduate;
                    }
                  });
                },
              ),
            ),

            const SizedBox(height: 12),

            if (_supportsGraduateMode) ...[
              _buildLoginModeSelector(context, l10n),
              const SizedBox(height: 12),
            ],

            if (_webViewFallbackToPassword) ...[
              Text(
                l10n.webViewLoginFallbackToPassword,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: colors.secondaryLabel),
              ),
              const SizedBox(height: 12),
            ],

            if (_mode == null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: groupBackgroundColor,
                  borderRadius: McRadii.navigationBorder,
                ),
                // 这里刻意用静态占位而不是 CircularProgressIndicator：
                // 原生通道在 widget 测试里可能永不返回，旋转动画会让
                // pumpAndSettle 永远无法收敛。
                child: Center(
                  child: Text(
                    l10n.loading,
                    style: TextStyle(color: colors.secondaryLabel),
                  ),
                ),
              )
            else if (_mode == LoginScreenMode.webview)
              _buildWebViewLoginCard(l10n, groupBackgroundColor)
            else
              // Grouped Inputs
              Container(
                decoration: BoxDecoration(
                  color: groupBackgroundColor,
                  borderRadius: McRadii.navigationBorder,
                ),
                child: Column(
                  children: [
                    _buildCupertinoLikeTextField(
                      context,
                      controller: _usernameController,
                      hintText: l10n.studentId,
                      icon: CupertinoIcons.person,
                      isFirst: true,
                      isLast: false,
                    ),
                    _buildCupertinoLikeTextField(
                      context,
                      controller: _passwordController,
                      hintText: l10n.password,
                      icon: CupertinoIcons.lock,
                      obscureText: _obscureText,
                      isPassword: true,
                      isFirst: false,
                      isLast: true,
                    ),
                  ],
                ),
              ),

            const SizedBox(height: 16),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: _hasAcceptedAgreement,
                            onChanged: (v) => setState(
                              () => _hasAcceptedAgreement = v ?? false,
                            ),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              style: TextStyle(
                                fontSize: 13,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.color
                                    ?.withValues(alpha: 0.6),
                              ),
                              children: [
                                TextSpan(text: l10n.loginAgreementPrefix),
                                TextSpan(
                                  text: '《${l10n.userAgreement}》',
                                  style: TextStyle(color: colors.primary),
                                  recognizer: TapGestureRecognizer()
                                    ..onTap = () =>
                                        AppRouter.push(AppRoutes.userAgreement),
                                ),
                                const TextSpan(text: ' 和 '),
                                TextSpan(
                                  text: '《${l10n.privacyPolicy}》',
                                  style: TextStyle(color: colors.primary),
                                  recognizer: TapGestureRecognizer()
                                    ..onTap = () =>
                                        AppRouter.push(AppRoutes.privacyPolicy),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_mode == LoginScreenMode.password &&
                    _supportsGraduateMode &&
                    _loginMode == LoginMode.undergraduate)
                  TextButton(
                    onPressed: () async {
                      const url =
                          'https://swjw.xauat.edu.cn/security-center/password-reset/identity-check-form';
                      if (await canLaunchUrl(Uri.parse(url))) {
                        await launchUrl(
                          Uri.parse(url),
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    },
                    child: Text(l10n.forgotPassword),
                  ),
              ],
            ),

            const SizedBox(height: 24),

            // Login Button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: CupertinoButton.filled(
                onPressed: canSubmit ? _login : null,
                child: Text(
                  l10n.loginTitle,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 本科生 / 研究生系统选择。
  ///
  /// 只有西建大支持；选择结果在登录成功时写入偏好，后续请求由
  /// `EduHttpClient` 自动带上 `x-loginMode` 头。
  Widget _buildLoginModeSelector(BuildContext context, AppLocalizations l10n) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: CupertinoSlidingSegmentedControl<LoginMode>(
            proportionalWidth: true,
            groupValue: _loginMode,
            onValueChanged: (mode) {
              if (mode == null || mode == _loginMode) {
                return;
              }
              setState(() => _loginMode = mode);
            },
            children: <LoginMode, Widget>{
              LoginMode.undergraduate: _buildLoginModeSegment(
                l10n.undergraduateSystem,
                LoginMode.undergraduate,
              ),
              LoginMode.graduate: _buildLoginModeSegment(
                l10n.graduateSystem,
                LoginMode.graduate,
              ),
            },
          ),
        ),
        if (_loginMode == LoginMode.graduate) ...[
          const SizedBox(height: 8),
          Text(
            _mode == LoginScreenMode.webview
                ? l10n.graduateWebViewUnsupported
                : l10n.graduateSystemHint,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(
                context,
              ).textTheme.bodyMedium?.color?.withValues(alpha: 0.6),
            ),
          ),
        ],
      ],
    );
  }

  /// WebView 模式下的说明卡片，替代账号密码输入框。
  Widget _buildWebViewLoginCard(AppLocalizations l10n, Color backgroundColor) {
    final colors = context.mc.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: McRadii.navigationBorder,
      ),
      child: Row(
        children: <Widget>[
          Icon(CupertinoIcons.lock_shield, size: 24, color: colors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              l10n.webViewLoginHint,
              style: TextStyle(fontSize: 14, color: colors.secondaryLabel),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginModeSegment(String label, LoginMode mode) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 14,
        fontWeight: _loginMode == mode ? FontWeight.w600 : null,
      ),
    );
  }

  Widget _buildCupertinoLikeTextField(
    BuildContext context, {
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    bool obscureText = false,
    bool isPassword = false,
    bool isFirst = false,
    bool isLast = false,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      style: const TextStyle(fontSize: 17),
      decoration: InputDecoration(
        // 关闭主题默认的填充，背景与圆角由外层分组容器负责绘制。
        filled: false,
        hintText: hintText,
        hintStyle: TextStyle(
          color: Theme.of(
            context,
          ).textTheme.bodyMedium?.color?.withValues(alpha: 0.4),
        ),
        prefixIcon: Icon(
          icon,
          color: Theme.of(
            context,
          ).textTheme.bodyMedium?.color?.withValues(alpha: 0.5),
          size: 22,
        ),
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(
                  obscureText ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
                  color: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.color?.withValues(alpha: 0.5),
                  size: 20,
                ),
                onPressed: () {
                  setState(() {
                    _obscureText = !_obscureText;
                  });
                },
              )
            : null,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 16,
          horizontal: 16,
        ),
        isDense: true,
      ),
    );
  }
}
