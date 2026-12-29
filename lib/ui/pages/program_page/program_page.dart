import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:ios_club_app/features/education/models/plan_course.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/services/course_color_manager.dart';
import 'package:ios_club_app/state/program_page_notifier.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/state/school_store.dart';

class ProgramPage extends ConsumerStatefulWidget {
  const ProgramPage({super.key});

  @override
  ConsumerState<ProgramPage> createState() => _ProgramPageState();
}

class _ProgramPageState extends ConsumerState<ProgramPage>
    with TickerProviderStateMixin {
  TabController? _tabController;

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  void _ensureTabController(int length) {
    if (_tabController?.length == length) return;
    _tabController?.dispose();
    _tabController = length == 0
        ? null
        : TabController(length: length, vsync: this);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final school = ref.watch(schoolStoreProvider).school;
    final canProgram = school?.supports(Feature.program) ?? true;

    if (school != null && !canProgram) {
      return McPageScaffold(
        navigationBarStyle: McNavigationBarStyle.compact,
        title: l10n.programLabel,
        slivers: [
          McSliverCenter(
            child: McEmpty.placeholder(
              card: false,
              icon: CupertinoIcons.info_circle,
              title: l10n.schoolNotSupported,
            ),
          ),
        ],
      );
    }

    final programState = ref.watch(programControllerProvider);
    final controller = ref.read(programControllerProvider.notifier);
    _ensureTabController(programState.programs.length);

    final actions = [
      IconButton(
        tooltip: l10n.refreshData,
        onPressed: programState.isLoading ? null : controller.refreshPrograms,
        icon: const Icon(CupertinoIcons.arrow_clockwise),
      ),
    ];
    if (programState.isLoading ||
        programState.isError ||
        programState.programs.isEmpty) {
      return McPageScaffold(
        navigationBarStyle: McNavigationBarStyle.compact,
        title: l10n.programLabel,
        actions: actions,
        slivers: [
          McSliverCenter(
            child: programState.isLoading
                ? McLoading(
                    title: l10n.programLoading,
                    message: l10n.programLoadingSubtitle,
                  )
                : programState.isError
                ? McEmpty.retry(
                    card: false,
                    title: l10n.loadFailed,
                    retryLabel: l10n.refreshData,
                    onRetry: controller.refreshPrograms,
                  )
                : McEmpty.placeholder(
                    card: false,
                    icon: CupertinoIcons.tray,
                    title: l10n.noData,
                  ),
          ),
        ],
      );
    }
    final colors = context.mc.colors;
    return McPageScaffold.builder(
      title: l10n.programLabel,
      actions: actions,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(McSpacing.navBarHeight),
        child: McTabBar(
          controller: _tabController,
          labels: [
            for (final program in programState.programs)
              controller.semesterTitle(program.term),
          ],
        ),
      ),
      bodyBuilder: (context, mediaPadding) => TabBarView(
        controller: _tabController,
        children: programState.programs.map((program) {
          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: mediaPadding + const EdgeInsets.all(McSpacing.md),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    if (programState.errorMessage.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Container(
                          margin: const EdgeInsets.only(bottom: McSpacing.md),
                          padding: const EdgeInsets.all(14),
                          decoration: ShapeDecoration(
                            color: colors.warningSoft,
                            shape: McSmoothCorners.shape(McRadii.panelBorder),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                CupertinoIcons.info_circle,
                                color: colors.warning,
                              ),
                              const SizedBox(width: McSpacing.sm),
                              Expanded(
                                child: Text(
                                  l10n.programRefreshFailed,
                                  style: McTextStyles.footnote(
                                    context,
                                  ).copyWith(color: colors.secondaryLabel),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    McSliverSection(
                      itemCount: program.courses.length,
                      itemBuilder: (context, index) =>
                          _CourseTile(course: program.courses[index]),
                    ),
                  ],
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.course});

  final PlanCourse course;

  @override
  Widget build(BuildContext context) {
    final courseColor = CourseColorManager.generateSoftColor(
      course.courseTypeName,
    );

    return McListTile(
      leading: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: courseColor, shape: BoxShape.circle),
      ),
      title: Text(course.name),
      subtitle: Text(course.courseTypeName),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 5.0),
        decoration: ShapeDecoration(
          color: courseColor.withValues(alpha: 0.15),
          shape: McSmoothCorners.shape(McRadii.controlBorder),
        ),
        child: Text(
          context.l10n.creditUnit(course.credits.toString()),
          style: McTextStyles.muted(
            context,
          ).copyWith(fontWeight: FontWeight.w500, color: courseColor),
        ),
      ),
    );
  }
}
