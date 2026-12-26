import 'dart:async';
import 'dart:io';

import 'package:display_mode/display_mode.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:feedback_sdk/feedback_sdk.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/features/basic/services/basic_http_client_manager.dart';
import 'package:ios_club_app/state/auth_state_notifier.dart';
import 'package:ios_club_app/state/app_state_coordinator.dart';
import 'package:ios_club_app/core/services/hive_manager.dart';
import 'package:ios_club_app/core/services/permission_service.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/core/utils/perf_tracer.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/core/utils/request_cache.dart';
import 'package:ios_club_app/features/developer/services/developer_export_service.dart';
import 'package:ios_club_app/features/developer/services/developer_state_observer.dart';
import 'package:ios_club_app/features/education/services/auth_service.dart';
import 'package:ios_club_app/features/education/services/edu_http_client.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/education_refresh_service.dart';
import 'package:ios_club_app/features/education/services/schedule_time_service.dart';
import 'package:ios_club_app/features/system/notifications/notification_service.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/features/system/widget_service.dart';
import 'package:ios_club_app/features/user_keys/user_key_auto_sync.dart';
import 'package:ios_club_app/platform/android/background_service.dart';
import 'package:ios_club_app/platform/ios/background_service.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/course_store.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/school_store.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/core/services/app_locale_service.dart';
import 'package:ios_club_app/state/schedule_layout_defaults.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';

import 'features/actions/action_channel.dart';
import 'features/actions/action_host.dart';

Future<void> main() async {
  PerfTracer.reset();
  PerfTracer.mark(PerfStages.appStart);
  WidgetsFlutterBinding.ensureInitialized();
  final initialPayment = PlatformUtils.isAndroid
      ? ActionChannel.initialPayment()
      : null;

  AppLogger.info('光序 启动中...');

  // Hive 和 SharedPreferences 互相独立，并行初始化
  await Future.wait([HiveManager.init(), PrefsService.init()]);
  PerfTracer.mark(PerfStages.storageInitDone);

  // 课表首帧就要用到节次时间，先用本地缓存的作息表装载
  await ScheduleTimeService.loadFromCache();
  PerfTracer.mark(PerfStages.scheduleTimeLoaded);

  // 旧用户升级时一次性把课表尺寸重置为新默认 55 / 45 / 45。
  await ScheduleLayoutDefaults.migrateIfNeeded();
  PerfTracer.mark(PerfStages.layoutMigrated);

  if (PlatformUtils.isIOS) {
    await WidgetService.initialize();
    PerfTracer.mark(PerfStages.widgetServiceInitDone);
  }

  final providerContainer = ProviderContainer(
    observers: [DeveloperStateObserver()],
  );
  // Keep cross-feature reactions in one app-level mediator, not in stores.
  providerContainer.read(appStateCoordinatorProvider);
  final settingsStore = providerContainer.read(settingsStoreProvider.notifier);
  final authStateNotifier = providerContainer.read(
    authStateNotifierProvider.notifier,
  );
  final courseStore = providerContainer.read(courseStoreProvider.notifier);

  BasicHttpClientManager.initialize();

  // 先用本地学校配置初始化客户端，避免网络请求阻塞首帧。
  final schoolStore = providerContainer.read(schoolStoreProvider.notifier);
  final initialSchool =
      providerContainer.read(schoolStoreProvider).school ??
      settingsStore.currentSchool;

  // 反馈 SDK 初始化（匿名反馈中心）。school 用当前学校 code 作 slug（如 xauat）。
  await FeedbackSdk.init(
    FeedbackConfig(
      baseUrl: 'https://feedbackapi.luckyfishes.site',
      appName: 'lumaris',
      centerId: 'fc_06gym00hmb3qrvbp5vtxdsd060',
      sn: 'lumaris-prod',
      school: initialSchool?.code.toLowerCase() ?? '',
    ),
  );
  PerfTracer.mark(PerfStages.feedbackSdkInitDone);

  EduHttpClientManager.initialize(
    school: initialSchool,
    authStateCallbacks: AuthStateCallbacks(
      onRelogging: authStateNotifier.startRelogging,
      onRelogSuccess: authStateNotifier.relogSuccess,
      onRelogFailed: authStateNotifier.relogFailed,
    ),
  );
  PerfTracer.mark(PerfStages.clientInitDone);

  // 远程配置在后台刷新，SchoolStore 会同步更新 API 基址。
  unawaited(schoolStore.fetchSchool(settingsStore.schoolId));

  EducationRefreshService.setCourseRefreshCallback(courseStore.loadCourses);

  if (!PlatformUtils.isMacOS) {
    requestPermissions();
  }

  if (PlatformUtils.isDesktop) {
    await windowManager.ensureInitialized();
    final appName = AppLocaleService.currentL10n().appName;

    // macOS 将 Flutter 工具栏绘制到透明标题栏内，保留系统窗口按钮。
    WindowOptions windowOptions = WindowOptions(
      minimumSize: Size(800, 600),
      center: true,
      skipTaskbar: false,
      titleBarStyle: PlatformUtils.isMacOS
          ? TitleBarStyle.hidden
          : TitleBarStyle.normal,
      windowButtonVisibility: true,
      title: appName,
    );

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  } else if (PlatformUtils.isIOS) {
    await IOSBackgroundService.initializeService();
    // 首帧前仅完成原生周期任务注册，不等待小组件远程取数与快照写入
    await IOSBackgroundService.registerBackgroundTasks();
    PerfTracer.mark(PerfStages.iosBgRegisterDone);
  }

  // 先渲染 UI，再执行非关键初始化
  PerfTracer.mark(PerfStages.runAppCalled);
  final initialRequest = initialPayment == null
      ? null
      : ActionHost.startPayment(providerContainer, await initialPayment);
  initApp(providerContainer, initialRequest);

  // 延后到首帧渲染之后：凭证迁移、请求缓存、后台服务等
  WidgetsBinding.instance.addPostFrameCallback((_) {
    PerfTracer.mark(PerfStages.firstFrameRendered);
    PerfTracer.logSummary('first_frame');
    _deferredInit(providerContainer);
  });
}

