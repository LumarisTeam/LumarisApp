import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/week_start_utils.dart';

import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/services/education_write_guard.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:ios_club_app/state/schedule_style_store.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/ui/components/loading_state_view.dart';
import 'package:ios_club_app/ui/components/schedule/course_detail_sheet.dart';
import 'package:ios_club_app/ui/components/schedule/schedule_background_image.dart';
import 'package:ios_club_app/ui/components/schedule/schedule_grid.dart';
import 'package:ios_club_app/ui/components/schedule/schedule_visual_style.dart';
import 'package:ios_club_app/ui/components/schedule/weekday_header.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/state/school_store.dart';
import 'package:ios_club_app/ui/pages/schedule_list_page/custom_course_manage_page.dart';

import '../../../core/utils/app_logger.dart';
import '../../../core/utils/error_message_resolver.dart';
import '../../components/schedule/schedule_import_empty_state.dart';

enum _CustomCourseAction { edit, delete }

// 条件导入 dart:io，仅在非 Web 环境中使用
// import 'dart:io' if (dart.library.html) 'dart:html' as io;

/// 课表列表页面
///
/// 简约的苹果风格设计，展示完整的课程表
class ScheduleListPage extends ConsumerStatefulWidget {
  const ScheduleListPage({super.key});

  @override
  ConsumerState<ScheduleListPage> createState() => _ScheduleListPageState();
}

