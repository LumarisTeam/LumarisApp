import 'dart:async';

import '../../components/page_app_bar.dart';
import '../../components/settings_group.dart';
import '../../theme/app_theme_color.dart';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/core/utils/request_cache.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/ui/pages/setting_page/version_setting.dart';
import 'package:ios_club_app/features/education/services/education_cache_service.dart';
import 'package:ios_club_app/features/education/services/education_refresh_service.dart';
import 'package:ios_club_app/features/system/permissions/course_feature_permissions.dart';
import 'package:ios_club_app/features/system/widget_settings_service.dart';
import 'package:ios_club_app/ui/components/permissions/course_feature_permission_tile.dart';
import 'package:ios_club_app/platform/android/background_service.dart';
import 'package:ios_club_app/platform/ios/background_service.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/user_store.dart';

import 'package:ios_club_app/ui/pages/setting_page/show_tomorrow_setting.dart';
import 'package:ios_club_app/ui/pages/setting_page/remind_setting.dart';

import 'package:ios_club_app/ui/pages/setting_page/home_page_setting.dart';
import 'package:ios_club_app/ui/pages/setting_page/font_family_setting.dart';
import 'package:ios_club_app/ui/pages/setting_page/language_setting.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingPage extends ConsumerStatefulWidget {
  const SettingPage({super.key});

  @override
  ConsumerState<SettingPage> createState() => _SettingPageState();
}

class _SettingPageState extends ConsumerState<SettingPage> {
  StreamSubscription<WidgetPinOutcome>? _pinOutcomeSubscription;
  bool _isRefreshingEducation = false;

  @override
  void initState() {
    super.initState();
    _pinOutcomeSubscription = WidgetSettingsService.onPinOutcome.listen(
      _handlePinOutcome,
    );
  }

