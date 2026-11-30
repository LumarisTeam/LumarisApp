import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ios_club_app/main_app.dart';
import 'package:ios_club_app/ui/pages/campus_map_page/campus_map_page.dart';

import '../core/utils/platform_utils.dart';
import '../ui/pages/under_maintenance_screen/under_maintenance_screen.dart';
import '../ui/pages/agreement_page/agreement_page.dart';
import '../ui/pages/author_page/author_page.dart';
import '../ui/pages/electricity_page/electricity_page.dart';
import '../ui/pages/feedback_page/feedback_page.dart';
import '../ui/pages/helper_page/helper_page.dart';
import '../ui/pages/home_page/home_page.dart';
import '../ui/pages/license_page/license_page.dart';
import '../ui/pages/link_page/link_page.dart';
import '../ui/pages/login_page/login_page.dart';
import '../ui/pages/login_page/web_view_login_page.dart';
import '../ui/pages/mcp_page/mcp_page.dart';
import '../ui/pages/payment_page/payment_page.dart';
import '../ui/pages/payment_page/payment_qr_page.dart';
import '../ui/pages/permission_page/permission_page.dart';
import '../ui/pages/protocol_page/protocol_page.dart';
import '../ui/pages/profile_page/profile_page.dart';
import '../ui/pages/program_page/program_page.dart';
import '../ui/pages/schedule_list_page/custom_course_manage_page.dart';
import '../ui/pages/schedule_list_page/html_import_page.dart';
import '../ui/pages/schedule_list_page/html_import_webview_page.dart';
import '../ui/pages/schedule_list_page/schedule_personalization_page.dart';
import '../ui/pages/schedule_list_page/schedule_setting_page.dart';
import '../ui/pages/schedule_list_page/schedule_list_page.dart';
import '../ui/pages/schedule_list_page/warehouse_import_page.dart';
import '../ui/pages/schedule_list_page/warehouse_import_webview_page.dart';
import '../ui/pages/school_bus_page/school_bus_page.dart';
import '../ui/pages/score_page/score_page.dart';
import '../ui/pages/setting_page/setting_page.dart';

class AppRoutes {
  const AppRoutes._();

  static const home = '/';
  static const schedule = '/Schedule';
  static const score = '/Score';
  static const profile = '/Profile';
  static const login = '/Login';
  static const loginWebview = '/Login/Webview';
  static const link = '/Link';
  static const about = '/Profile/About';
  static const scheduleSetting = '/Schedule/ScheduleSetting';
  static const schedulePersonalization = '/Schedule/Personalization';
  static const customCourseManage =
      '/Schedule/ScheduleSetting/CustomCourseManage';
  static const schoolBus = '/SchoolBus';
  static const program = '/Profile/Program';
  static const electricity = '/Electricity';
  static const payment = '/Payment';
  static const paymentQrCode = '/Payment/QrCode';
  static const helper = '/Profile/Helper';
  static const license = '/Profile/About/License';
  static const agreement = '/Profile/About/Agreement';
  static const privacyPolicy = '/Profile/About/PrivacyPolicy';
  static const userAgreement = '/Profile/About/UserAgreement';
  static const author = '/Profile/About/Author';
  static const feedback = '/Profile/About/Feedback';
  static const mcp = '/Profile/About/Mcp';
  static const permissions = '/Profile/About/Permissions';
  static const htmlImport = '/Schedule/HtmlImport';
  static const htmlImportWebview = '/Schedule/HtmlImport/Webview';
  static const warehouseImport = '/Schedule/WarehouseImport';
  static const warehouseImportWebview = '/Schedule/WarehouseImport/Webview';
  static const campusMap = '/Profile/CampusMap';
}

class AppRouter {
  const AppRouter._();

  static final GlobalKey<NavigatorState> rootNavigatorKey =
      GlobalKey<NavigatorState>();

  // macOS 详情页留在分支内容区，使侧边栏与顶部工具栏持续可见。
  // 其他平台继续在根 Navigator 打开详情页。
  static GlobalKey<NavigatorState>? get _detailNavigatorKey =>
      PlatformUtils.isMacOS ? null : rootNavigatorKey;

