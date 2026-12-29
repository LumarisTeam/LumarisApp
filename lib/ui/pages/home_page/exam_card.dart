import 'package:luamris_ui/luamris_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/core/utils/error_message_resolver.dart';
import 'package:ios_club_app/core/services/course_color_manager.dart';
import 'package:ios_club_app/features/education/models/exam_result.dart';
import 'package:ios_club_app/features/education/services/exam_service.dart';

import 'package:ios_club_app/ui/components/modal_components.dart';

import 'home_section_header.dart';

class ExamCard extends StatefulWidget {
  const ExamCard({super.key});

  @override
  State<StatefulWidget> createState() => _ExamCardState();
}

class _ExamCardState extends State<ExamCard> {
  List<ExamData> examItems = [];
  bool isLoading = true;
  String? errorMessage;
  bool isNetworkError = false;

  @override
  void initState() {
    super.initState();
    isLoading = true;
    ExamService.getExamResult().then((result) {
      if (!mounted) {
        return;
      }
      setExam(result);
    });
  }

  void setExam(ExamResult result) {
    if (!mounted) {
      return;
    }
    setState(() {
      if (result.isSuccess) {
        examItems = result.exams
            .map(
              (course) => ExamData(
                title: course.name,
                time: course.examTime,
                location: course.room,
                color: CourseColorManager.generateSoftColor(course),
                seat: course.seatNo,
              ),
            )
            .toList();
        errorMessage = null;
        isNetworkError = false;
      } else {
        examItems = [];
        errorMessage = result.errorMessage;
        isNetworkError = result.isNetworkError;
      }
      isLoading = false;
    });
  }

  Future<void> getExam() async {
    if (!mounted) {
      return;
    }
    setState(() {
      isLoading = true;
      errorMessage = null;
    });
    final result = await ExamService.getExamResult(isRefresh: true);
    if (!mounted) {
      return;
    }
    setExam(result);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        HomeSectionHeader(
          title: l10n.upcomingExams,
          trailing: McSectionAction(
            icon: CupertinoIcons.arrow_clockwise,
            label: l10n.refreshData,
            loading: isLoading,
            onPressed: getExam,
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
          child: McAnimatedCard(child: McSection(children: _buildRows())),
        ),
      ],
    );
  }

  List<Widget> _buildRows() {
    final l10n = context.l10n;
    if (isLoading) {
      return [
        Padding(
          padding: const EdgeInsets.all(McSpacing.lg),
          child: Center(
            child: McLoading(
              title: l10n.fetchingScores,
              message: l10n.loadingExamsSubtitle,
              compact: true,
            ),
          ),
        ),
      ];
    }

    // 显示错误信息
    if (errorMessage != null) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: McSpacing.lg,
            vertical: McSpacing.xxl + McSpacing.lg,
          ),
          child: McEmpty.placeholder(
            card: false,
            title: isNetworkError ? l10n.networkError : l10n.loadFailed,
            description: resolveErrorMessage(errorMessage!, l10n),
            icon: isNetworkError
                ? CupertinoIcons.wifi_slash
                : CupertinoIcons.exclamationmark_triangle,
          ),
        ),
      ];
    }

    if (examItems.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: McSpacing.lg,
            vertical: McSpacing.xxl + McSpacing.lg,
          ),
          child: McEmpty.placeholder(
            card: false,
            title: l10n.empty,
            description: l10n.noExamsSubtitle,
            icon: CupertinoIcons.hourglass,
          ),
        ),
      ];
    }

    // 判断是否为平板布局（宽度大于600）
    final isTablet = McResponsive.isTablet(context);
    return [
      for (final (index, exam) in examItems.indexed)
        McAnimatedListItem(
          index: index,
          child: McEventTile(
            accentColor: exam.color,
            accentBarHeight: isTablet ? 42 : 52,
            title: exam.title,
            metaRows: [
              [McEventMeta(icon: CupertinoIcons.clock, label: exam.time)],
              [
                if (exam.location.isNotEmpty)
                  McEventMeta(
                    icon: CupertinoIcons.placemark_fill,
                    label: exam.location,
                  ),
                if (exam.seat.isNotEmpty)
                  McEventMeta(
                    icon: CupertinoIcons.calendar,
                    label: l10n.seatNumberLabel(exam.seat),
                  ),
              ],
            ],
            onTap: () {
              if (isTablet) {
                showMcDialog(context: context, content: _buildExamTip(exam));
              } else {
                showMcBottomSheet(
                  context: context,
                  builder: (_) => _buildExamTip(exam),
                  showHandle: true,
                  contentPadding: const EdgeInsets.all(McSpacing.xl),
                  scrollable: true,
                  maxHeight: MediaQuery.sizeOf(context).height * 0.6,
                );
              }
            },
          ),
        ),
    ];
  }

  Widget _buildExamTip(ExamData exam) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ModalHeader(title: exam.title),
        McSection(
          children: [
            McListTile(
              leading: Icon(CupertinoIcons.clock, color: colors.success),
              title: Text(l10n.examTime),
              subtitle: Text(exam.time),
            ),
            if (exam.location.isNotEmpty)
              McListTile(
                leading: Icon(CupertinoIcons.placemark, color: colors.warning),
                title: Text(l10n.examLocation),
                subtitle: Text(exam.location),
              ),
            if (exam.seat.isNotEmpty)
              McListTile(
                leading: Icon(CupertinoIcons.calendar, color: colors.danger),
                title: Text(l10n.seatNumber),
                subtitle: Text(exam.seat),
              ),
          ],
        ),
      ],
    );
  }
}

class ExamData {
  final String title;
  final String time;
  final String location;
  final Color color;
  final String seat;

  ExamData({
    required this.title,
    required this.time,
    required this.location,
    required this.color,
    required this.seat,
  });
}