  @override
  void dispose() {
    _pinOutcomeSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    final userState = ref.watch(userStoreProvider);
    final userStore = ref.read(userStoreProvider.notifier);
    final settings = ref.watch(settingsStoreProvider);
    final settingsStore = ref.read(settingsStoreProvider.notifier);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: PageAppBar(title: context.l10n.settings),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isTablet = constraints.maxWidth > 600;
          final horizontalPadding = isTablet ? 32.0 : 16.0;
          final mediaPadding = MediaQuery.paddingOf(context);

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              mediaPadding.top,
              horizontalPadding,
              mediaPadding.bottom,
            ),
            child: Column(
              children: [
                const SizedBox(height: 24),
                _buildAppHeader(context),
                const SizedBox(height: 32),
                SettingsSectionTitle(title: context.l10n.basicSettings),
                const SizedBox(height: 12),
                SettingsGroup(
                  dividerIndent: McSpacing.listDividerIndentWithLeading,
                  children: [
                    _buildRefreshTile(context),
                    _buildThemeModeTile(context, settings, settingsStore),
                    _buildThemeColorTile(context, settings, settingsStore),
                    const LanguageSetting(),
                    const ShowTomorrowSetting(),
                    if (PlatformUtils.isMobile) const RemindSetting(),
                    if (PlatformUtils.isAndroid)
                      const CourseFeaturePermissionTile(
                        feature: CourseFeaturePermission.reminder,
                      ),
                    const HomePageSetting(),
                    if (PlatformUtils.isMobile) _buildPermissionTile(context),
                    if (PlatformUtils.isDesktop && !PlatformUtils.isMacOS)
                      const FontFamilySetting(),
                  ],
                ),
                const SizedBox(height: 24),
                SettingsSectionTitle(title: context.l10n.version),
                const SizedBox(height: 12),
                SettingsGroup(children: [const VersionSetting()]),
                const SizedBox(height: 24),
                if (PlatformUtils.isMobile)
                  SettingsSectionTitle(title: context.l10n.widgets),
                if (PlatformUtils.isMobile) const SizedBox(height: 12),
                if (PlatformUtils.isMobile)
                  SettingsGroup(
                    children: [
                      _buildWidgetTile(context),
                      if (PlatformUtils.isAndroid)
                        const CourseFeaturePermissionTile(
                          feature: CourseFeaturePermission.widget,
                        ),
                    ],
                  ),
                if (PlatformUtils.isMobile) const SizedBox(height: 24),
                SettingsSectionTitle(title: context.l10n.about),
                const SizedBox(height: 12),
                SettingsGroup(
                  children: [
                    _buildFeedbackTile(context),
                    _buildTeamTile(context),
                    _buildLicenseTile(context),
                    _buildPrivacyPolicyTile(context),
                    _buildUserAgreementTile(context),
                    _buildICPTile(context),
                  ],
                ),
                const SizedBox(height: 24),
                SettingsSectionTitle(title: context.l10n.other),
                const SizedBox(height: 12),
                SettingsGroup(
                  children: [
                    _buildClearCacheTile(context),
                    if (userState.isLogin) _buildLogoutTile(context, userStore),
                    if (kDebugMode)
                      McListTile(
                        borderRadius: BorderRadius.zero,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        leading: Icon(
                          CupertinoIcons.checkmark_shield,
                          size: 20,
                          color: colors.warning,
                        ),
                        title: Text(context.l10n.agreementAuthDebug),
                        subtitle: Text(context.l10n.agreementAuthDebugSubtitle),
                        subtitleTextStyle: const TextStyle(fontSize: 12),
                        trailing: CupertinoSwitch(
                          value: settings.hasAcceptedAgreement,
                          onChanged: (value) {
                            settingsStore.setHasAcceptedAgreement(value);
                          },
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 32),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAppHeader(BuildContext context) {
    final colors = context.mc.colors;

    return Column(
      children: [
        Container(
          width: 120,
          height: 120,
          decoration: ShapeDecoration(
            shape: McSmoothCorners.shape(McRadii.tileBorder),
            shadows: [
              BoxShadow(
                color: colors.shadowColor,
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: McSmoothCorners.clip(
            borderRadius: McRadii.tileBorder,
            child: const Image(
              image: AssetImage('assets/icon.webp'),
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          context.l10n.appName,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: colors.label,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.l10n.appSlogan,
          style: TextStyle(fontSize: 14, color: colors.secondaryLabel),
        ),
      ],
    );
  }

  Widget _buildRefreshTile(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.refresh,
        size: 20,
        color: context.mc.colors.primary,
      ),
      title: Text(context.l10n.refreshData),
      showChevron: true,
      onTap: () async {
        if (_isRefreshingEducation) return;
        _isRefreshingEducation = true;
        try {
          McFeedback.showMessage(context, message: context.l10n.refreshingData);
          final bool refreshed = await EducationRefreshService.refresh();
          if (refreshed) {
            await _syncHomeWidget();
          }
          if (context.mounted) {
            McFeedback.showMessage(
              context,
              message: refreshed
                  ? context.l10n.refreshDataSuccess
                  : context.l10n.refreshDataFailed,
            );
          }
        } finally {
          _isRefreshingEducation = false;
        }
      },
    );
  }

  Widget _buildThemeModeTile(
    BuildContext context,
    SettingsState settings,
    SettingsStore settingsStore,
  ) {
    final colors = context.mc.colors;

    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(CupertinoIcons.moon_stars, size: 20, color: colors.primary),
      title: Text(context.l10n.appearance),
      subtitle: Text(_themeModeLabel(context, settings.themeMode)),
      showChevron: true,
      onTap: () => _showThemeModePicker(context, settingsStore),
    );
  }

  Widget _buildThemeColorTile(
    BuildContext context,
    SettingsState settings,
    SettingsStore settingsStore,
  ) {
    final colors = context.mc.colors;
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(CupertinoIcons.paintbrush, size: 20, color: colors.primary),
      title: Text(context.l10n.appThemeColor),
      subtitle: Text(_themeColorLabel(context, settings.themeColor)),
      showChevron: true,
      onTap: () => _showThemeColorPicker(context, settingsStore),
    );
  }

  String _themeColorLabel(BuildContext context, AppThemeColor color) {
    final l10n = context.l10n;
    return switch (color) {
      AppThemeColor.blue => l10n.appThemeColorBlue,
      AppThemeColor.green => l10n.appThemeColorGreen,
      AppThemeColor.orange => l10n.appThemeColorOrange,
    };
  }

  Future<void> _showThemeColorPicker(
    BuildContext context,
    SettingsStore settingsStore,
  ) async {
    final colors = context.mc.colors;
    final current = settingsStore.themeColor;
    final selected = await showCupertinoModalPopup<AppThemeColor>(
      context: context,
      builder: (popupContext) => MediaQuery(
        data: MediaQuery.of(
          popupContext,
        ).copyWith(platformBrightness: colors.brightness),
        child: CupertinoActionSheet(
          title: Text(context.l10n.appThemeColor),
          actions: [
            for (final color in AppThemeColor.values)
              CupertinoActionSheetAction(
                onPressed: () => Navigator.of(popupContext).pop(color),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: color.colorsFor(colors.brightness).primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _themeColorLabel(context, color),
                      style: TextStyle(
                        color: color == current ? colors.primary : colors.label,
                        fontWeight: color == current
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    if (color == current) ...[
                      const SizedBox(width: 8),
                      Icon(
                        CupertinoIcons.check_mark,
                        size: 18,
                        color: colors.primary,
                      ),
                    ],
                  ],
                ),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.of(popupContext).pop(),
            child: Text(context.l10n.cancel),
          ),
        ),
      ),
    );
    if (selected != null) await settingsStore.setThemeColor(selected);
  }

  Future<void> _syncHomeWidget() async {
    if (PlatformUtils.isAndroid) {
      await BackgroundService.updateWidget();
      return;
    }

    if (PlatformUtils.isIOS) {
      await IOSBackgroundService.updateWidget();
    }
  }

  Widget _buildPermissionTile(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.checkmark_shield_fill,
        size: 20,
        color: context.mc.colors.indigo,
      ),
      title: Text(context.l10n.permissionManagement),
      subtitle: Text(context.l10n.permissionManagementSubtitle),
      showChevron: true,
      onTap: () => AppRouter.push(AppRoutes.permissions),
    );
  }

  Widget _buildFeedbackTile(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.chat_bubble_text,
        size: 20,
        color: context.mc.colors.primary,
      ),
      showChevron: true,
      title: Text(context.l10n.feedback),
      subtitle: Text(context.l10n.feedbackSubtitle),
      onTap: () {
        AppRouter.push(AppRoutes.feedback);
      },
    );
  }

  Widget _buildTeamTile(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.person_2_fill,
        size: 20,
        color: context.mc.colors.warning,
      ),
      showChevron: true,
      title: Text(context.l10n.team),
      subtitle: Text(context.l10n.teamName),
      onTap: () {
        AppRouter.push(AppRoutes.author);
      },
    );
  }

