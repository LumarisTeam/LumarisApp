import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/features/education/models/edu_fetch_models.dart';
import 'package:ios_club_app/features/education/services/score_service.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:ios_club_app/features/education/models/score_model.dart';
import 'package:ios_club_app/ui/components/modal_components.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/state/school_store.dart';

import '../../../core/utils/error_message_resolver.dart';

class ScorePage extends ConsumerStatefulWidget {
  const ScorePage({super.key});

  @override
  ConsumerState<ScorePage> createState() => _ScorePageState();
}

class _ScorePageState extends ConsumerState<ScorePage>
    with SingleTickerProviderStateMixin {
  final List<ScoreList> _scoreList = [];
  bool _isLoading = true;
  bool _isFool = false;
  final List<ScoreList> _yearList = [];
  bool _isYear = false;
  int _scope = 0;
  bool _calendarLabels = false;
  bool _isRefreshing = false;
  bool _hasInitialized = false;

  late PageController pageController = PageController();
  late int _currentIndex = 0;
  bool _selectorMenuOpen = false;
  final List<String> _selectorList = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateSelectors();
    if (!_hasInitialized) {
      _hasInitialized = true;
      _loadLabelPreference();
      refresh();
    }
  }

  Future<void> _loadLabelPreference() async {
    final prefs = await PrefsService.getInstanceAsync();
    if (mounted) {
      setState(() {
        _calendarLabels = prefs.getBool(PrefsKeys.scoreCalendarLabels) ?? false;
        _updateSelectors();
      });
    }
  }

  Future<void> _setLabelPreference(bool value) async {
    setState(() {
      _calendarLabels = value;
      _updateSelectors();
    });
    final prefs = await PrefsService.getInstanceAsync();
    await prefs.setBool(PrefsKeys.scoreCalendarLabels, value);
  }

  @override
  void dispose() {
    pageController.dispose();
    super.dispose();
  }

  Future<void> refresh({bool isRefresh = false}) async {
    if (!mounted || _isRefreshing) return;
    _isRefreshing = true;
    final l10n = context.l10n;

    setState(() {
      _isLoading = _scoreList.isEmpty || _isFool;
    });

    try {
      final snapshot = await ScoreService.getScores(
        policy: isRefresh || _isFool
            ? FetchPolicy.refresh
            : FetchPolicy.localFirst,
      );

      _applyScoreData(snapshot.data, isLoading: false);
      if (!mounted) return;
      if (snapshot.isStale && snapshot.data.isNotEmpty) {
        McFeedback.showMessage(context, message: l10n.refreshFailedFallback);
      }
    } catch (e, stackTrace) {
      if (mounted) {
        McFeedback.showMessage(
          context,
          message: resolveEduErrorMessage(e, l10n, fallback: l10n.fetchFailed),
        );
      }
      AppLogger.error('[ScorePage] 获取数据失败', error: e, stackTrace: stackTrace);
    } finally {
      _isFool = false;
      _isRefreshing = false;
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _applyScoreData(List<ScoreList> scores, {required bool isLoading}) {
    if (!mounted) return;
    setState(() {
      _scoreList
        ..clear()
        ..addAll(scores);
      _yearList.clear();
      final groups = <String, ScoreList>{};
      for (final score in scores) {
        final text = '${score.semester.semester} ${score.semester.name}';
        final match = RegExp(r'(\d{4})\s*[-–—]\s*(\d{2,4})').firstMatch(text);
        final key = match == null ? score.semester.semester : match.group(1)!;
        final group = groups[key];
        if (group == null) {
          groups[key] = ScoreList(
            semester: score.semester,
            list: score.list.toList(),
          );
        } else {
          group.list.addAll(score.list);
        }
      }
      _yearList.addAll(groups.values);
      _isLoading = isLoading;
      _updateSelectors();
      if (pageController.hasClients && _scope != 0) {
        pageController.jumpToPage(_currentIndex);
      }
    });
  }

  String _yearLabel(int index) {
    final l10n = context.l10n;
    return switch (index) {
      0 => l10n.year1,
      1 => l10n.year2,
      2 => l10n.year3,
      3 => l10n.year4,
      4 => l10n.year5,
      5 => l10n.year6,
      6 => l10n.year7,
      7 => l10n.year8,
      8 => l10n.year9,
      9 => l10n.year10,
      _ => '${index + 1}',
    };
  }

  String _semesterLabel(int index) {
    final score = _scoreList[index];
    if (_calendarLabels) {
      return score.semester.name.isNotEmpty
          ? score.semester.name
          : score.semester.semester;
    }
    final years = _yearList.reversed.toList();
    final yearIndex = years.indexWhere(
      (year) => year.list.any(score.list.contains),
    );
    final text = '${score.semester.semester} ${score.semester.name}';
    final isSpring = RegExp(r'(?:[-_]2\b|第二学期|春)').hasMatch(text);
    return '${_yearLabel(yearIndex < 0 ? 0 : yearIndex)}${isSpring ? context.l10n.semesterSpringShort : context.l10n.semesterAutumnShort}';
  }

  void _updateSelectors() {
    _selectorList.clear();
    if (_scope == 1) {
      for (var i = 0; i < _scoreList.length; i++) {
        _selectorList.add(_semesterLabel(i));
      }
    } else if (_scope == 2) {
      for (var i = 0; i < _yearList.length; i++) {
        final semester = _yearList[i].semester;
        final match = RegExp(
          r'\d{4}\s*[-–—]\s*\d{2,4}',
        ).firstMatch('${semester.semester} ${semester.name}');
        _selectorList.add(
          _calendarLabels && match != null
              ? '${match.group(0)} ${context.l10n.scoreAcademicYear}'
              : _yearLabel(_yearList.length - i - 1),
        );
      }
    }
    if (_currentIndex >= _selectorList.length) _currentIndex = 0;
  }

  void _setScope(int? value) {
    if (value == null) return;
    setState(() {
      _scope = value;
      _isYear = value == 2;
      _currentIndex = 0;
      _updateSelectors();
    });
    if (pageController.hasClients && value != 0) pageController.jumpToPage(0);
  }

  Future<void> _showLabelSettings() async {
    final l10n = context.l10n;
    final calendarLabels = await showMcActionSheet<bool>(
      context: context,
      title: l10n.scoreSemesterFormat,
      options: [
        McActionSheetOption(value: false, label: l10n.scoreFormatGrade),
        McActionSheetOption(value: true, label: l10n.scoreFormatCalendar),
      ],
      selectedValue: _calendarLabels,
      cancelText: l10n.cancel,
    );
    if (calendarLabels == null || !mounted) return;
    _setLabelPreference(calendarLabels);
  }

  void _handleFoolishMode() {
    final demoScores = <ScoreList>[
      for (final item in _scoreList)
        ScoreList(
          semester: item.semester,
          list: [
            for (final score in item.list)
              ScoreModel.fromJson({
                ...score.toJson(),
                'grade': '100',
                'gpa': '5',
                'gradeDetail': '666',
              }),
          ],
        ),
    ];
    _isFool = true;
    _applyScoreData(demoScores, isLoading: false);

    McFeedback.showMessage(context, message: context.l10n.foolishModeMessage);
  }

  @override
  Widget build(BuildContext context) {
    final school = ref.watch(schoolStoreProvider).school;
    final canGradeQuery = school?.supports(Feature.gradeQuery) ?? true;

    if (school != null && !canGradeQuery) {
      return McPageScaffold(
        navigationBarStyle: McNavigationBarStyle.compact,
        title: context.l10n.scoresAndGpa,
        slivers: [
          McSliverCenter(
            child: McEmpty.placeholder(
              card: false,
              icon: CupertinoIcons.info_circle,
              title: context.l10n.schoolNotSupported,
            ),
          ),
        ],
      );
    }

    // 检查是否为游客模式
    if (!ref.watch(userStoreProvider).isLogin) {
      return McPageScaffold(
        slivers: [
          McSliverCenter(
            child: McEmpty.placeholder(
              card: false,
              icon: CupertinoIcons.exclamationmark_triangle_fill,
              title: context.l10n.notLoggedIn,
              description: context.l10n.pleaseLoginFirst,
              action: McButton.primary(
                onPressed: () => AppRouter.push(AppRoutes.login),
                child: Text(context.l10n.goToLogin),
              ),
            ),
          ),
        ],
      );
    }

    if (_isLoading) {
      return McPageScaffold.builder(
        bodyBuilder: (context, mediaPadding) => Center(
          child: Padding(
            padding: const EdgeInsets.all(McSpacing.xl),
            child: McLoading(
              title: context.l10n.fetchingScores,
              message: context.l10n.readingScoresSubtitle,
            ),
          ),
        ),
      );
    }

    return McPageScaffold.builder(
      bodyBuilder: (context, mediaPadding) => Column(
        children: [
          _buildAppBar(),
          _buildStatsCard(),
          if (_scoreList.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: McSpacing.md,
                vertical: McSpacing.xs,
              ),
              child: SizedBox(
                width: double.infinity,
                child: McSegmentedControl<int>(
                  groupValue: _scope,
                  onValueChanged: _setScope,
                  children: {
                    0: Text(context.l10n.scoreCumulative),
                    1: Text(context.l10n.scoreBySemester),
                    2: Text(context.l10n.scoreByYear),
                  },
                ),
              ),
            ),
            if (_scope != 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: McSpacing.md),
                child: _buildDropdownSelector(),
              ),
          ],
          Expanded(child: _buildScoreList()),
        ],
      ),
    );
  }

  Widget _buildAppBar() {
    return SafeArea(
      bottom: false,
      child: McPageHeader(
        title: context.l10n.scoresAndGpa,
        actions: [
          if (_scoreList.isNotEmpty)
            IconButton(
              onPressed: _showLabelSettings,
              tooltip: context.l10n.scoreSemesterFormat,
              icon: const Icon(CupertinoIcons.gear),
            ),
          if (!_isFool)
            IconButton(
              onPressed: _handleFoolishMode,
              icon: const Icon(CupertinoIcons.smiley),
            ),
          IconButton(
            onPressed: () => refresh(isRefresh: true),
            icon: const Icon(CupertinoIcons.arrow_clockwise),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsCard() {
    if (_scoreList.isEmpty) {
      return Container();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: McSpacing.xs,
        horizontal: McSpacing.md,
      ),
      child: McCard.elevated(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                McSpacing.md,
                14,
                McSpacing.md,
                0,
              ),
              child: Text(
                _scope == 0
                    ? context.l10n.scoreCumulative
                    : _selectorList[_currentIndex],
                style: TextStyle(color: context.mc.colors.secondaryLabel),
              ),
            ),
            _buildStatsPadding(
              scoreList: _scope == 0
                  ? null
                  : (_isYear ? _yearList : _scoreList)[_currentIndex],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsPadding({ScoreList? scoreList}) {
    final canGpa =
        ref
            .read(schoolStoreProvider)
            .school
            ?.supports(Feature.gpaCalculation) ??
        true;
    return Padding(
      padding: const EdgeInsets.all(McSpacing.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (canGpa)
            _buildStatItem(
              icon: CupertinoIcons.checkmark_seal,
              value: scoreList == null
                  ? ScoreList.getTotalGpa(_scoreList).toStringAsFixed(2)
                  : scoreList.totalGpa.toStringAsFixed(2),
              label: 'GPA',
              color: context.mc.colors.success,
            ),
          _buildStatItem(
            icon: CupertinoIcons.book,
            value: scoreList == null
                ? ScoreList.getTotalCourse(_scoreList).toString()
                : scoreList.totalCourse.toString(),
            label: context.l10n.passedCourses,
            color: context.mc.colors.primary,
          ),
          McAnimatedButton(
            onTap: _showCreditInfoDialog,
            scaleOnPress: 0.94,
            child: _buildStatItem(
              icon: CupertinoIcons.chart_bar,
              value: scoreList == null
                  ? ScoreList.getTotalCredit(_scoreList).toStringAsFixed(1)
                  : scoreList.totalCredit.toStringAsFixed(1),
              label: context.l10n.totalCredits,
              withInfo: true,
              color: context.mc.colors.cyan,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem({
    required IconData icon,
    required String value,
    required String label,
    bool withInfo = false,
    Color? color,
  }) {
    final colors = context.mc.colors;
    return Column(
      children: [
        Icon(icon, size: 32, color: color),
        Text(
          value,
          style: McTextStyles.label(
            context,
          ).copyWith(fontWeight: FontWeight.bold),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (withInfo)
              Icon(
                CupertinoIcons.info_circle,
                size: 9,
                color: colors.secondaryLabel,
              ),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.bold,
                color: colors.secondaryLabel,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showCreditInfoDialog() {
    showMcDialog(
      context: context,
      title: context.l10n.creditInfoTitle,
      content: Text(context.l10n.creditInfoContent),
      actions: [
        McDialogAction<void>(label: context.l10n.ok, isDefaultAction: true),
      ],
    );
  }

  Widget _buildDropdownSelector() {
    final colors = context.mc.colors;
    return McPopoverMenu<int>(
      items: List.generate(_selectorList.length, (index) {
        return McPopoverMenuItem<int>(
          value: index,
          label: _selectorList[index],
        );
      }),
      selectedValue: _currentIndex,
      matchTriggerWidth: true,
      onOpenChanged: (open) {
        if (_selectorMenuOpen != open) {
          setState(() => _selectorMenuOpen = open);
        }
      },
      onSelected: _handleSelectorChanged,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: McSpacing.md,
          vertical: 14,
        ),
        decoration: ShapeDecoration(
          color: colors.cardBackground,
          shape: McSmoothCorners.shape(McRadii.navigationBorder),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _selectorList[_currentIndex],
                overflow: TextOverflow.ellipsis,
                style: McTextStyles.subhead(
                  context,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            AnimatedRotation(
              turns: _selectorMenuOpen ? 0.5 : 0,
              duration: const Duration(milliseconds: 180),
              child: Icon(
                CupertinoIcons.chevron_down,
                size: 16,
                color: colors.secondaryLabel,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleSelectorChanged(int? value) {
    if (value == null || value >= _selectorList.length) {
      return;
    }

    setState(() {
      _currentIndex = value;
    });

    if (pageController.hasClients) {
      pageController.jumpToPage(value);
    }
  }

  Widget _buildScoreList() {
    return _scoreList.every((score) => score.list.isEmpty)
        ? _buildEmptyState()
        : _scope == 0
        ? _buildCumulativeList()
        : _isYear
        ? _buildYearList()
        : _buildSemesterList();
  }

  Widget _buildCumulativeList() {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      children: [
        for (final (index, score) in _scoreList.indexed)
          if (score.list.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: McSpacing.xl),
              child: _buildScoreGroup(score.list, title: _semesterLabel(index)),
            ),
      ],
    );
  }

  Widget _buildScoreGroup(List<ScoreModel> scores, {String? title}) {
    if (scores.isEmpty) return const SizedBox.shrink();
    return McSection(
      header: title == null ? null : Text(title),
      children: [for (final score in scores) _buildScoreItem(score)],
    );
  }

  Widget _buildSemesterList() {
    return PageView.builder(
      controller: pageController,
      onPageChanged: (index) {
        setState(() {
          _currentIndex = index;
        });
      },
      itemCount: _scoreList.length,
      itemBuilder: (context, index) => _buildSemesterCard(_scoreList[index]),
    );
  }

  Widget _buildYearList() {
    return PageView.builder(
      controller: pageController,
      itemCount: _yearList.length,
      onPageChanged: (index) {
        setState(() {
          _currentIndex = index;
        });
      },
      itemBuilder: (context, index) => _buildYearCard(_yearList[index]),
    );
  }

  Widget _buildYearCard(ScoreList score) => _buildSemesterCard(score);

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.all(McSpacing.md),
      child: McEmpty.retry(
        card: false,
        title: context.l10n.noScores,
        description: context.l10n.noScoresSubtitle,
        icon: CupertinoIcons.book_fill,
        retryLabel: context.l10n.refreshDataBtn,
        onRetry: () => refresh(isRefresh: true),
      ),
    );
  }

  Widget _buildSemesterCard(ScoreList score) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.only(top: McSpacing.md),
          sliver: _buildScoreSliverList(score.list),
        ),
      ],
    );
  }

  Widget _buildScoreSliverList(List<ScoreModel> scores) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      sliver: McSliverSection(
        itemCount: scores.length,
        itemBuilder: (context, index) => _buildScoreItem(scores[index]),
      ),
    );
  }

  Widget _buildScoreItem(ScoreModel item) {
    final colors = context.mc.colors;
    final canGpa =
        ref
            .read(schoolStoreProvider)
            .school
            ?.supports(Feature.gpaCalculation) ??
        true;
    return McListTile(
      onTap: () => _showScoreDetails(item),
      title: Text(
        '${item.name}${item.isMinor ? ' (${context.l10n.minorCourse})' : ''}',
      ),
      subtitle: Text(
        [
          context.l10n.creditUnit(item.credit),
          if (canGpa) context.l10n.gpaLabel(item.gpa),
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            item.grade,
            style: McTextStyles.sectionTitle(
              context,
            ).copyWith(fontWeight: FontWeight.w600, color: colors.label),
          ),
          const SizedBox(width: McSpacing.xs),
          Icon(
            CupertinoIcons.chevron_right,
            size: 18,
            color: colors.tertiaryLabel,
          ),
        ],
      ),
    );
  }

  Future<void> _showScoreDetails(ScoreModel score) async {
    final isTablet = McResponsive.isTablet(context);
    final content = _buildScoreDetailsContent(score, isTablet);

    if (isTablet) {
      final screenSize = MediaQuery.sizeOf(context);
      final dialogWidth = (screenSize.width * 0.36)
          .clamp(420.0, 560.0)
          .toDouble();
      final maxDialogHeight = screenSize.height * 0.78;

      await showMcDialog<void>(
        context: context,
        width: dialogWidth,
        content: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxDialogHeight),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: McSpacing.lg,
              vertical: 18,
            ),
            child: content,
          ),
        ),
      );
    } else {
      await showMcBottomSheet(
        context: context,
        builder: (_) => content,
        showHandle: true,
        contentPadding: const EdgeInsets.all(McSpacing.xl),
        scrollable: true,
        maxHeight: MediaQuery.sizeOf(context).height * 0.6,
      );
    }
  }

  Widget _buildScoreDetailsContent(ScoreModel score, bool isTablet) {
    final colors = context.mc.colors;
    final canGpa =
        ref
            .read(schoolStoreProvider)
            .school
            ?.supports(Feature.gpaCalculation) ??
        true;
    return SizedBox(
      width: isTablet ? 420 : double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: McSpacing.md,
          vertical: McSpacing.xs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ModalHeader(
              title: score.name,
              subtitle: score.isMinor ? context.l10n.minorCourse : null,
            ),
            McSection(
              children: [
                McListTile(
                  leading: Icon(CupertinoIcons.star_fill, color: colors.yellow),
                  title: Text(context.l10n.courseCreditLabel),
                  subtitle: Text(context.l10n.creditUnit(score.credit)),
                ),
                McListTile(
                  leading: Icon(
                    CupertinoIcons.chart_bar_fill,
                    color: colors.danger,
                  ),
                  title: Text(context.l10n.courseScoreLabel),
                  subtitle: Text(score.grade),
                ),
                if (canGpa)
                  McListTile(
                    leading: Icon(
                      CupertinoIcons.star_circle_fill,
                      color: colors.success,
                    ),
                    title: Text(context.l10n.courseGpaLabel),
                    subtitle: Text(score.gpa),
                  ),
                McListTile(
                  leading: Icon(
                    CupertinoIcons.doc_text_fill,
                    color: colors.primary,
                  ),
                  title: Text(context.l10n.scoreDetail),
                  subtitle: Text(score.gradeDetail),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
