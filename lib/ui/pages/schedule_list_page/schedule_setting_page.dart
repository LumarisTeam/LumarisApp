import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:luamris_ui/luamris_ui.dart';

import 'package:android_intent_plus/android_intent.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/basic/services/school_config_cache.dart';
import 'package:ios_club_app/features/education/services/course_service.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/course_store.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/school_store.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';

import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

class ScheduleSettingPage extends ConsumerStatefulWidget {
  const ScheduleSettingPage({super.key});

  @override
  ConsumerState<ScheduleSettingPage> createState() =>
      _ScheduleSettingPageState();
}

class _ScheduleSettingPageState extends ConsumerState<ScheduleSettingPage>
    with AutomaticKeepAliveClientMixin {
  late CourseStore courseStore;
  late SettingsStore settingsStore;
  late List<CourseIgnore> _ignores = [];
  String? _calendarSubscriptionUrl;
  final ThemeMode _themeMode = ThemeMode.system;

  ThemeMode get themeMode => _themeMode;

  String? get _httpsCalendarSubscriptionUrl => _calendarSubscriptionUrl;

  String? get _webcalCalendarSubscriptionUrl {
    final httpsUrl = _httpsCalendarSubscriptionUrl;
    if (httpsUrl == null || httpsUrl.isEmpty) {
      return null;
    }
    final uri = Uri.parse(httpsUrl);
    return uri.replace(scheme: 'webcal').toString();
  }

  /// 日历订阅地址。
  ///
  /// 原先指向 `schedule.xauat.site/class`（Flask / LoginApi 那一侧）。ICS 生成已迁到
  /// EduApi 的 `v1/course/Calendar`——它本来就在解析同一套课表与考试数据，
  /// 没必要两边各解析一遍。
  ///
  /// 基址取学校记录里的 website（XAUAT 是 https://xauatapi.xauat.site），
  /// 拿不到时回落到内置的学校配置。原来的 `school=xauat` 参数不需要了：
  /// EduApi 只服务本校，多余参数会被忽略。
  String _buildCalendarSubscriptionUrl({
    required String username,
    required String password,
  }) {
    final website =
        SchoolConfigCache.read()?.website ?? School.fallbackList.first.website;

    return Uri.parse(website)
        .replace(
          path: '/v1/course/Calendar',
          queryParameters: <String, String>{
            'username': username,
            'password': password,
          },
        )
        .toString();
  }

  @override
  void initState() {
    super.initState();
    courseStore = ref.read(courseStoreProvider.notifier);
    settingsStore = ref.read(settingsStoreProvider.notifier);
    _initData();
  }

  Future<void> _initData() async {
    await _loadCredentials();
    await _loadCourseData();
  }

  Future<void> _loadCredentials() async {
    try {
      final secureStorage = SecureStorageService.instance;
      final username = await secureStorage.read(key: PrefsKeys.USERNAME);
      final password = await secureStorage.read(key: PrefsKeys.PASSWORD);

      if (username != null && password != null) {
        setState(() {
          _calendarSubscriptionUrl = _buildCalendarSubscriptionUrl(
            username: username,
            password: password,
          );
        });
      }
    } catch (e) {
      AppLogger.debug('Failed to load credentials: $e');
    }
  }

  Future<void> _loadCourseData() async {
    try {
      await courseStore.loadIgnoreCourses();
      final courseNames = await CourseService.getCourseName();
      final ignoredNames = courseStore.ignoreCourses;

      final ignores = courseNames
          .map(
            (i) =>
                CourseIgnore(title: i, isCompleted: ignoredNames.contains(i)),
          )
          .toList();

      if (!mounted) return;
      setState(() {
        _ignores = ignores;
      });
    } catch (e) {
      AppLogger.debug('Failed to load course data: $e');
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = context.l10n;
    final isDesktop = PlatformUtils.isDesktop;

    final colors = context.mc.colors;

    final schoolState = ref.watch(schoolStoreProvider);
    final school = schoolState.school;
    // The current subscription service is XAUAT-specific. Other schools must
    // provide their own endpoint before this entry can be enabled.
    final canSyncCalendar =
        school?.code.toUpperCase() == School.defaultCode &&
        (school?.supports(Feature.timetable) ?? false);
    final canEdit = school?.supports(Feature.timetable) ?? false;

    final mediaPadding = MediaQuery.paddingOf(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: McAppBar(title: l10n.scheduleSettingsTitle),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16.0,
          mediaPadding.top + kToolbarHeight + 16.0,
          16.0,
          mediaPadding.bottom + 16.0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 24,
          children: [
            if (!isDesktop &&
                canSyncCalendar &&
                _webcalCalendarSubscriptionUrl != null &&
                _webcalCalendarSubscriptionUrl!.isNotEmpty)
              _buildCalendarSection(context, colors),
            if (canEdit) _buildManagementSection(context, colors),
            if (_ignores.isNotEmpty) _buildIgnoreCourseSection(context),
          ],
        ),
      ),
    );
  }

  Widget _buildCalendarSection(BuildContext context, McColors colors) {
    final l10n = context.l10n;
    return McSection(
      header: Text(l10n.calendarSubscription),
      children: [
        McListTile(
          leading: Icon(CupertinoIcons.calendar, color: colors.primary),
          title: Text(l10n.scheduleWidgetTitle),
          trailing: Icon(
            CupertinoIcons.arrow_up_right_square,
            size: 20,
            color: colors.secondaryLabel,
          ),
          onTap: () => _launchCalendar(context),
        ),
        McListTile(
          leading: Icon(CupertinoIcons.link, color: colors.primary),
          title: Text(l10n.subscriptionLink),
          subtitle: Text(
            _httpsCalendarSubscriptionUrl ?? '',
            style: const TextStyle(fontFamily: 'monospace'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Icon(
            CupertinoIcons.doc_on_doc,
            size: 20,
            color: colors.secondaryLabel,
          ),
          onTap: () {
            final webcalUrl = _webcalCalendarSubscriptionUrl;
            if (webcalUrl == null || webcalUrl.isEmpty) {
              return;
            }
            Clipboard.setData(ClipboardData(text: webcalUrl));
            McFeedback.showMessage(context, message: l10n.copiedSuccess);
          },
        ),
        McListTile(
          leading: Icon(CupertinoIcons.question_circle, color: colors.primary),
          title: Text(l10n.howToImport),
          onTap: () => showCalendarGuidanceDialog(context),
        ),
      ],
    );
  }

  Widget _buildManagementSection(BuildContext context, McColors colors) {
    final l10n = context.l10n;
    return McSection(
      header: Text(l10n.scheduleManagement),
      children: [
        McListTile(
          leading: Icon(
            CupertinoIcons.square_pencil,
            color: colors.secondaryLabel,
          ),
          title: Text(l10n.customCourseManage),
          showChevron: true,
          onTap: () => AppRouter.push(AppRoutes.customCourseManage),
        ),
      ],
    );
  }

  Widget _buildIgnoreCourseSection(BuildContext context) {
    return McSection(
      header: Text(context.l10n.ignoreCourses),
      children: [
        for (final ignore in _ignores)
          CourseIgnoreItem(ignore: ignore, onChanged: _handleIgnoreChange),
      ],
    );
  }

  Future<void> _launchCalendar(BuildContext context) async {
    final webcalUrl = _webcalCalendarSubscriptionUrl;
    if (webcalUrl == null || webcalUrl.isEmpty) {
      return;
    }

    if (PlatformUtils.isAndroid) {
      final intent = AndroidIntent(
        action: 'android.intent.action.VIEW',
        data: webcalUrl,
        type: 'text/calendar',
      );
      var result = await intent.canResolveActivity();
      if (result != null && result) {
        await intent.launch();
      } else {
        if (context.mounted) {
          McFeedback.showMessage(context, message: context.l10n.noCalendarApp);
        }
      }
      return;
    }

    final Uri uri = Uri.parse(webcalUrl);

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (context.mounted) {
        McFeedback.showMessage(
          context,
          message: context.l10n.cannotOpenCalendar,
        );
      }
    }
  }

  Future<void> _handleIgnoreChange(CourseIgnore ignore, bool value) async {
    setState(() => ignore.isCompleted = value);

    try {
      // 交给 CourseStore 一并改状态与落盘：它一变，appStateCoordinator 就会让
      // 课表按新的忽略名单重新过滤。不要直接改 ignoreCourses 返回的列表，
      // 那是 unmodifiable 的副本。
      if (value) {
        await courseStore.addIgnoreCourse(ignore.title);
      } else {
        await courseStore.removeIgnoreCourse(ignore.title);
      }
    } catch (e, stackTrace) {
      AppLogger.error('切换忽略课程失败', error: e, stackTrace: stackTrace);
      if (!mounted) return;
      setState(() => ignore.isCompleted = !value);
      if (!mounted) return;
      McFeedback.showMessage(context, message: context.l10n.saveFailedRetry);
    }
  }

  void showCalendarGuidanceDialog(BuildContext context) {
    final httpsUrl = _webcalCalendarSubscriptionUrl ?? '';
    final l10n = context.l10n;

    showMcDialog(
      context: context,
      title: l10n.addCalendarSub,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.calendarGuidanceIntro),
            const SizedBox(height: 16),
            Text(l10n.calendarGuidanceStep1),
            Text(l10n.calendarGuidanceStep2),
            Text(l10n.calendarGuidanceStep3),
            Text(l10n.calendarGuidanceStep4),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: ShapeDecoration(
                color: context.mc.colors.surfaceRaised,
                shape: McSmoothCorners.shape(McRadii.xsBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      httpsUrl,
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(CupertinoIcons.doc_on_doc),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: httpsUrl));
                      if (context.mounted) {
                        McFeedback.showMessage(
                          context,
                          message: l10n.linkCopiedToClipboard,
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(l10n.calendarGuidanceNote),
          ],
        ),
      ),
      actions: [
        McDialogAction<void>(label: l10n.understand, isDefaultAction: true),
      ],
    );
  }
}

class CourseIgnoreItem extends StatelessWidget {
  final CourseIgnore ignore;
  final Function(CourseIgnore, bool) onChanged;

  const CourseIgnoreItem({
    super.key,
    required this.ignore,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    return McListTile(
      leading: Icon(
        ignore.isCompleted
            ? CupertinoIcons.checkmark_square_fill
            : CupertinoIcons.square,
        color: ignore.isCompleted
            ? Theme.of(context).colorScheme.primary
            : colors.tertiaryLabel,
      ),
      title: Text(ignore.title, overflow: TextOverflow.ellipsis),
      onTap: () => onChanged(ignore, !ignore.isCompleted),
    );
  }
}

class CourseIgnore {
  String title;
  bool isCompleted;

  CourseIgnore({required this.title, this.isCompleted = false});
}
