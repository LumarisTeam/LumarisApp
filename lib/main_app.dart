import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/core/utils/sidebar_destination.dart';
import 'package:ios_club_app/core/services/app_service.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/features/system/update/check_update_manager.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/auth_state_notifier.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';

import 'core/utils/app_logger.dart';
import 'platform/mobile/bottom_navigation.dart';
import 'platform/tablet/tablet_navigation.dart';
import 'platform/macos/macos_shell.dart';
import 'platform/windows/windows_sidebar.dart';

class MainApp extends ConsumerStatefulWidget {
  const MainApp({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<MainApp> createState() => _MainAppState();
}

class _MainAppState extends ConsumerState<MainApp> with WidgetsBindingObserver {
  ProviderSubscription<AuthStateView>? _sessionExpirySubscription;
  bool _handlingSessionExpiry = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listenForSessionExpiry();

    if (PlatformUtils.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkForUpdatesOnStartup();
      });
    }

    // 延迟执行导航，确保路由器已经初始化
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      final prefs = PrefsService.instance;
      final initialIndex = prefs.getInt(PrefsKeys.PAGE_DATA) ?? 0;
      if (initialIndex != 0 &&
          GoRouterState.of(context).uri.path == AppRoutes.home) {
        _navigateToMainRoute(initialIndex);
      }
    });
  }

  @override
  void dispose() {
    _sessionExpirySubscription?.close();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// WebView 会话 401 时没有密码可静默重登：提示并引导回登录页。
  void _listenForSessionExpiry() {
    _sessionExpirySubscription = ref.listenManual<AuthStateView>(
      authStateNotifierProvider,
      (previous, next) {
        if (next.authState != AuthState.sessionExpired) {
          return;
        }
        if (_handlingSessionExpiry) {
          return;
        }
        _handlingSessionExpiry = true;
        // fireImmediately 可能发生在首帧之前，统一延后到帧后再弹提示/跳转。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handleSessionExpired();
        });
      },
      fireImmediately: true,
    );
  }

  void _handleSessionExpired() {
    _handlingSessionExpiry = false;
    if (!mounted) {
      return;
    }

    final location = AppRouter.currentLocation;
    if (location == AppRoutes.login || location == AppRoutes.loginWebview) {
      return;
    }

    McFeedback.showMessage(
      context,
      message: context.l10n.sessionExpiredRelogin,
    );
    unawaited(AppRouter.push(AppRoutes.login));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      // App 回到前台时，延迟刷新小组件并重新安排课程通知
      // 避免在恢复动画期间进行重度操作导致卡顿
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          TaskExecutor.updateWidget();
          TaskExecutor.checkAndSendCourseReminder();
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateSystemUIOverlayStyle();
  }

  void _updateSystemUIOverlayStyle() {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: brightness,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
      ),
    );
  }

  Future<void> _checkForUpdatesOnStartup() async {
    final result = await CheckUpdateManager.checkForUpdates();
    if (!mounted || !result.$1) {
      return;
    }

    final navigatorReady = await _waitForNavigatorContext();
    if (navigatorReady == null || !mounted) {
      return;
    }

    _showUpdateDialog(result.$2);
  }

  Future<BuildContext?> _waitForNavigatorContext() async {
    for (var attempt = 0; attempt < 10; attempt++) {
      if (!mounted) {
        return null;
      }

      final navigatorContext = AppRouter.rootNavigatorKey.currentContext;
      if (navigatorContext != null) {
        return navigatorContext;
      }

      await Future<void>.delayed(const Duration(milliseconds: 16));
    }

    return null;
  }

  BuildContext? _currentNavigatorContext() {
    return AppRouter.rootNavigatorKey.currentContext;
  }

  void _showUpdateDialog(ReleaseModel model) {
    final navigatorContext = _currentNavigatorContext();
    if (navigatorContext == null) {
      return;
    }

    showMcDialog(
      context: navigatorContext,
      title: navigatorContext.l10n.updateAvailable,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(model.name),
            const SizedBox(height: 16),
            Text(model.body),
            const SizedBox(height: 16),
          ],
        ),
      ),
      actions: [
        McDialogAction<void>(label: navigatorContext.l10n.ignoreThisUpdate),
        McDialogAction<void>(
          label: navigatorContext.l10n.ignoreAllUpdates,
          onPressed: () async {
            final prefs = PrefsService.instance;
            prefs.setBool(PrefsKeys.UPDATE_IGNORED, true);
          },
        ),
        McDialogAction<void>(
          label: navigatorContext.l10n.goToBrowserUpdate,
          isDefaultAction: true,
          onPressed: () async {
            try {
              await AppService.updateApp(model);
              final currentNavigatorContext = _currentNavigatorContext();
              if (!mounted ||
                  currentNavigatorContext == null ||
                  !currentNavigatorContext.mounted) {
                return;
              }
              McFeedback.showMessage(
                currentNavigatorContext,
                message: currentNavigatorContext.l10n.updateOpened,
              );
            } catch (error, stackTrace) {
              AppLogger.error('打开更新链接失败', error: error, stackTrace: stackTrace);
              final currentNavigatorContext = _currentNavigatorContext();
              if (!mounted ||
                  currentNavigatorContext == null ||
                  !currentNavigatorContext.mounted) {
                return;
              }
              McFeedback.showMessage(
                currentNavigatorContext,
                message: currentNavigatorContext.l10n.openUpdateFailed,
              );
            }
          },
        ),
      ],
    );
  }

  List<SidebarDestination> _buildDestinations(BuildContext context) {
    final l10n = context.l10n;

    return [
      SidebarDestination(
        icon: CupertinoIcons.house,
        selectedIcon: CupertinoIcons.house_fill,
        label: l10n.home,
      ),
      SidebarDestination(
        icon: CupertinoIcons.clock,
        selectedIcon: CupertinoIcons.clock_fill,
        label: l10n.schedule,
      ),
      SidebarDestination(
        icon: CupertinoIcons.creditcard,
        selectedIcon: CupertinoIcons.creditcard_fill,
        label: l10n.score,
      ),
      SidebarDestination(
        icon: CupertinoIcons.person_alt_circle,
        selectedIcon: CupertinoIcons.person_crop_circle_fill,
        label: l10n.profile,
      ),
      SidebarDestination(
        icon: CupertinoIcons.bolt,
        selectedIcon: CupertinoIcons.bolt_fill,
        label: l10n.electricity,
      ),
      SidebarDestination(
        icon: CupertinoIcons.bus,
        selectedIcon: CupertinoIcons.bus,
        label: l10n.schoolBus,
      ),
      SidebarDestination(
        icon: CupertinoIcons.money_dollar,
        selectedIcon: CupertinoIcons.money_dollar_circle_fill,
        label: l10n.payment,
      ),
    ];
  }

  List<NavigationDestination> _buildPrimaryNavigationDestinations(
    BuildContext context,
  ) {
    return _buildDestinations(context).take(4).map((destination) {
      return NavigationDestination(
        icon: Icon(destination.icon),
        selectedIcon: Icon(destination.selectedIcon),
        label: destination.label,
      );
    }).toList();
  }

  void _navigateToMainRoute(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final routedChild = widget.navigationShell;
    final currentIndex = widget.navigationShell.currentIndex;
    final showBottomNav = currentIndex < 4;
    final destinations = _buildDestinations(context);
    final primaryDestinations = _buildPrimaryNavigationDestinations(context);

    final screenWidth = MediaQuery.of(context).size.width;
    // 判断设备类型
    final isMacOS = PlatformUtils.isMacOS;
    final isWindows = PlatformUtils.isWindows;
    final isLinux = !isMacOS && !isWindows && PlatformUtils.isDesktop;

    // 平板判断：宽度 > 600 且不是桌面平台
    final isTablet = screenWidth > 600 && !PlatformUtils.isDesktop;

    // macOS - 使用原生 macOS UI
    late final Widget shell;

    if (isMacOS) {
      shell = MacosShell(
        items: destinations,
        selectedIndex: currentIndex,
        onItemSelected: _navigateToMainRoute,
        child: routedChild,
      );
    } else if (isWindows || isLinux) {
      // Windows/Linux - 使用 Windows 11 Fluent Design 风格侧边栏
      shell = Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              WindowsSidebar(
                items: destinations,
                selectedIndex: currentIndex,
                onItemSelected: (int index) {
                  _navigateToMainRoute(index);
                },
              ),
              Expanded(child: routedChild),
            ],
          ),
        ),
      );
    } else if (isTablet) {
      // 平板 - 使用 NavigationRail，并与手机端主导航保持一致
      shell = TabletNavigation(
        destinations: primaryDestinations,
        selectedIndex: currentIndex,
        onItemSelected: (int index) {
          _navigateToMainRoute(index);
        },
        child: routedChild,
      );
    } else {
      // 手机 - 使用底部导航栏（仅在四个主页面显示）
      shell = Scaffold(
        body: SafeArea(child: routedChild),
        bottomNavigationBar: showBottomNav
            ? SafeArea(
                top: false,
                child: BottomNavigation(
                  destinations: primaryDestinations,
                  selectedIndex: currentIndex,
                  onDestinationSelected: (int index) {
                    _navigateToMainRoute(index);
                  },
                  backgroundColor: Theme.of(
                    context,
                  ).scaffoldBackgroundColor.withValues(alpha: 0.95),
                ),
              )
            : null,
      );
    }

    return shell;
  }
}