/// 延后执行的非关键初始化，避免阻塞首帧渲染
Future<void> _deferredInit(ProviderContainer container) async {
  // 凭证迁移（SecureStorage 在安卓上可能较慢）和请求缓存并行执行
  await Future.wait([
    AuthService.migrateCredentials(),
    RequestCache().initialize(),
  ]);
  unawaited(_cleanupDeveloperExports());
  container.read(userKeyAutoSyncProvider).start();

  if (PlatformUtils.isAndroid) {
    await FlutterDisplayMode.setHighRefreshRate();
    await BackgroundService.initializeService();
    await BackgroundService.startService();
  }

  if (PlatformUtils.isIOS) {
    // 首帧渲染完成后异步提交一次即时小组件同步（与后续延迟任务按数据版本去重）
    unawaited(TaskExecutor.updateWidget());
  }

  if (PlatformUtils.isMobile || PlatformUtils.isMacOS) {
    await NotificationService.instance.ensureInitialized();
    Future.delayed(const Duration(seconds: 2), () async {
      await TaskExecutor.checkAndSendCourseReminder();
      if (PlatformUtils.isMobile) {
        await TaskExecutor.updateWidget();
      }
    });
  }
}

Future<void> _cleanupDeveloperExports() async {
  try {
    await DeveloperExportService().cleanupManagedFiles();
  } catch (_) {
    // 自有临时目录清理失败不应影响启动流程。
  }
}

void initApp(ProviderContainer container, [String? initialRequest]) {
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: _AppLauncher(initialRequest),
    ),
  );
}

class _AppLauncher extends ConsumerWidget {
  const _AppLauncher(this.initialRequest);
  final String? initialRequest;

