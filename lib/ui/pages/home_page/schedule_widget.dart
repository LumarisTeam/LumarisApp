import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/core/models/schedule_item.dart';
import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/core/services/schedule_color_resolver.dart';
import 'package:ios_club_app/state/schedule_style_store.dart';

import 'package:ios_club_app/features/system/notifications/notification_service.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/ui/components/schedule/course_detail_sheet.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';

import '../../../routes/router.dart';
import '../../../state/user_store.dart';
import '../../components/schedule/schedule_import_empty_state.dart';
import 'home_section_header.dart';

class ScheduleWidget extends ConsumerStatefulWidget {
  const ScheduleWidget({super.key});

  @override
  ConsumerState<ScheduleWidget> createState() => _ScheduleWidgetState();
}

class _ScheduleWidgetState extends ConsumerState<ScheduleWidget> {
  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    final scheduleState = ref.watch(scheduleStoreProvider);
    final isLogin = ref.watch(userStoreProvider.select((user) => user.isLogin));
    final showTomorrow = ref.watch(
      settingsStoreProvider.select((settings) => settings.isShowTomorrow),
    );
    final scheduleStore = ref.read(scheduleStoreProvider.notifier);
    ref.watch(settingsStoreProvider);
    final settingsStore = ref.read(settingsStoreProvider.notifier);
    final isDark = settingsStore.scheduleIsDark(
      systemIsDark: Theme.of(context).brightness == Brightness.dark,
    );
    final style = ref.watch(scheduleStyleStoreProvider);
    final homeCourses = scheduleStore.getHomeCourses(
      showTomorrow: showTomorrow,
    );
    final isTablet = McResponsive.isTablet(context);
    final l10n = context.l10n;