class _ScheduleListPageState extends ConsumerState<ScheduleListPage> {
  PageController? _pageController;

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  void _jumpToPage(int page) {
    final scheduleStore = ref.read(scheduleStoreProvider.notifier);
    scheduleStore.jumpToPage(page);
    final controller = _pageController;
    if (controller != null && controller.hasClients) {
      controller.jumpToPage(ref.read(scheduleStoreProvider).currentPage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = PlatformUtils.isDesktop;
    final (hasSchool, canCourseSchedule, weekStartDay) = ref.watch(
      schoolStoreProvider.select(
        (value) => (
          value.school != null,
          value.school?.supports(Feature.courseSelection) ?? true,
          value.school?.weekStartDay ?? School.defaultWeekStartDay,
        ),
      ),
    );

    if (hasSchool && !canCourseSchedule) {
      return Scaffold(
        extendBodyBehindAppBar: true,
        appBar: McAppBar(title: context.l10n.schedule),
        body: Center(child: Text(context.l10n.schoolNotSupported)),
      );
    }

    final systemIsDark = Theme.of(context).brightness == Brightness.dark;
    // 仅订阅课表外观与背景相关设置字段，无关设置变更不触发课表页重建。
    final (scheduleBackground, showCourseGrid, _, _, _, _, _, _) = ref.watch(
      settingsStoreProvider.select(
        (s) => (
          s.scheduleBackground,
          s.showCourseGrid,
          s.customBackgroundImage,
          s.customBackgroundImageLight,
          s.customBackgroundImageDark,
          s.customBackgroundIsDark,
          s.customBackgroundIsDarkLight,
          s.customBackgroundIsDarkDark,
        ),
      ),
    );
    // 不在此处监听 currentPage / maxWeek，避免滑动切周时重建整个课表页。
    final (isLoading, allCourses, currentWeek, cellHeight, isYanTa) = ref.watch(
      scheduleStoreProvider.select(
        (s) => (s.isLoading, s.allCourses, s.currentWeek, s.height, s.isYanTa),
      ),
    );
    final isLogin = ref.watch(userStoreProvider.select((user) => user.isLogin));
    final styleState = ref.watch(scheduleStyleStoreProvider);
    final settingsStore = ref.read(settingsStoreProvider.notifier);

    final backgroundPath = settingsStore.backgroundImageFor(
      isDark: systemIsDark,
    );
    final hasCustomBackground =
        scheduleBackground == 'custom' && backgroundPath.isNotEmpty;
    final isDark = settingsStore.scheduleIsDark(systemIsDark: systemIsDark);

    final visualStyle = ScheduleVisualStyle.from(
      styleState: styleState,
      showGrid: showCourseGrid,
      cellHeight: cellHeight,
      isDark: isDark,
    );

    return Scaffold(
      body: Builder(
        builder: (context) {
          final content = Column(
            children: [
              // 顶部工具栏
              _buildTopBar(context, isDesktop, styleState.pageTextColor),
              // 课表内容
              Expanded(
                child: Builder(
                  builder: (context) {
                    if (isLoading) {
                      return Center(
                        child: LoadingStateView(
                          title: context.l10n.loadingSchedule,
                          subtitle: context.l10n.loadingScheduleSubtitle,
                        ),
                      );
                    }

                    if (!isLogin && allCourses.isEmpty) {
                      return Center(
                        child: SingleChildScrollView(
                          child: ScheduleImportEmptyState(
                            onImport: () =>
                                context.push<bool>(AppRoutes.htmlImport),
                          ),
                        ),
                      );
                    }

                    return PageView.builder(
                      controller: _pageController ??= PageController(
                        initialPage: ref
                            .read(scheduleStoreProvider)
                            .currentPage,
                      ),
                      onPageChanged: (index) {
                        ref
                            .read(scheduleStoreProvider.notifier)
                            .setCurrentPage(index);
                      },
                      itemCount: allCourses.length,
                      itemBuilder: (context, index) {
                        return _WeekScheduleView(
                          weekIndex: index,
                          currentWeek: currentWeek,
                          courses: allCourses[index],
                          weekStartDay: weekStartDay,
                          isYanTa: isYanTa,
                          visualStyle: visualStyle,
                          onCourseTap: (course) =>
                              _showCourseDetail(course, visualStyle.isDark),
                          onCourseLongPress: (course) {
                            if (course.isCustom) {
                              _showCourseActions(course);
                            }
                          },
                          onConflictCourseTap: (courses) =>
                              _showConflictCourseSelector(courses, visualStyle),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          );

          return hasCustomBackground
              ? Stack(
                  fit: StackFit.expand,
                  children: [_buildBackgroundImage(backgroundPath), content],
                )
              : content;
        },
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    bool isDesktop,
    Color? pageTextColor,
  ) {
    return SafeArea(
      bottom: false,
      child: McPageHeader(
        titleWidget: Align(
          alignment: AlignmentDirectional.centerStart,
          child: isDesktop
              ? _buildDesktopWeekNav(context, pageTextColor)
              : _buildWeekPicker(context, pageTextColor),
        ),
        actions: _buildActionButtons(context),
      ),
    );
  }

  Widget _buildWeekPicker(
    BuildContext context,
    Color? pageTextColor, {
    bool compact = false,
  }) {
    return Consumer(
      builder: (context, ref, _) {
        final (currentWeek, maxWeek, currentPage) = ref.watch(
          scheduleStoreProvider.select(
            (s) => (s.currentWeek, s.maxWeek, s.currentPage),
          ),
        );
        final colors = context.mc.colors;
        final l10n = context.l10n;
        final hasCurrentWeek = currentWeek > 0 && currentWeek <= maxWeek;
        final displayedWeek = currentPage <= 0
            ? l10n.allSchedules
            : l10n.weekUnit(currentPage);
        final displayedLabel =
            compact && hasCurrentWeek && currentPage == currentWeek
            ? '$displayedWeek (${l10n.currentWeekLabel})'
            : displayedWeek;
        final weekText = currentWeek <= 0
            ? l10n.weeksUntilStart(1 - currentWeek)
            : l10n.currentWeek(currentWeek);

        return McPopoverMenu<int>(
          width: 240,
          selectedValue: currentPage,
          items: [
            if (hasCurrentWeek)
              McPopoverMenuItem(
                value: currentWeek,
                label:
                    '${l10n.currentWeekLabel} · ${l10n.weekUnit(currentWeek)}',
              ),
            McPopoverMenuItem(value: 0, label: l10n.allSchedules),
            for (int week = 1; week <= maxWeek; week++)
              if (week != currentWeek)
                McPopoverMenuItem(value: week, label: l10n.weekUnit(week)),
          ],
          onSelected: _jumpToPage,
          child: Padding(
            // 左侧不留白，与其他主页面的标题对齐。
            padding: const EdgeInsetsDirectional.fromSTEB(0, 4, 8, 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        displayedLabel,
                        style: TextStyle(
                          fontSize: compact ? 18 : 20,
                          fontWeight: compact
                              ? FontWeight.w600
                              : FontWeight.w700,
                          color: pageTextColor ?? colors.label,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      CupertinoIcons.chevron_down,
                      size: 12,
                      color: pageTextColor ?? colors.label,
                    ),
                  ],
                ),
                if (!compact) ...[
                  const SizedBox(height: 2),
                  Text(
                    weekText,
                    style: TextStyle(
                      fontSize: 13,
                      color:
                          pageTextColor?.withValues(alpha: 0.8) ??
                          Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDesktopWeekNav(BuildContext context, Color? pageTextColor) {
    final l10n = context.l10n;
    return Row(
      children: [
        IconButton(
          icon: const Icon(CupertinoIcons.chevron_left),
          onPressed: () {
            final currentPage = ref.read(scheduleStoreProvider).currentPage;
            _jumpToPage((currentPage - 1).ceil());
          },
          tooltip: l10n.previousWeek,
        ),
        _buildWeekPicker(context, pageTextColor, compact: true),
        IconButton(
          icon: const Icon(CupertinoIcons.chevron_right),
          onPressed: () {
            final currentPage = ref.read(scheduleStoreProvider).currentPage;
            _jumpToPage(currentPage + 1);
          },
          tooltip: l10n.nextWeek,
        ),
      ],
    );
  }

  List<Widget> _buildActionButtons(BuildContext context) {
    final l10n = context.l10n;
    final isLogin = ref.watch(userStoreProvider.select((u) => u.isLogin));
    return [
      // 个性化配置
      IconButton(
        icon: const Icon(CupertinoIcons.paintbrush),
        onPressed: () => AppRouter.push(AppRoutes.schedulePersonalization),
        tooltip: l10n.schedulePersonalization,
      ),
      // 游客模式：HTML 导入
      if (!isLogin)
        IconButton(
          icon: const Icon(CupertinoIcons.arrow_up_to_line),
          onPressed: () => context.push<bool>(AppRoutes.htmlImport),
          tooltip: l10n.htmlImport,
        ),
      // 刷新
      IconButton(
        key: const ValueKey('scheduleRefresh'),
        icon: const Icon(CupertinoIcons.arrow_clockwise),
        onPressed: _handleRefresh,
        tooltip: l10n.refreshSchedule,
      ),
      // 设置
      IconButton(
        icon: const Icon(CupertinoIcons.gear),
        onPressed: () => AppRouter.push(AppRoutes.scheduleSetting),
        tooltip: l10n.scheduleSettingsTitle,
      ),
    ];
  }

  /// 构建背景图片
  Widget _buildBackgroundImage(String imagePath) {
    return ScheduleBackgroundImage(imagePath: imagePath);
  }

  Future<void> _handleRefresh() async {
    final l10n = context.l10n;
    McFeedback.showMessage(context, message: l10n.updatingSchedule);
    try {
      await ref.read(scheduleStoreProvider.notifier).refreshCourses();
      if (!mounted) return;
      final ScheduleState schedule = ref.read(scheduleStoreProvider);
      // 游客没有可更新的服务器数据，刷新只重新读取本地课表。
      if (!ref.read(userStoreProvider).isLogin) {
        McFeedback.showMessage(context, message: l10n.updateComplete);
        return;
      }
      final ScheduleRefreshResult? result = schedule.lastRefresh;
      // 结果已被更新的刷新或账号切换作废，由后者负责提示。
      if (result == null) return;
      final bool showsLocalCourses = schedule.allCourses.any(
        (courses) => courses.isNotEmpty,
      );
      McFeedback.showMessage(
        context,
        message: result.error == null
            ? l10n.updateComplete
            : showsLocalCourses
            ? l10n.updateFailedShowingLocal
            : l10n.updateFailed,
      );
    } on TimeoutException {
      if (mounted) {
        McFeedback.showMessage(context, message: l10n.updateTimeout);
      }
    } catch (error, stackTrace) {
      AppLogger.error('更新课表失败', error: error, stackTrace: stackTrace);
      if (mounted) {
        McFeedback.showMessage(
          context,
          message: resolveEduErrorMessage(
            error,
            l10n,
            fallback: l10n.updateFailed,
          ),
        );
      }
    }
  }

  void _showCourseDetail(CourseModel course, bool isDark) {
    CourseDetailSheet.show(
      context,
      course,
      isDark: isDark,
      onEdit: course.isCustom ? () => _editCustomCourse(course) : null,
      onDelete: course.isCustom ? () => _deleteCustomCourse(course) : null,
    );
  }

  /// 显示冲突课程选择列表
  void _showConflictCourseSelector(
    List<CourseModel> courses,
    ScheduleVisualStyle visualStyle,
  ) {
    final l10n = context.l10n;

    showMcBottomSheet(
      context: context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              l10n.selectCourse,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 12),
          McSection(
            children: [
              for (final course in courses)
                McListTile(
                  leading: Container(
                    width: 8,
                    height: 40,
                    decoration: ShapeDecoration(
                      color: visualStyle.colorFor(course),
                      shape: McSmoothCorners.shape(McRadii.xsBorder),
                    ),
                  ),
                  title: Text(course.courseName),
                  subtitle: Text(
                    '${course.room} · ${l10n.periodRange(course.startUnit, course.endUnit)}',
                  ),
                  onTap: () {
                    // 弹层挂在根 Navigator 上，必须用弹层自己的 context 关闭；
                    // 用页面的 context 会命中 StatefulShellBranch 的嵌套
                    // Navigator，把本页弹出栈底。
                    Navigator.pop(sheetContext);
                    _showCourseDetail(course, visualStyle.isDark);
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
      showHandle: true,
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      scrollable: true,
      maxHeight: MediaQuery.sizeOf(context).height * 0.6,
    );
  }

  Future<void> _showCourseActions(CourseModel course) async {
    final colors = context.mc.colors;
    final l10n = context.l10n;

    final action = await showCupertinoModalPopup<_CustomCourseAction>(
      context: context,
      builder: (popupContext) => MediaQuery(
        data: MediaQuery.of(
          popupContext,
        ).copyWith(platformBrightness: colors.brightness),
        child: McActionSheet(
          actions: [
            McActionSheetAction(
              onPressed: () =>
                  Navigator.of(popupContext).pop(_CustomCourseAction.edit),
              child: Text(
                l10n.editCourse,
                style: TextStyle(color: colors.label),
              ),
            ),
            McActionSheetAction(
              isDestructiveAction: true,
              onPressed: () =>
                  Navigator.of(popupContext).pop(_CustomCourseAction.delete),
              child: Text(l10n.deleteCourse),
            ),
          ],
          cancelButton: McActionSheetAction(
            onPressed: () => Navigator.of(popupContext).pop(),
            child: Text(l10n.cancel),
          ),
        ),
      ),
    );
    if (!mounted) return;

    switch (action) {
      case _CustomCourseAction.edit:
        _editCustomCourse(course);
      case _CustomCourseAction.delete:
        await _deleteCustomCourse(course);
      case null:
        break;
    }
  }

  void _editCustomCourse(CourseModel course) {
    showAddEditCourseSheet(
      context: context,
      course: course,
      onSave: (updatedCourse) async {
        await _saveUpdatedCustomCourse(updatedCourse);
        if (mounted && context.mounted) {
          McFeedback.showMessage(context, message: context.l10n.courseModified);
        }
      },
    );
  }

  Future<void> _deleteCustomCourse(CourseModel course) async {
    final l10n = context.l10n;
    final confirm = await showMcDialog(
      context: context,
      title: l10n.confirmDelete,
      content: Text(l10n.confirmDeleteCourseContent(course.courseName)),
      actions: [
        McDialogAction<bool>(label: l10n.cancel, value: false),
        McDialogAction<bool>(
          label: l10n.delete,
          value: true,
          isDestructiveAction: true,
        ),
      ],
    );

    if (confirm == true) {
      final prefs = PrefsService.instance;
      final jsonString = prefs.getString(PrefsKeys.CUSTOM_COURSE_DATA);

      if (jsonString != null) {
        try {
          final jsonList = jsonDecode(jsonString) as List<dynamic>;
          final customCourses = jsonList
              .map((json) => CourseModel.fromJson(json as Map<String, dynamic>))
              .where((c) => c.isCustom && c.lessonId != course.lessonId)
              .toList();

          final updatedJsonString = jsonEncode(
            customCourses.map((c) => c.toJson()).toList(),
          );
          await prefs.setString(
            PrefsKeys.CUSTOM_COURSE_DATA,
            updatedJsonString,
          );
          EducationWriteGuard.bumpDataVersion();
          TaskExecutor.invalidateCache();
          await ref.read(scheduleStoreProvider.notifier).refreshLocalCourses();

          if (mounted) {
            McFeedback.showMessage(context, message: l10n.courseDeleted);
          }
        } catch (e) {
          if (mounted) {
            McFeedback.showMessage(context, message: l10n.deleteFailed);
          }
        }
      }
    }
  }

  Future<void> _saveUpdatedCustomCourse(CourseModel updatedCourse) async {
    final prefs = PrefsService.instance;
    final jsonString = prefs.getString(PrefsKeys.CUSTOM_COURSE_DATA);

    if (jsonString != null) {
      try {
        final jsonList = jsonDecode(jsonString) as List<dynamic>;
        final customCourses = jsonList
            .map((json) => CourseModel.fromJson(json as Map<String, dynamic>))
            .where((c) => c.isCustom)
            .toList();

        final index = customCourses.indexWhere(
          (c) => c.lessonId == updatedCourse.lessonId,
        );
        if (index != -1) {
          customCourses[index] = updatedCourse;
        }

        final updatedJsonString = jsonEncode(
          customCourses.map((c) => c.toJson()).toList(),
        );
        await prefs.setString(PrefsKeys.CUSTOM_COURSE_DATA, updatedJsonString);
        EducationWriteGuard.bumpDataVersion();
        TaskExecutor.invalidateCache();
        await ref.read(scheduleStoreProvider.notifier).refreshLocalCourses();
      } catch (e) {
        // 处理错误
      }
    }
  }
}

/// 单个周课表页。
///
/// 每个周页持有自己的 ScrollController，用于保留各自的滚动位置。
class _WeekScheduleView extends StatefulWidget {
  const _WeekScheduleView({
    required this.weekIndex,
    required this.currentWeek,
    required this.courses,
    required this.weekStartDay,
    required this.isYanTa,
    required this.visualStyle,
    required this.onCourseTap,
    required this.onCourseLongPress,
    required this.onConflictCourseTap,
  });

  final int weekIndex;
  final int currentWeek;
  final List<CourseModel> courses;
  final int weekStartDay;
  final bool isYanTa;
  final ScheduleVisualStyle visualStyle;
  final void Function(CourseModel) onCourseTap;
  final void Function(CourseModel) onCourseLongPress;
  final void Function(List<CourseModel>) onConflictCourseTap;

  @override
  State<_WeekScheduleView> createState() => _WeekScheduleViewState();
}

class _WeekScheduleViewState extends State<_WeekScheduleView> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final weekStartDate = widget.weekIndex == 0
        ? WeekStartUtils.getWeekStart(DateTime.now(), widget.weekStartDay)
        : WeekStartUtils.getWeekStart(
            DateTime.now(),
            widget.weekStartDay,
          ).add(Duration(days: (widget.weekIndex - widget.currentWeek) * 7));

    return Column(
      children: [
        WeekdayHeader(
          weekStartDate: weekStartDate,
          currentWeek: widget.weekIndex == 0 ? null : widget.weekIndex,
          showDate: widget.weekIndex > 0,
          showGrid: widget.visualStyle.showGrid,
          highlightToday: widget.currentWeek != 0,
          height: widget.visualStyle.headerHeight,
          timeColumnWidth: widget.visualStyle.timeColumnWidth,
          hideDateUnderDay: widget.visualStyle.hideDateUnderDay,
          textColor: widget.visualStyle.pageTextColor,
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom,
            ),
            child: SizedBox(
              height: widget.visualStyle.gridHeight,
              child: ScheduleGrid(
                courses: widget.courses,
                cellHeight: widget.visualStyle.cellHeight,
                weekStartDay: widget.weekStartDay,
                isYanTa: widget.isYanTa,
                showGrid: widget.visualStyle.showGrid,
                visualStyle: widget.visualStyle,
                onCourseTap: widget.onCourseTap,
                onCourseLongPress: widget.onCourseLongPress,
                onConflictCourseTap: widget.onConflictCourseTap,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