  static final GoRouter router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.home,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainApp(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomePage(),
                routes: [
                  GoRoute(
                    path: 'Login',
                    parentNavigatorKey: _detailNavigatorKey,
                    builder: (context, state) => const LoginPage(),
                    routes: [
                      _detailRoute(
                        'Webview',
                        (context, state) => WebViewLoginPage(
                          args: state.extra as WebViewLoginArgs,
                        ),
                      ),
                    ],
                  ),
                  _detailRoute('Link', (context, state) => const LinkPage()),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.schedule,
                builder: (context, state) => const ScheduleListPage(),
                routes: [
                  GoRoute(
                    path: 'ScheduleSetting',
                    parentNavigatorKey: _detailNavigatorKey,
                    builder: (context, state) => const ScheduleSettingPage(),
                    routes: [
                      _detailRoute(
                        'CustomCourseManage',
                        (context, state) => const CustomCourseManagePage(),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'Personalization',
                    parentNavigatorKey: _detailNavigatorKey,
                    builder: (context, state) =>
                        const SchedulePersonalizationPage(),
                  ),
                  GoRoute(
                    path: 'HtmlImport',
                    parentNavigatorKey: _detailNavigatorKey,
                    builder: (context, state) => const HtmlImportPage(),
                    routes: [
                      _detailRoute(
                        'Webview',
                        (context, state) => HtmlImportWebViewPage(
                          url: state.extra as String,
                          // 选中学校时由导入页带过来，解析时优先用该校适配器。
                          schoolCode: state.uri.queryParameters['school'],
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'WarehouseImport',
                    parentNavigatorKey: _detailNavigatorKey,
                    builder: (context, state) => const WarehouseImportPage(),
                    routes: [
                      _detailRoute(
                        'Webview',
                        (context, state) => WarehouseImportWebViewPage(
                          args: state.extra as WarehouseImportArgs,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.score,
                builder: (context, state) => const ScorePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfilePage(),
                routes: [
                  _detailRoute(
                    'Program',
                    (context, state) => const ProgramPage(),
                  ),
                  _detailRoute(
                    'Helper',
                    (context, state) => const HelperPage(),
                  ),
                  GoRoute(
                    path: 'About',
                    parentNavigatorKey: _detailNavigatorKey,
                    builder: (context, state) => const SettingPage(),
                    routes: [
                      _detailRoute(
                        'License',
                        (context, state) => const LicensePage(),
                      ),
                      _detailRoute(
                        'Agreement',
                        (context, state) => const AgreementPage(),
                      ),
                      _detailRoute(
                        'PrivacyPolicy',
                        (context, state) => const ProtocolPage(
                          document: ProtocolDocument.privacyPolicy,
                        ),
                      ),
                      _detailRoute(
                        'UserAgreement',
                        (context, state) => const ProtocolPage(
                          document: ProtocolDocument.userAgreement,
                        ),
                      ),
                      _detailRoute(
                        'Author',
                        (context, state) => const AuthorPage(),
                      ),
                      _detailRoute(
                        'Feedback',
                        (context, state) => const FeedbackPage(),
                      ),
                      _detailRoute('Mcp', (context, state) => const McpPage()),
                      _detailRoute(
                        'Permissions',
                        (context, state) => const PermissionPage(),
                      ),
                    ],
                  ),
                  _detailRoute(
                    'CampusMap',
                    (context, state) => const CampusMapPage(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.electricity,
                builder: (context, state) => const ElectricityPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.schoolBus,
                builder: (context, state) => const SchoolBusPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.payment,
                builder: (context, state) => PaymentPage(),
                routes: [
                  _detailRoute(
                    'QrCode',
                    (context, state) => PaymentQrPage(
                      fromPaymentTile:
                          state.uri.queryParameters['from'] == 'tile',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => const UnderMaintenanceScreen(),
  );

  static String get currentLocation {
    final uri = router.routerDelegate.currentConfiguration.uri;
    return uri.path.isEmpty ? AppRoutes.home : uri.path;
  }

  static void go(String location, {Object? extra}) {
    router.go(location, extra: extra);
  }

  static Future<T?> push<T extends Object?>(String location, {Object? extra}) {
    return router.push<T>(location, extra: extra);
  }

  static void pop<T extends Object?>([T? result]) {
    if (router.canPop()) {
      router.pop<T>(result);
    }
  }

  static GoRoute _detailRoute(
    String path,
    Widget Function(BuildContext, GoRouterState) builder,
  ) {
    return GoRoute(
      path: path,
      parentNavigatorKey: _detailNavigatorKey,
      builder: builder,
    );
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return AppRouter.router;
});