  Widget _buildAppShell(Widget child) {
    if (PlatformUtils.isAndroid || PlatformUtils.isIOS) {
      return ActionHost(initialRequest: initialRequest, child: child);
    }
    if (PlatformUtils.isWindows || PlatformUtils.isMacOS) {
      return WindowPage(child: child);
    }

    return child;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (localeCode, rawFontFamily, themeColor, themeMode, liquidGlass) = ref
        .watch(
          settingsStoreProvider.select(
            (s) => (
              s.localeCode,
              s.fontFamily,
              s.themeColor,
              s.themeMode,
              s.liquidGlass,
            ),
          ),
        );
    final router = ref.watch(appRouterProvider);
    final locale = AppLocaleService.localeOf(localeCode);
    // 直接从 settingsStore 获取需要的字体信息
    final fontFamily = rawFontFamily.isEmpty
        ? PlatformUtils.getWindowsFontFamily()
        : PlatformUtils.getDesktopFontFamily(rawFontFamily);

    return MaterialApp.router(
      title: AppLocaleService.currentL10n().appName,
      onGenerateTitle: (context) => context.l10n.appName,
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: AppLocaleService.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: themeColor.materialTheme(
        Brightness.light,
        fontFamily: fontFamily,
        locale: locale,
      ),
      darkTheme: themeColor.materialTheme(
        Brightness.dark,
        fontFamily: fontFamily,
        locale: locale,
      ),
      themeMode: themeMode,
      routerConfig: router,
      // 部分第三方依赖仍引用旧 SDK 的 material/cupertino，兼容桥为其注入
      // 旧版 Theme/Localizations，待依赖完成迁移后移除。
      builder: (context, child) => McGlassTheme(
        style: liquidGlass ? McGlassStyle.liquid : McGlassStyle.frosted,
        // ignore: deprecated_member_use
        child: MaterialUiCompatibilityBridge(
          child: _buildAppShell(child ?? const SizedBox.shrink()),
        ),
      ),
    );
  }
}

void requestPermissions() async {
  if (PlatformUtils.isWeb || PlatformUtils.isMacOS) {
    return;
  }

  await PermissionService.requestMultiple([
    Permission.notification,
    Permission.backgroundRefresh,
    Permission.storage,
  ]);
}

class WindowPage extends StatefulWidget {
  const WindowPage({super.key, required this.child});

  final Widget child;

  @override
  State<WindowPage> createState() => _WindowPageState();
}

class _WindowPageState extends State<WindowPage>
    with WindowListener, TrayListener {
  bool _isPreventClose = true;
  bool _isExiting = false;
  bool _isCloseDialogShowing = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    trayManager.addListener(this);
    _init();
  }

  @override
  void dispose() {
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    super.dispose();
  }

  void _init() async {
    await windowManager.setPreventClose(true);

    await trayManager.setIcon(
      PlatformUtils.isWindows ? 'assets/icon.ico' : 'assets/icon.webp',
      // isTemplate: PlatformUtils.isMacOS,
    );

    final l10n = AppLocaleService.currentL10n();
    final menu = Menu(
      items: [
        MenuItem(
          key: 'show_window',
          label: l10n.showWindow,
          onClick: (_) {
            unawaited(_showWindow());
          },
        ),
        MenuItem.separator(),
        MenuItem(
          key: 'quit_app',
          label: l10n.quitApp,
          onClick: (_) {
            unawaited(_exitApp());
          },
        ),
      ],
    );
    await trayManager.setContextMenu(menu);
  }

  // 优化的退出方法
  Future<void> _exitApp() async {
    if (_isExiting) {
      return;
    }

    _isExiting = true;
    _isPreventClose = false;

    try {
      await trayManager.destroy();
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    } catch (error, stackTrace) {
      AppLogger.error(
        '关闭桌面窗口失败，使用进程退出兜底',
        error: error,
        stackTrace: stackTrace,
      );
      exit(0);
    }
  }

  Future<void> _showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void onWindowClose() async {
    if (_isExiting || _isCloseDialogShowing || !mounted) {
      return;
    }

    if (_isPreventClose) {
      final dialogContext = AppRouter.rootNavigatorKey.currentContext;
      if (dialogContext == null) {
        await _exitApp();
        return;
      }

      _isCloseDialogShowing = true;
      final l10n = dialogContext.l10n;
      try {
        // 显示退出选项
        await showMcDialog(
          context: dialogContext,
          title: l10n.closeWindow,
          content: Text(l10n.closeWindowChoice),
          actions: [
            McDialogAction<void>(label: l10n.cancel),
            McDialogAction<void>(
              label: l10n.minimizeToTray,
              onPressed: () async {
                await windowManager.hide();
              },
            ),
            McDialogAction<void>(
              label: l10n.quitApp,
              isDestructiveAction: true,
              onPressed: _exitApp,
            ),
          ],
        );
      } finally {
        _isCloseDialogShowing = false;
      }
    }
  }

  @override
  void onTrayIconMouseDown() {
    if (PlatformUtils.isMacOS) {
      unawaited(trayManager.popUpContextMenu());
      return;
    }

    unawaited(_showWindow());
  }

  @override
  void onTrayIconRightMouseUp() {
    if (PlatformUtils.isMacOS) {
      unawaited(trayManager.popUpContextMenu());
    }
  }
}
