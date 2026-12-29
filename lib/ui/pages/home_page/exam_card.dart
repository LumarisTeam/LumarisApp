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
              showMcBottomSheet<void>(
                context: context,
                builder: (_) => _buildExamTip(exam),
                showHandle: true,
                contentPadding: const EdgeInsets.all(McSpacing.xl),
                maxHeight: MediaQuery.sizeOf(context).height * 0.85,
              );
            },
          ),
        ),
    ];
  }

  Widget _buildExamTip(ExamData exam) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final isTablet = McResponsive.isTablet(context);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            exam.title,
            style: TextStyle(
              fontSize: isTablet ? 24 : 22,
              fontWeight: FontWeight.w700,
              color: colors.label,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: isTablet ? 24 : 20),
          SheetInfoRow(
            icon: CupertinoIcons.clock_fill,
            label: l10n.examTime,
            value: exam.time,
            color: colors.success,
          ),
          if (exam.location.isNotEmpty) ...[
            SizedBox(height: isTablet ? 16 : 14),
            SheetInfoRow(
              icon: CupertinoIcons.location_solid,
              label: l10n.examLocation,
              value: exam.location,
              color: colors.warning,
            ),
          ],
          if (exam.seat.isNotEmpty) ...[
            SizedBox(height: isTablet ? 16 : 14),
            SheetInfoRow(
              icon: CupertinoIcons.number_square_fill,
              label: l10n.seatNumber,
              value: exam.seat,
              color: colors.danger,
            ),
          ],
          SizedBox(height: isTablet ? 24 : 20),
        ],
      ),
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
