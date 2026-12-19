import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;

import '../../l10n/app_localizations.dart';
import '../../routes/router.dart';
import '../basic/models/school.dart';

enum ActionSize {
  small(1, 1),
  row(2, 1),
  square(2, 2),
  wide(4, 2);

  const ActionSize(this.columns, this.rows);
  final int columns;
  final int rows;
  String get label => '$columns × $rows';
}

enum ActionAccess { ordinary, sensitive, schoolTool, internal }

enum ActionSource { home, launcher, external, control }

class AppAction {
  const AppAction(
    this.id,
    this.title,
    this.icon,
    this.route, {
    this.feature,
    this.supportedWhen,
    this.legacyId,
    this.login = false,
    this.access = ActionAccess.ordinary,
    this.target,
    this.emoji,
    this.preferBrowser = false,
    this.weight = 0,
    this.initialSize,
    this.shortTitle,
    this.sizes = const [ActionSize.small, ActionSize.row, ActionSize.square],
  });

  final String id;
  final String Function(AppLocalizations) title;
  final IconData icon;
  final String? route;
  final Uri? target;
  final String? emoji;
  final bool preferBrowser;
  final int weight;
  final ActionSize? initialSize;
  final String Function(AppLocalizations)? shortTitle;
  static const String intentAction = 'com.example.ios_club_app.action.OPEN';
  final Feature? feature;
  final bool Function(School?)? supportedWhen;
  final String? legacyId;
  final bool login;
  final ActionAccess access;
  final List<ActionSize> sizes;

  String get tileId => legacyId ?? id;
  ActionSize get recommended =>
      initialSize ?? (legacyId == null ? sizes.first : ActionSize.square);
  bool supported(School? school) =>
      (supportedWhen?.call(school) ?? true) &&
      (feature == null || (school?.supports(feature!) ?? false));
  String get link => 'lumaris://action/$id';
}

final List<AppAction> builtInActions = [
  AppAction(
    'payment',
    (text) => text.payment,
    CupertinoIcons.creditcard,
    AppRoutes.payment,
    weight: 90,
    login: true,
    legacyId: '饭卡',
    feature: Feature.payment,
    sizes: ActionSize.values,
  ),
  AppAction(
    'payment.qrcode',
    (text) => text.paymentQrCode,
    CupertinoIcons.qrcode,
    AppRoutes.paymentQrCode,
    weight: 100,
    login: true,
    feature: Feature.payment,
    access: ActionAccess.sensitive,
  ),
  AppAction(
    'bus',
    (text) => text.schoolBus,
    CupertinoIcons.bus,
    AppRoutes.schoolBus,
    initialSize: ActionSize.row,
    weight: 80,
    login: true,
    legacyId: '校车',
    feature: Feature.busSchedule,
    sizes: ActionSize.values,
  ),
  AppAction(
    'electricity',
    (text) => text.electricity,
    CupertinoIcons.bolt,
    AppRoutes.electricity,
    initialSize: ActionSize.row,
    weight: 70,
    login: true,
    legacyId: '电费',
    feature: Feature.electricity,
    sizes: ActionSize.values,
  ),
  AppAction(
    'map',
    (text) => text.campusMap,
    CupertinoIcons.map,
    AppRoutes.campusMap,
    shortTitle: (text) => text.map,
    weight: 60,
    feature: Feature.map,
  ),
  AppAction(
    'tools',
    (text) => text.campusNavigation,
    CupertinoIcons.briefcase,
    AppRoutes.link,
    shortTitle: (text) => text.toolboxShortTitle,
    weight: 50,
    login: true,
  ),
  AppAction(
    'schedule',
    (text) => text.schedule,
    CupertinoIcons.calendar,
    AppRoutes.schedule,
    weight: 85,
    sizes: ActionSize.values,
  ),
  AppAction(
    'score',
    (text) => text.score,
    CupertinoIcons.chart_bar,
    AppRoutes.score,
    weight: 45,
    login: true,
    feature: Feature.gradeQuery,
  ),
  AppAction(
    'emptyClassroom',
    (text) => text.emptyClassroomTitle,
    CupertinoIcons.rectangle_grid_2x2,
    AppRoutes.emptyClassroom,
    weight: 40,
    login: true,
    supportedWhen: (school) => !kIsWeb && school?.code.toUpperCase() == 'XAUAT',
  ),
  AppAction(
    'program',
    (text) => text.programLabel,
    CupertinoIcons.book,
    AppRoutes.program,
    login: true,
    feature: Feature.program,
  ),
  AppAction(
    'schedule.custom',
    (text) => text.customCourseManage,
    CupertinoIcons.pencil,
    AppRoutes.customCourseManage,
    shortTitle: (text) => text.helpInstructionCourse,
  ),
  AppAction(
    'schedule.import',
    (text) => text.htmlImport,
    CupertinoIcons.arrow_down_doc,
    AppRoutes.htmlImport,
    shortTitle: (text) => text.importSchedule,
  ),
  AppAction(
    'schedule.warehouse',
    (text) => text.warehouseImport,
    CupertinoIcons.archivebox,
    AppRoutes.warehouseImport,
    shortTitle: (text) => text.warehouseShortTitle,
  ),
  AppAction(
    'schedule.settings',
    (text) => text.scheduleSettingsTitle,
    CupertinoIcons.gear,
    AppRoutes.scheduleSetting,
  ),
  AppAction(
    'schedule.style',
    (text) => text.schedulePersonalization,
    CupertinoIcons.paintbrush,
    AppRoutes.schedulePersonalization,
    shortTitle: (text) => text.styleShortTitle,
  ),
  AppAction(
    'profile',
    (text) => text.profile,
    CupertinoIcons.person,
    AppRoutes.profile,
  ),
  AppAction(
    'help',
    (text) => text.help,
    CupertinoIcons.question_circle,
    AppRoutes.helper,
  ),
  AppAction(
    'settings',
    (text) => text.settingsAbout,
    CupertinoIcons.settings,
    AppRoutes.about,
    shortTitle: (text) => text.settings,
  ),
  AppAction(
    'feedback',
    (text) => text.feedback,
    CupertinoIcons.chat_bubble,
    AppRoutes.feedback,
  ),
  AppAction(
    'permissions',
    (text) => text.permissionManagement,
    CupertinoIcons.lock,
    AppRoutes.permissions,
  ),
  AppAction(
    'privacy',
    (text) => text.privacyPolicy,
    CupertinoIcons.shield,
    AppRoutes.privacyPolicy,
    weight: -100,
  ),
  AppAction(
    'agreement',
    (text) => text.userAgreement,
    CupertinoIcons.doc_text,
    AppRoutes.userAgreement,
    weight: -100,
  ),
  AppAction(
    'license',
    (text) => text.licenseTitle,
    CupertinoIcons.doc,
    AppRoutes.license,
    shortTitle: (text) => text.licenseShortTitle,
    weight: -100,
  ),
  AppAction(
    'author',
    (text) => text.aboutAuthor,
    CupertinoIcons.person_2,
    AppRoutes.author,
    weight: -90,
  ),
  AppAction(
    'mcp',
    (text) => text.mcpTitle,
    CupertinoIcons.link,
    AppRoutes.mcp,
    shortTitle: (_) => 'MCP',
    access: ActionAccess.internal,
  ),
];
