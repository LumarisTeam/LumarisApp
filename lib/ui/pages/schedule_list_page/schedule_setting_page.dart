import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:luamris_ui/luamris_ui.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/services/course_service.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/course_store.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';

import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/school_store.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/ui/pages/user_keys_page/user_keys_page.dart';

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

  @override
  void initState() {
    super.initState();
    courseStore = ref.read(courseStoreProvider.notifier);
    settingsStore = ref.read(settingsStoreProvider.notifier);
    _initData();
  }

  Future<void> _initData() async {
    await _loadCourseData();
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
            if (!isDesktop && canSyncCalendar)
              _buildCalendarSection(context, colors),
            if (canEdit) _buildManagementSection(context, colors),
            if (_ignores.isNotEmpty) _buildIgnoreCourseSection(context),
          ],
        ),
      ),
    );
  }

  Widget _buildCalendarSection(BuildContext context, McColors colors) =>
      McSection(
        header: Text(context.l10n.calendarSubscription),
        children: [
          McListTile(
            leading: Icon(CupertinoIcons.calendar, color: colors.primary),
            title: Text(context.l10n.calendarSubscription),
            showChevron: true,
            onTap: () => Navigator.of(context).push(
              McPageRoute<void>(
                builder: (_) => const UserKeysPage(calendar: true),
              ),
            ),
          ),
        ],
      );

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