    return Column(
      children: [
        HomeSectionHeader(
          title: homeCourses.showTomorrow
              ? l10n.tomorrowSchedule
              : l10n.todayScheduleLabel,
          trailing: McSectionAction(
            icon: CupertinoIcons.gear_solid,
            label: l10n.settings,
            onPressed: () {
              showMcDialog(
                context: context,
                title: l10n.settings,
                content: Consumer(
                  builder: (context, ref, child) {
                    final settings = ref.watch(settingsStoreProvider);
                    final settingsStore = ref.read(
                      settingsStoreProvider.notifier,
                    );

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        McListTile(
                          title: Text(l10n.showTomorrowSchedule),
                          trailing: McSwitch(
                            value: settings.isShowTomorrow,
                            onChanged: (value) async {
                              await settingsStore.setIsShowTomorrow(value);
                            },
                          ),
                        ),
                        if ((PlatformUtils.isIOS || PlatformUtils.isAndroid))
                          McListTile(
                            title: Text(l10n.courseReminder),
                            trailing: McSwitch(
                              value: settings.isRemind,
                              onChanged: (bool value) async {
                                if (!value) {
                                  await settingsStore.setIsRemind(false);
                                  return;
                                }
                                if (!context.mounted) {
                                  return;
                                }
                                final granted =
                                    await NotificationService.ensureReminderPermission(
                                      context,
                                    );
                                if (granted) {
                                  await settingsStore.setIsRemind(true);
                                  await TaskExecutor.checkAndSendCourseReminder(
                                    force: true,
                                  );
                                }
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        ),
        const SizedBox(height: McSpacing.xs),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            McSpacing.md,
            0,
            McSpacing.md,
            McSpacing.xl,
          ),
          child: McAnimatedCard(
            child: Builder(
              builder: (context) {
                final todayCourses = homeCourses.courses;

                if (!isLogin &&
                    scheduleState.allCourses.isEmpty &&
                    todayCourses.isEmpty) {
                  return McCard.elevated(
                    padding: EdgeInsets.zero,
                    child: scheduleState.isLoading
                        ? Padding(
                            padding: const EdgeInsets.all(McSpacing.xl),
                            child: Center(
                              child: McLoading(
                                title: l10n.loadingSchedule,
                                message: l10n.loadingScheduleSubtitle,
                                compact: true,
                              ),
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: McSpacing.md,
                              vertical: McSpacing.xxl + McSpacing.md,
                            ),
                            child: ScheduleImportEmptyState(
                              onImport: () =>
                                  context.push<bool>(AppRoutes.htmlImport),
                            ),
                          ),
                  );
                }

                if (todayCourses.isEmpty) {
                  return McCard.elevated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: McSpacing.md,
                      vertical: McSpacing.xxl + McSpacing.md,
                    ),
                    child: McEmpty.placeholder(
                      card: false,
                      title: l10n.noCourseToday,
                      icon: CupertinoIcons.book_fill,
                      description: l10n.noCourseTodaySubtitle,
                    ),
                  );
                }

                return McSection(
                  children: todayCourses.asMap().entries.map((entry) {
                    final index = entry.key;
                    final course = entry.value;
                    final weekdayNames = _getWeekdayNames(context);
                    final time = TimeService.getStartAndEnd(course);
                    final period = l10n.periodRange(
                      course.startUnit,
                      course.endUnit,
                    );
                    final item = ScheduleItem(
                      title: course.courseName,
                      time: time.start.isEmpty || time.end.isEmpty
                          ? period
                          : '$period ${time.start}-${time.end}',
                      location: course.room,
                      teacher: course.teachers.join(','),
                      description: l10n.scheduleCourseTime(
                        CourseModel.formatWeekRanges(course.weekIndexes),
                        weekdayNames[course.weekday],
                        course.startUnit,
                        course.endUnit,
                      ),
                    );
                    return McAnimatedListItem(
                      index: index,
                      child: _buildScheduleItem(
                        course,
                        item,
                        isTablet,
                        isDark,
                        ScheduleColorResolver.colorForCourse(
                          course,
                          isDark ? style.darkColorPool : style.lightColorPool,
                          style.courseColorOverrides,
                          themeId: isDark
                              ? style.darkColorPoolThemeId
                              : style.lightColorPoolThemeId,
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScheduleItem(
    CourseModel course,
    ScheduleItem item,
    bool isTablet,
    bool isDark,
    Color courseColor,
  ) {
    return McEventTile(
      accentBarKey: const ValueKey('homeCourseColorBar'),
      accentColor: courseColor,
      title: item.title,
      metaRows: [
        [McEventMeta(icon: CupertinoIcons.clock, label: item.time)],
        if (item.location.isNotEmpty)
          [
            McEventMeta(
              icon: CupertinoIcons.placemark_fill,
              label: item.location,
            ),
          ],
      ],
      onTap: () {
        CourseDetailSheet.show(context, course, isDark: isDark);
      },
    );
  }

  Widget buildCourse(ScheduleItem course, bool isTablet) {
    final colors = context.mc.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          course.title,
          style: TextStyle(
            fontSize: isTablet ? 24 : 22,
            fontWeight: FontWeight.w600,
            color: colors.label,
          ),
        ),
        SizedBox(height: isTablet ? 16 : 14),
        Row(
          children: [
            Icon(
              CupertinoIcons.placemark_fill,
              color: colors.primary,
              size: isTablet ? 22 : 20,
            ),
            SizedBox(width: isTablet ? 12 : 10),
            Expanded(
              child: Text(
                course.location,
                style: TextStyle(
                  fontSize: isTablet ? 19 : 17,
                  overflow: TextOverflow.ellipsis,
                ),
                maxLines: 2,
              ),
            ),
          ],
        ),
        SizedBox(height: isTablet ? 16 : 14),
        Row(
          children: [
            Icon(
              CupertinoIcons.person_2_fill,
              color: colors.danger,
              size: isTablet ? 22 : 20,
            ),
            SizedBox(width: isTablet ? 12 : 10),
            Expanded(
              child: Text(
                course.teacher,
                style: TextStyle(
                  fontSize: isTablet ? 19 : 17,
                  overflow: TextOverflow.ellipsis,
                ),
                maxLines: 2,
              ),
            ),
          ],
        ),
        SizedBox(height: isTablet ? 16 : 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              CupertinoIcons.calendar,
              color: colors.success,
              size: isTablet ? 22 : 20,
            ),
            SizedBox(width: isTablet ? 12 : 10),
            Expanded(
              child: Text(
                course.description,
                style: TextStyle(fontSize: isTablet ? 19 : 17),
                overflow: TextOverflow.ellipsis,
                maxLines: 3,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

List<String> _getWeekdayNames(BuildContext context) {
  final l10n = context.l10n;
  return [
    l10n.sunday,
    l10n.monday,
    l10n.tuesday,
    l10n.wednesday,
    l10n.thursday,
    l10n.friday,
    l10n.saturday,
    l10n.sunday,
  ];
}
