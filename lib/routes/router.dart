import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:luamris_ui/luamris_ui.dart'
    show McPageRoute, McPlatformViewScope;
import 'package:ios_club_app/main_app.dart';
import 'package:ios_club_app/state/developer_mode_store.dart';
import 'package:ios_club_app/ui/pages/campus_map_page/campus_map_page.dart';

import '../features/actions/action_channel.dart';
import '../core/utils/platform_utils.dart';
import '../features/actions/app_action.dart';
import '../ui/pages/under_maintenance_screen/under_maintenance_screen.dart';
import '../ui/pages/agreement_page/agreement_page.dart';
import '../ui/pages/author_page/author_page.dart';
import '../ui/pages/developer_page/developer_common.dart';
import '../ui/pages/developer_page/developer_entry_page.dart';
import '../ui/pages/developer_page/developer_overview_page.dart';
import '../ui/pages/developer_page/developer_source_page.dart';
import '../ui/pages/electricity_page/electricity_page.dart';
import '../ui/pages/empty_classroom_page/empty_classroom_page.dart';
import '../ui/pages/feedback_page/feedback_page.dart';
import '../ui/pages/helper_page/helper_page.dart';
import '../ui/pages/home_page/home_page.dart';
import '../ui/pages/license_page/license_page.dart';
import '../ui/pages/link_page/link_page.dart';
import '../ui/pages/link_page/reservation_page.dart';
import '../ui/pages/login_page/login_page.dart';
import '../ui/pages/payment_page/payment_page.dart';
import '../ui/pages/payment_page/payment_qr_page.dart';
import '../ui/pages/permission_page/permission_page.dart';
import '../ui/pages/protocol_page/protocol_page.dart';
import '../ui/pages/profile_page/profile_page.dart';
import '../features/education/models/info_model.dart';
import '../ui/pages/program_page/program_completion_page.dart';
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
import '../ui/pages/setting_page/action_page.dart';
import '../ui/pages/setting_page/setting_page.dart';
import '../ui/pages/user_keys_page/user_keys_page.dart';

class AppRoutes {
  const AppRoutes._();

  static const home = '/';
  static const schedule = '/Schedule';
  static const score = '/Score';
  static const profile = '/Profile';
  static const login = '/Login';
  static const link = '/Link';
  static const reservation = '/Reservation';
  static const about = '/Profile/About';
  static const scheduleSetting = '/Schedule/ScheduleSetting';
  static const schedulePersonalization = '/Schedule/Personalization';
  static const customCourseManage =
      '/Schedule/ScheduleSetting/CustomCourseManage';
  static const schoolBus = '/SchoolBus';
  static const programCompletion = '/Profile/ProgramCompletion';
  static const program = '/Profile/Program';
  static const electricity = '/Electricity';
  static const payment = '/Payment';
  static const paymentQrCode = '/Payment/QrCode';
  static const quickPayment = '/QuickPayment';
  static const helper = '/Profile/Helper';
  static const license = '/Profile/About/License';
  static const agreement = '/Profile/About/Agreement';
  static const privacyPolicy = '/Profile/About/PrivacyPolicy';
  static const userAgreement = '/Profile/About/UserAgreement';
  static const author = '/Profile/About/Author';
  static const feedback = '/Profile/About/Feedback';
  static const mcp = '/Profile/About/Mcp';
  static const permissions = '/Profile/About/Permissions';
  static const actions = '/Profile/About/Actions';
  static const developer = '/Profile/About/Developer';
  static String developerSourcePath(String sourceId) =>
      '$developer/Source/${Uri.encodeComponent(sourceId)}';
  static String developerEntryPath(String sourceId, String entryId) =>
      '${developerSourcePath(sourceId)}/Entry?entryId=${Uri.encodeQueryComponent(entryId)}';
  static const htmlImport = '/Schedule/HtmlImport';
  static const htmlImportWebview = '/Schedule/HtmlImport/Webview';
  static const warehouseImport = '/Schedule/WarehouseImport';
  static const warehouseImportWebview = '/Schedule/WarehouseImport/Webview';
  static const campusMap = '/Profile/CampusMap';
  static const emptyClassroom = '/Profile/EmptyClassroom';
}

class AppRouter {
  const AppRouter._();

  static final GlobalKey<NavigatorState> rootNavigatorKey =
      GlobalKey<NavigatorState>();

  // 桌面端详情页留在分支内容区，使侧边栏与顶部工具栏持续可见。
  // 其他平台继续在根 Navigator 打开详情页。
  static GlobalKey<NavigatorState>? get _detailNavigatorKey =>
      PlatformUtils.isDesktop ? null : rootNavigatorKey;