  Widget _buildLicenseTile(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.doc_text_fill,
        size: 20,
        color: context.mc.colors.success,
      ),
      showChevron: true,
      title: Text(context.l10n.openSourceLicense),
      subtitle: Text(context.l10n.mitLicense),
      onTap: () {
        AppRouter.push(AppRoutes.license);
      },
    );
  }

  Widget _buildICPTile(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.checkmark_shield_fill,
        size: 20,
        color: context.mc.colors.success,
      ),
      title: Text(context.l10n.icp),
      subtitle: Text("陕ICP备2024031872号-2A"),
      showChevron: true,
      onTap: () async {
        final Uri url = Uri.parse('https://beian.miit.gov.cn/');
        if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
          throw Exception('Could not launch $url');
        }
      },
    );
  }

  Widget _buildPrivacyPolicyTile(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.shield_fill,
        size: 20,
        color: context.mc.colors.primary,
      ),
      showChevron: true,
      title: Text(context.l10n.privacyPolicy),
      subtitle: Text(context.l10n.privacyPolicySubtitle),
      onTap: () {
        AppRouter.push(AppRoutes.privacyPolicy);
      },
    );
  }

  Widget _buildUserAgreementTile(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.doc_text_fill,
        size: 20,
        color: context.mc.colors.purple,
      ),
      showChevron: true,
      title: Text(context.l10n.userAgreement),
      subtitle: Text(context.l10n.userAgreementSubtitle),
      onTap: () {
        AppRouter.push(AppRoutes.userAgreement);
      },
    );
  }

  Widget _buildLogoutTile(BuildContext context, UserStore userStore) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.square_arrow_left,
        size: 20,
        color: context.mc.colors.tertiaryLabel,
      ),
      title: Text(context.l10n.logoutEduSystem),
      onTap: () async {
        final result = await showMcConfirmDialog(
          context: context,
          title: context.l10n.confirmLogoutTitle,
          message: context.l10n.confirmLogoutContent,
          confirmText: context.l10n.logout,
          cancelText: context.l10n.cancel,
        );

        if (result == true) {
          await userStore.logout();
          AppRouter.go(AppRoutes.profile);
        }
      },
    );
  }

  Widget _buildWidgetTile(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.square_grid_2x2_fill,
        size: 20,
        color: context.mc.colors.primary,
      ),
      title: Text(context.l10n.addToDesktop),
      showChevron: true,
      onTap: _handleWidgetSetup,
    );
  }

  /// 点击「添加到桌面」。
  ///
  /// Android 会把固定请求交给系统桌面；系统的返回值不代表添加成功（小米 / 红米 /
  /// vivo 甚至不弹确认框），真实结果由 [WidgetSettingsService.onPinOutcome]
  /// 在判定后上报。判定失败或系统不支持时退化为手动图文引导。
  /// iOS 不提供程序化添加接口，始终走图文引导。
  Future<void> _handleWidgetSetup() async {
    if (PlatformUtils.isAndroid) {
      final type = await _showWidgetTypePicker(context);
      if (type == null || !mounted) return;

      final result = await WidgetSettingsService.openWidgetSetup(type: type);
      if (!mounted) return;

      // pickerShown：请求已发出，结果等 onPinOutcome 回来再处理，避免静默无反馈。
      if (result == WidgetSetupLaunchResult.pickerShown) {
        return;
      }

      _showWidgetInstructions(ios: false);
      return;
    }

    // iOS 等平台不提供程序化添加小组件的接口，只能给出准确的手动引导。
    _showWidgetInstructions(ios: PlatformUtils.isIOS);
  }

  /// 「添加小组件到桌面」的判定结果。
  Future<void> _handlePinOutcome(WidgetPinOutcome outcome) async {
    AppLogger.debug(
      '小组件添加结果: installed=${outcome.installed} '
      'alreadyInstalled=${outcome.alreadyInstalled} reason=${outcome.reason} '
      'supported=${outcome.supported} brand=${outcome.brand} '
      'launcher=${outcome.launcher}',
    );

    if (!outcome.installed) {
      // 系统没有加上（常见于小米 / 红米缺少桌面快捷方式权限、vivo 未接厂商平台），
      // 必须给出明确引导，不能什么都不发生。
      _showWidgetInstructions(ios: false, outcome: outcome);
      return;
    }

    await _syncHomeWidget();

    if (!mounted) return;

    McFeedback.showMessage(context, message: context.l10n.widgetAddSuccess);
  }

  Future<WidgetSetupType?> _showWidgetTypePicker(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final brightness = colors.brightness;

    return showCupertinoModalPopup<WidgetSetupType>(
      context: context,
      builder: (popupContext) => MediaQuery(
        data: MediaQuery.of(
          popupContext,
        ).copyWith(platformBrightness: brightness),
        child: CupertinoActionSheet(
          title: Text(l10n.addToDesktop),
          message: Text(l10n.widgetSetupTitle),
          actions: [
            CupertinoActionSheetAction(
              onPressed: () =>
                  Navigator.of(popupContext).pop(WidgetSetupType.today),
              child: Text(
                l10n.todayScheduleLabel,
                style: TextStyle(color: colors.label),
              ),
            ),
            CupertinoActionSheetAction(
              onPressed: () =>
                  Navigator.of(popupContext).pop(WidgetSetupType.tomorrow),
              child: Text(
                l10n.tomorrowSchedule,
                style: TextStyle(color: colors.label),
              ),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.of(popupContext).pop(),
            child: Text(l10n.cancel),
          ),
        ),
      ),
    );
  }

  Widget _buildClearCacheTile(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      leading: Icon(
        CupertinoIcons.trash_fill,
        size: 20,
        color: context.mc.colors.danger,
      ),
      title: Text(context.l10n.clearCache),
      showChevron: true,
      onTap: () async {
        final result = await showMcConfirmDialog(
          context: context,
          title: context.l10n.confirmClearCacheTitle,
          message: context.l10n.confirmClearCacheContent,
          confirmText: context.l10n.clearCache,
          cancelText: context.l10n.cancel,
        );

        if (result == true) {
          if (context.mounted) {
            McFeedback.showMessage(
              context,
              message: context.l10n.clearingCache,
            );
          }

          // "清除缓存"只清数据，保留登录态。
          await EducationCacheService.clearEduCache(clearSession: false);
          await RequestCache.instance.clear();

          if (context.mounted) {
            McFeedback.showMessage(context, message: context.l10n.cacheCleared);
          }
        }
      },
    );
  }

  /// 手动添加小组件的图文引导。
  ///
  /// [ios] 为 true 时使用 iOS 主屏添加小组件的步骤，否则使用 Android 步骤。
  ///
  /// [outcome] 非空表示「系统没有加上」，需要额外说明原因；
  /// 小米 / 红米这类缺少桌面快捷方式权限的机型再补充授权提示。
  void _showWidgetInstructions({required bool ios, WidgetPinOutcome? outcome}) {
    final colors = context.mc.colors;
    final l10n = context.l10n;

    final steps = ios
        ? <String>[
            l10n.widgetSetupStep1,
            l10n.widgetSetupIosStep2,
            l10n.widgetSetupIosStep3,
            l10n.widgetSetupIosStep4,
          ]
        : <String>[
            l10n.widgetSetupStep1,
            l10n.widgetSetupStep2,
            l10n.widgetSetupStep3,
            l10n.widgetSetupStep4,
          ];

    final intro = ios
        ? l10n.widgetSetupIosUnsupported
        : outcome != null
        ? l10n.widgetSetupNotAdded
        : l10n.widgetSetupAndroidUnsupported;

    final showShortcutHint = outcome?.needsShortcutPermissionHint ?? false;

    showMcBottomSheet(
      context: context,
      builder: (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.widgetSetupTitle,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: colors.label,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            intro,
            style: TextStyle(fontSize: 16, color: colors.secondaryLabel),
          ),
          if (showShortcutHint) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.warning.withValues(alpha: 0.12),
                borderRadius: McRadii.tileBorder,
              ),
              child: Text(
                l10n.widgetSetupShortcutPermissionHint,
                style: TextStyle(fontSize: 14, color: colors.label),
              ),
            ),
          ],
          const SizedBox(height: 16),
          for (var index = 0; index < steps.length; index++) ...[
            if (index > 0) const SizedBox(height: 8),
            _buildInstructionStep(context, '${index + 1}', steps[index]),
          ],
          const SizedBox(height: 24),
          Text(
            l10n.widgetSetupTip,
            style: TextStyle(fontSize: 14, color: colors.secondaryLabel),
          ),
          if (kDebugMode && outcome != null) ...[
            const SizedBox(height: 16),
            Text(
              'debug: reason=${outcome.reason} supported=${outcome.supported} '
              'brand=${outcome.brand} launcher=${outcome.launcher}',
              style: TextStyle(fontSize: 11, color: colors.tertiaryLabel),
            ),
          ],
          if (!ios) ...[
            const SizedBox(height: 20),
            McButton.primary(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              onPressed: () {
                Navigator.of(sheetContext).pop();
                WidgetSettingsService.openHomeScreen();
              },
              child: Text(l10n.widgetSetupOpenHomeScreen),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
      showHandle: true,
      contentPadding: const EdgeInsets.all(24),
      scrollable: true,
      maxHeight: MediaQuery.sizeOf(context).height * 0.6,
    );
  }

  Widget _buildInstructionStep(
    BuildContext context,
    String step,
    String description,
  ) {
    final colors = context.mc.colors;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: colors.primary,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              step,
              style: TextStyle(
                color: colors.onAccent,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            description,
            style: TextStyle(fontSize: 16, color: colors.label),
          ),
        ),
      ],
    );
  }

  Future<void> _showThemeModePicker(
    BuildContext context,
    SettingsStore settingsStore,
  ) async {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final brightness = colors.brightness;
    final currentMode = settingsStore.themeMode;

    final selected = await showCupertinoModalPopup<ThemeMode>(
      context: context,
      builder: (popupContext) => MediaQuery(
        data: MediaQuery.of(
          popupContext,
        ).copyWith(platformBrightness: brightness),
        child: CupertinoActionSheet(
          title: Text(l10n.appearance),
          actions: [
            for (final mode in ThemeMode.values)
              CupertinoActionSheetAction(
                onPressed: () => Navigator.of(popupContext).pop(mode),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _themeModeLabel(context, mode),
                      style: TextStyle(
                        color: mode == currentMode
                            ? colors.primary
                            : colors.label,
                        fontWeight: mode == currentMode
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    if (mode == currentMode) ...[
                      const SizedBox(width: 8),
                      Icon(
                        CupertinoIcons.check_mark,
                        size: 18,
                        color: colors.primary,
                      ),
                    ],
                  ],
                ),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.of(popupContext).pop(),
            child: Text(l10n.cancel),
          ),
        ),
      ),
    );

    if (selected != null) {
      await settingsStore.setThemeMode(selected);
    }
  }

  String _themeModeLabel(BuildContext context, ThemeMode themeMode) {
    final l10n = context.l10n;

    switch (themeMode) {
      case ThemeMode.system:
        return l10n.followSystem;
      case ThemeMode.light:
        return l10n.light;
      case ThemeMode.dark:
        return l10n.dark;
    }
  }
}
