import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show TextInput;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/models/login_mode.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/features/education/services/auth_service.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/education_refresh_service.dart';
import 'package:ios_club_app/features/education/services/login_mode_service.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/ui/components/school_selector.dart';
import 'package:ios_club_app/ui/components/loading_state_view.dart';
import 'package:ios_club_app/ui/components/optimized_image.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ios_club_app/core/services/secure_storage_service.dart';

import '../../../core/utils/error_message_resolver.dart';
import '../../../core/utils/platform_utils.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  static const Duration _loginTimeout = Duration(seconds: 20);
  static const Duration _refreshTimeout = Duration(seconds: 10);

  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _hasAcceptedAgreement = false;
  late School _selectedSchool;
  late LoginMode _loginMode;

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
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_usernameController.text.isEmpty || _passwordController.text.isEmpty) {
      McFeedback.showMessage(context, message: context.l10n.emptyCredentials);
      return;
    }

    setState(() {
      _isLoading = true;
    });

    // 登录途中用户可能返回上一页，页面销毁后不能再用 ref，先取出需要的对象。
    final username = _usernameController.text;
    final password = _passwordController.text;
    final settingsStore = ref.read(settingsStoreProvider.notifier);
    final userStore = ref.read(userStoreProvider.notifier);

    try {
      AppLogger.debug('[LoginPage] 开始登录教务系统');
      final eduLoginSuccess = await _loginToEduSystem(
        settingsStore,
        username,
        password,
      );

      // 检查登录结果
      if (!eduLoginSuccess) {
        if (mounted) {
          McFeedback.showMessage(context, message: context.l10n.loginFailed);
        }
        return;
      }

      if (mounted && PlatformUtils.isMobile) {
        TextInput.finishAutofillContext();
      }

      // 会话已写入本地，必须先保存账号密码，再做可能很慢的数据刷新；
      // 否则中途失败会留下“已登录但无法自动续登”的状态。
      final saveLoginInfoSuccess = await _saveLoginInfo(
        userStore,
        username,
        password,
      );

      if (!saveLoginInfoSuccess && mounted) {
        McFeedback.showMessage(
          context,
          message: context.l10n.loginSecurityStorageUnavailable,
        );
      }

      // 登录成功同时记录协议已同意
      await settingsStore.setHasAcceptedAgreement(true);

      // 数据刷新失败或过慢都不影响登录结果，超时后让它在后台继续。
      await EducationRefreshService.refreshWithExistingSession().timeout(
        _refreshTimeout,
        onTimeout: () {
          AppLogger.warning('[LoginPage] 登录后刷新数据较慢，转为后台继续');
          return false;
        },
      );

      // 登录成功，返回上一页并传递成功标志
      if (mounted) {
        AppRouter.pop(true);
      }

      AppLogger.debug('[LoginPage] 登录成功');
    } on TimeoutException catch (e) {
      AppLogger.warning('[LoginPage] 登录超时: $e');
      if (mounted) {
        McFeedback.showMessage(context, message: context.l10n.loginTimeoutEdu);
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

  /// 登录教务系统，返回登录是否成功。
  ///
  /// 超时只覆盖登录本身，并会作废这次登录：迟到的响应不会再写入会话。
  Future<bool> _loginToEduSystem(
    SettingsStore settingsStore,
    String username,
    String password,
  ) async {
    final school = _selectedSchool;
    final mode = _supportsGraduateMode ? _loginMode : LoginMode.undergraduate;
    var timedOut = false;
    int? epoch;

    Future<bool> attempt() async {
      await settingsStore.prepareSchoolForLogin(school);
      await PrefsService.instance.remove(PrefsKeys.GUEST_COURSE_DATA);
      if (timedOut) return false;

      epoch = AuthSessionGuard.epoch;
      return AuthService.loginFromData(username, password, mode: mode);
    }

    return attempt().timeout(
      _loginTimeout,
      onTimeout: () {
        timedOut = true;
        // 只作废本次登录，避免误伤用户之后重新发起的登录。
        final attemptEpoch = epoch;
        if (attemptEpoch != null && AuthSessionGuard.isCurrent(attemptEpoch)) {
          AuthSessionGuard.invalidate();
        }
        throw TimeoutException('教务系统登录超时', _loginTimeout);
      },
    );
  }

  /// 保存登录信息
  Future<bool> _saveLoginInfo(
    UserStore userStore,
    String username,
    String password,
  ) async {
    final prefs = PrefsService.instance;
    final secureStorage = SecureStorageService.instance;
    var saveSuccess = true;

    await prefs.setString(PrefsKeys.USERNAME, username);
    saveSuccess =
        await secureStorage.write(key: PrefsKeys.USERNAME, value: username) &&
        saveSuccess;
    saveSuccess =
        await secureStorage.write(key: PrefsKeys.PASSWORD, value: password) &&
        saveSuccess;

    final userDataString = prefs.getString(PrefsKeys.USER_DATA);

    if (userDataString != null) {
      final userData = jsonDecode(userDataString);
      await userStore.setUserData(UserData.fromJson(userData));
    }

    return saveSuccess;
  }

  @override
  Widget build(BuildContext context) {
    final page = _buildPage(context);
    if (!PlatformUtils.isMobile) return page;
    return AutofillGroup(
      onDisposeAction: AutofillContextAction.cancel,
      child: page,
    );
  }

  Widget _buildPage(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    // 输入框本身设为透明（见 _buildCupertinoLikeTextField），分组背景由容器绘制，
    // 这样圆角才能显现出来；颜色沿用主题里输入框的填充色。
    final groupBackgroundColor = colors.input;
    final schools =
        ref.watch(schoolListProvider).valueOrNull ?? School.fallbackList;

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
              l10n.loginSubtitle,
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

            // Grouped Inputs
            McFormSection(
              children: [
                McField.text(
                  controller: _usernameController,
                  placeholder: l10n.studentId,
                  prefix: const Icon(CupertinoIcons.person),
                  textInputAction: TextInputAction.next,
                  autofillHints: PlatformUtils.isMobile
                      ? const [AutofillHints.username]
                      : null,
                ),
                McField.password(
                  controller: _passwordController,
                  placeholder: l10n.password,
                  prefix: const Icon(CupertinoIcons.lock),
                  textInputAction: TextInputAction.done,
                  autofillHints: PlatformUtils.isMobile
                      ? const [AutofillHints.password]
                      : null,
                ),
              ],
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
                          width: 44,
                          height: 44,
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
                if (_supportsGraduateMode &&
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
                onPressed: _hasAcceptedAgreement ? _login : null,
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
          child: McSegmentedControl<LoginMode>(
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
            l10n.graduateSystemHint,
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

  Widget _buildLoginModeSegment(String label, LoginMode mode) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 14,
        fontWeight: _loginMode == mode ? FontWeight.w600 : null,
      ),
    );
  }
}