  static final GoRouter router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.home,
    redirect: (context, state) {
      final path = state.uri.path;
      if (path == AppRoutes.developer ||
          path.startsWith('${AppRoutes.developer}/')) {
        if (!readDeveloperModeEnabled()) return AppRoutes.about;
      }
      return null;
    },
    routes: [
      if (PlatformUtils.isAndroid)
        GoRoute(
          path: AppRoutes.quickPayment,
          redirect: (context, state) =>
              state.extra is ActionSource ? null : AppRoutes.home,
          pageBuilder: (context, state) {
            Future<void> close() async {
              if (state.extra != ActionSource.launcher) {
                await ActionChannel.background();
              }
              if (context.mounted) router.go(AppRoutes.home);
            }

            return NoTransitionPage<void>(
              key: state.pageKey,
              child: PopScope<void>(
                canPop: false,
                onPopInvokedWithResult: (popped, result) {
                  if (!popped) close();
                },
                child: PaymentQrPage(onClose: close),
              ),
            );
          },
        ),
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
                  _detailRoute('Login', (context, state) => const LoginPage()),
                  _detailRoute('Link', (context, state) => const LinkPage()),
                  if (PlatformUtils.isMobile)
                    _detailRoute('Reservation', (context, state) {
                      final action = state.extra;
                      if (action is! AppAction) return const LinkPage();
                      return McPlatformViewScope.wrap(
                        ReservationPage(action: action),
                      );
                    }),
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
                  _detailRoute(
                    'ScheduleSetting',
                    (context, state) => const ScheduleSettingPage(),
                    routes: [
                      _detailRoute(
                        'CustomCourseManage',
                        (context, state) => const CustomCourseManagePage(),
                      ),
                    ],
                  ),
                  _detailRoute(
                    'Personalization',
                    (context, state) => const SchedulePersonalizationPage(),
                  ),
                  _detailRoute(
                    'HtmlImport',
                    (context, state) => const HtmlImportPage(),
                    routes: [
                      _detailRoute(
                        'Webview',
                        (context, state) => McPlatformViewScope.wrap(
                          HtmlImportWebViewPage(
                            url: state.extra as String,
                            // 选中学校时由导入页带过来，解析时优先用该校适配器。
                            schoolCode: state.uri.queryParameters['school'],
                          ),
                        ),
                      ),
                    ],
                  ),
                  _detailRoute(
                    'WarehouseImport',
                    (context, state) => const WarehouseImportPage(),
                    routes: [
                      _detailRoute(
                        'Webview',
                        (context, state) => McPlatformViewScope.wrap(
                          WarehouseImportWebViewPage(
                            args: state.extra as WarehouseImportArgs,
                          ),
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
                    'ProgramCompletion',
                    (context, state) => ProgramCompletionPage(
                      data: state.extra is InfoModel
                          ? state.extra as InfoModel
                          : null,
                    ),
                  ),
                  _detailRoute(
                    'Program',
                    (context, state) => const ProgramPage(),
                  ),
                  _detailRoute(
                    'Helper',
                    (context, state) => const HelperPage(),
                  ),
                  _detailRoute(
                    'About',
                    (context, state) => const SettingPage(),
                    routes: [
                      _detailRoute(
                        'Actions',
                        (context, state) => ActionPage(
                          section:
                              ActionSection.values.asNameMap()[state
                                  .uri
                                  .queryParameters['section']] ??
                              ActionSection.all,
                          id: state.uri.queryParameters['id'],
                        ),
                      ),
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
                        (context, state) => McPlatformViewScope.wrap(
                          const ProtocolPage(
                            document: ProtocolDocument.privacyPolicy,
                          ),
                        ),
                      ),
                      _detailRoute(
                        'UserAgreement',
                        (context, state) => McPlatformViewScope.wrap(
                          const ProtocolPage(
                            document: ProtocolDocument.userAgreement,
                          ),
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
                      _detailRoute(
                        'Mcp',
                        (context, state) => const UserKeysPage(calendar: false),
                      ),
                      _detailRoute(
                        'Permissions',
                        (context, state) => const PermissionPage(),
                      ),
                      _detailRoute(
                        'Developer',
                        (context, state) => const DeveloperAccessGuard(
                          child: DeveloperOverviewPage(),
                        ),
                        routes: [
                          _detailRoute(
                            'Source/:sourceId',
                            (context, state) => DeveloperAccessGuard(
                              child: DeveloperSourcePage(
                                sourceId:
                                    state.pathParameters['sourceId'] ?? '',
                              ),
                            ),
                            routes: [
                              _detailRoute(
                                'Entry',
                                (context, state) => DeveloperAccessGuard(
                                  child: DeveloperEntryPage(
                                    sourceId:
                                        state.pathParameters['sourceId'] ?? '',
                                    entryId:
                                        state.uri.queryParameters['entryId'] ??
                                        '',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                  _detailRoute(
                    'CampusMap',
                    (context, state) => const CampusMapPage(),
                  ),
                  _detailRoute(
                    'EmptyClassroom',
                    (context, state) => const EmptyClassroomPage(),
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
    Widget Function(BuildContext, GoRouterState) builder, {
    List<RouteBase> routes = const <RouteBase>[],
  }) {
    return GoRoute(
      path: path,
      parentNavigatorKey: _detailNavigatorKey,
      pageBuilder: (context, state) =>
          state.extra is ActionSource &&
              state.uri.path == AppRoutes.paymentQrCode
          ? NoTransitionPage<void>(
              key: state.pageKey,
              child: builder(context, state),
            )
          : McGoPage<void>(
              key: state.pageKey,
              name: state.name ?? path,
              child: builder(context, state),
            ),
      routes: routes,
    );
  }
}

/// Bridges [GoRouter] to [McPageRoute] for unified Apple HIG push/pop
/// transitions (500 ms `fastEaseInToSlowEaseOut`, `-1/3` parallax, 20pt edge
/// back-swipe) with automatic reduce-motion cross-fade fallback.
class McGoPage<T> extends Page<T> {
  const McGoPage({required this.child, super.key, super.name});

  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) {
    return McPageRoute<T>(settings: this, builder: (_) => child);
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return AppRouter.router;
});
