import 'dart:convert';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/ui/components/loading_state_view.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';

import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/state/course_store.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';

import '../../components/page_app_bar.dart';

/// 自定义课程管理页面
///
/// 提供自定义课程的增删改查功能
class CustomCourseManagePage extends ConsumerStatefulWidget {
  const CustomCourseManagePage({super.key});

  @override
  ConsumerState<CustomCourseManagePage> createState() =>
      _CustomCourseManagePageState();
}

class _CustomCourseManagePageState
    extends ConsumerState<CustomCourseManagePage> {
  late List<CourseModel> customCourses;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCustomCourses();
  }

  Future<void> _loadCustomCourses() async {
    setState(() {
      isLoading = true;
    });

    final prefs = PrefsService.instance;
    final String? jsonString = prefs.getString(PrefsKeys.CUSTOM_COURSE_DATA);

    if (jsonString != null) {
      try {
        final List<dynamic> jsonList = jsonDecode(jsonString);
        var migratedLegacySunday = false;
        customCourses = jsonList
            .map((json) => CourseModel.fromJson(json))
            .where((course) => course.isCustom)
            .map((course) {
              if (course.weekday == 0) {
                migratedLegacySunday = true;
                return _copyCourseWithWeekday(course, DateTime.sunday);
              }
              return course;
            })
            .toList();
        if (migratedLegacySunday) {
          await _saveCustomCourses();
        }
      } catch (e) {
        customCourses = [];
      }
    } else {
      customCourses = [];
    }

    setState(() {
      isLoading = false;
    });
  }

  Future<void> _saveCustomCourses() async {
    final prefs = PrefsService.instance;
    final jsonString = jsonEncode(
      customCourses.map((course) => course.toJson()).toList(),
    );
    await prefs.setString(PrefsKeys.CUSTOM_COURSE_DATA, jsonString);
  }

  void _showAddCourseDialog() {
    showAddEditCourseSheet(
      context: context,
      onSave: (course) async {
        setState(() {
          customCourses.add(course);
        });
        await _saveCustomCourses();
        await _refreshCourseStore();
        if (mounted && context.mounted) {
          McFeedback.showMessage(context, message: context.l10n.courseAdded);
        }
      },
    );
  }

  void _showEditCourseDialog(CourseModel course) {
    showAddEditCourseSheet(
      context: context,
      course: course,
      onSave: (updatedCourse) async {
        setState(() {
          final index = customCourses.indexWhere(
            (c) => c.lessonId == course.lessonId,
          );
          if (index != -1) {
            customCourses[index] = updatedCourse;
          }
        });
        await _saveCustomCourses();
        await _refreshCourseStore();
        if (mounted && context.mounted) {
          McFeedback.showMessage(context, message: context.l10n.courseAdded);
        }
      },
    );
  }

  Future<void> _deleteCourse(CourseModel course) async {
    final confirm = await showMcDialog(
      context: context,
      title: context.l10n.confirmDelete,
      content: Text(context.l10n.confirmDeleteCourseContent(course.courseName)),
      actions: [
        McDialogAction<bool>(label: context.l10n.cancel, value: false),
        McDialogAction<bool>(
          label: context.l10n.delete,
          value: true,
          isDestructiveAction: true,
        ),
      ],
    );

    if (confirm == true) {
      setState(() {
        customCourses.removeWhere((c) => c.lessonId == course.lessonId);
      });
      await _saveCustomCourses();
      await _refreshCourseStore();
      if (mounted) {
        McFeedback.showMessage(context, message: context.l10n.courseDeleted);
      }
    }
  }

  Future<void> _refreshCourseStore() async {
    await ref.read(courseStoreProvider.notifier).loadCourses();
    await ref.read(scheduleStoreProvider.notifier).refreshLocalCourses();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final primaryColor = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: PageAppBar(
        titleWidget: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Text(
                l10n.customCourses,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (customCourses.isNotEmpty)
              Center(
                child: Text(
                  l10n.customCoursesCount(customCourses.length),
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.secondaryLabel,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(CupertinoIcons.add),
            onPressed: _showAddCourseDialog,
            tooltip: l10n.addCourse,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: isLoading
                ? Center(
                    child: LoadingStateView(
                      title: l10n.readingCustomCourses,
                      subtitle: l10n.readingCustomCoursesSubtitle,
                    ),
                  )
                : customCourses.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: primaryColor.withValues(alpha: 0.1),
                            borderRadius: McRadii.cardBorder,
                          ),
                          child: Icon(
                            CupertinoIcons.calendar_badge_plus,
                            size: 48,
                            color: primaryColor,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          l10n.noCustomCourses,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.noCustomCoursesSubtitle,
                          style: TextStyle(
                            fontSize: 15,
                            color: colors.secondaryLabel,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: customCourses.length,
                    itemBuilder: (context, index) {
                      final course = customCourses[index];
                      return McCard.elevated(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        onPressed: () {
                          _showEditCourseDialog(course);
                        },
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    course.courseName,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      _buildInfoChip(
                                        CupertinoIcons.placemark,
                                        course.room.isEmpty
                                            ? l10n.noLocation
                                            : course.room,
                                        colors.primary,
                                      ),
                                      _buildInfoChip(
                                        CupertinoIcons.clock,
                                        _formatCourseTime(course),
                                        colors.success,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            McPopoverMenu<String>(
                              showCheckmark: false,
                              items: <McPopoverMenuItem<String>>[
                                McPopoverMenuItem<String>(
                                  value: 'edit',
                                  label: l10n.editCourse,
                                  icon: CupertinoIcons.pencil,
                                ),
                                McPopoverMenuItem<String>(
                                  value: 'delete',
                                  label: l10n.deleteCourse,
                                  icon: CupertinoIcons.trash,
                                  isDestructive: true,
                                ),
                              ],
                              onSelected: (String value) {
                                if (value == 'edit') {
                                  _showEditCourseDialog(course);
                                } else if (value == 'delete') {
                                  _deleteCourse(course);
                                }
                              },
                              child: Tooltip(
                                message: l10n.moreFunctions,
                                child: SizedBox(
                                  width: 40,
                                  height: 40,
                                  child: Icon(
                                    CupertinoIcons.ellipsis_circle,
                                    size: 19,
                                    color: colors.secondaryLabel,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.1),
        shape: McSmoothCorners.shape(McRadii.controlBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  String _formatCourseTime(CourseModel course) {
    final l10n = context.l10n;
    return '${_getWeekdayName(l10n, course.weekday)} '
        '${l10n.periodRange(course.startUnit, course.endUnit)}';
  }
}

List<String> _getWeekdayNames(dynamic l10n) {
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

const List<int> _weekdayDropdownValues = [
  DateTime.sunday,
  DateTime.monday,
  DateTime.tuesday,
  DateTime.wednesday,
  DateTime.thursday,
  DateTime.friday,
  DateTime.saturday,
];

int _normalizeCourseWeekday(int weekday) {
  if (weekday == 0) {
    return DateTime.sunday;
  }
  if (weekday >= DateTime.monday && weekday <= DateTime.sunday) {
    return weekday;
  }
  return DateTime.monday;
}

String _getWeekdayName(dynamic l10n, int weekday) {
  return _getWeekdayNames(l10n)[_normalizeCourseWeekday(weekday)];
}

CourseModel _copyCourseWithWeekday(CourseModel course, int weekday) {
  return CourseModel(
    weekIndexes: course.weekIndexes,
    teachers: course.teachers,
    room: course.room,
    courseName: course.courseName,
    courseCode: course.courseCode,
    weekday: weekday,
    startUnit: course.startUnit,
    endUnit: course.endUnit,
    credits: course.credits,
    lessonId: course.lessonId,
    campus: course.campus,
    isCustom: course.isCustom,
  );
}

/// 添加/编辑课程对话框
/// 以 Apple HIG 卡片堆叠 Sheet 弹出添加/编辑自定义课程表单。
Future<void> showAddEditCourseSheet({
  required BuildContext context,
  CourseModel? course,
  required Function(CourseModel) onSave,
}) {
  return showMcSheet<void>(
    context: context,
    builder: (_) => AddEditCourseDialog(course: course, onSave: onSave),
  );
}

class AddEditCourseDialog extends StatefulWidget {
  final CourseModel? course;
  final Function(CourseModel) onSave;

  const AddEditCourseDialog({super.key, this.course, required this.onSave});

  @override
  State<AddEditCourseDialog> createState() => _AddEditCourseDialogState();
}

class _AddEditCourseDialogState extends State<AddEditCourseDialog> {
  late TextEditingController _courseNameController;
  late TextEditingController _roomController;
  late TextEditingController _teacherController;
  late TextEditingController _creditsController;
  late int _selectedWeekday;
  late int _startUnit;
  late int _endUnit;
  late List<int> _selectedWeeks;

  final List<int> _availableWeeks = List.generate(20, (index) => index + 1);

  @override
  void initState() {
    super.initState();
    _courseNameController = TextEditingController(
      text: widget.course?.courseName ?? '',
    );
    _roomController = TextEditingController(text: widget.course?.room ?? '');
    _teacherController = TextEditingController(
      text: widget.course?.teachers.join(', ') ?? '',
    );
    _creditsController = TextEditingController(
      text: widget.course?.credits ?? '',
    );
    _selectedWeekday = _normalizeCourseWeekday(
      widget.course?.weekday ?? DateTime.monday,
    );
    _startUnit = widget.course?.startUnit ?? 1;
    _endUnit = widget.course?.endUnit ?? 2;
    _selectedWeeks =
        widget.course != null && widget.course!.weekIndexes.isNotEmpty
        ? List.from(widget.course!.weekIndexes)
        : List.of(_availableWeeks);
  }

  @override
  void dispose() {
    _courseNameController.dispose();
    _roomController.dispose();
    _teacherController.dispose();
    _creditsController.dispose();
    super.dispose();
  }

  void _save() {
    if (_courseNameController.text.trim().isEmpty) {
      McFeedback.showMessage(context, message: context.l10n.courseName);
      return;
    }

    final course = CourseModel(
      weekIndexes: _selectedWeeks,
      teachers: _teacherController.text
          .trim()
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      room: _roomController.text.trim(),
      courseName: _courseNameController.text.trim(),
      courseCode: 'CUSTOM_${DateTime.now().millisecondsSinceEpoch}',
      weekday: _selectedWeekday,
      startUnit: _startUnit,
      endUnit: _endUnit,
      credits: _creditsController.text.trim(),
      lessonId:
          widget.course?.lessonId ??
          'CUSTOM_${DateTime.now().millisecondsSinceEpoch}',
      campus: '',
      isCustom: true,
    );

    widget.onSave(course);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final weekdays = _getWeekdayNames(l10n);
    final colors = context.mc.colors;
    final phone = McResponsive.isPhone(context);

    return Material(
      color: CupertinoColors.systemGroupedBackground.resolveFrom(context),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (phone)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  width: 36,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colors.tertiaryLabel,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              Row(
                children: [
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    onPressed: () => Navigator.pop(context),
                    child: Text(l10n.cancel),
                  ),
                  Expanded(
                    child: Text(
                      widget.course == null ? l10n.addCourse : l10n.editCourse,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _courseNameController,
                    builder: (_, value, _) => CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      onPressed: value.text.trim().isEmpty ? null : _save,
                      child: Text(
                        l10n.save,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
              Flexible(
                fit: phone ? FlexFit.tight : FlexFit.loose,
                child: SingleChildScrollView(
                  primary: phone,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _group([
                        _field(
                          l10n.courseName,
                          _courseNameController,
                          CupertinoIcons.book,
                        ),
                        _field(
                          l10n.courseRoom,
                          _roomController,
                          CupertinoIcons.placemark,
                        ),
                        _field(
                          l10n.courseTeacher,
                          _teacherController,
                          CupertinoIcons.person,
                        ),
                        _field(
                          l10n.courseCredits,
                          _creditsController,
                          CupertinoIcons.number,
                        ),
                      ]),
                      const SizedBox(height: 20),
                      _group([
                        _picker(
                          l10n.courseWeekday,
                          _selectedWeekday,
                          _weekdayDropdownValues,
                          (i) => weekdays[i],
                          (i) => _selectedWeekday = i,
                        ),
                        _picker(
                          l10n.courseStartUnit,
                          _startUnit,
                          List.generate(12, (i) => i + 1),
                          l10n.periodUnit,
                          (i) {
                            _startUnit = i;
                            if (_endUnit < i) _endUnit = i;
                          },
                        ),
                        _picker(
                          l10n.courseEndUnit,
                          _endUnit,
                          List.generate(13 - _startUnit, (i) => i + _startUnit),
                          l10n.periodUnit,
                          (i) => _endUnit = i,
                        ),
                      ]),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 20, 0, 8),
                        child: Text(
                          l10n.courseWeeks,
                          style: TextStyle(
                            fontSize: 14,
                            color: colors.secondaryLabel,
                          ),
                        ),
                      ),
                      _group([_weekGrid()]),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _weekGrid() {
    final double cellWidth = MediaQuery.textScalerOf(context).scale(16) * 3;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final int columns = (constraints.maxWidth / cellWidth).floor().clamp(
            1,
            5,
          );
          return Wrap(
            children: [
              for (final week in _availableWeeks)
                SizedBox(
                  width: constraints.maxWidth / columns,
                  child: _weekButton(week),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _weekButton(int week) {
    final bool selected = _selectedWeeks.contains(week);
    final Color accent = CupertinoColors.activeBlue.resolveFrom(context);
    return Semantics(
      label: context.l10n.weekUnit(week),
      selected: selected,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => setState(() {
          if (!_selectedWeeks.remove(week)) {
            _selectedWeeks.add(week);
          }
        }),
        child: ExcludeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            alignment: Alignment.center,
            margin: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: selected ? accent.withValues(alpha: 0.13) : null,
            ),
            child: Text(
              '$week',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: selected ? accent : context.mc.colors.secondaryLabel,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _group(List<Widget> rows) => DecoratedBox(
    decoration: BoxDecoration(
      color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
        context,
      ),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        for (final row in rows) ...[
          if (row != rows.first)
            Divider(
              height: 0,
              thickness: 0.5,
              indent: 16,
              color: CupertinoColors.separator.resolveFrom(context),
            ),
          row,
        ],
      ],
    ),
  );

  Widget _field(String label, TextEditingController controller, IconData icon) {
    final credits = controller == _creditsController;
    return CupertinoTextField(
      controller: controller,
      decoration: null,
      placeholder: controller == _courseNameController ? '$label *' : label,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      prefix: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Icon(icon, size: 20, color: context.mc.colors.secondaryLabel),
      ),
      clearButtonMode: OverlayVisibilityMode.editing,
      keyboardType: credits
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      textInputAction: credits ? TextInputAction.done : TextInputAction.next,
    );
  }

  Widget _picker(
    String title,
    int value,
    List<int> options,
    String Function(int) format,
    ValueChanged<int> select,
  ) {
    return McPopoverMenu<int>(
      selectedValue: value,
      items: [
        for (final i in options) McPopoverMenuItem(value: i, label: format(i)),
      ],
      onSelected: (i) => setState(() => select(i)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(child: Text(title, style: const TextStyle(fontSize: 16))),
            Expanded(
              child: Text(
                format(value),
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: 16,
                  color: context.mc.colors.secondaryLabel,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              CupertinoIcons.chevron_up_chevron_down,
              size: 14,
              color: context.mc.colors.secondaryLabel,
            ),
          ],
        ),
      ),
    );
  }
}
