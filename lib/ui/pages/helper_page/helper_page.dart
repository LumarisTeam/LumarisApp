import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../core/utils/platform_utils.dart';

class HelperPage extends StatefulWidget {
  const HelperPage({super.key});

  @override
  State<HelperPage> createState() => _HelperPageState();
}

class _HelperPageState extends State<HelperPage> with TickerProviderStateMixin {
  late TabController _tabController;
  late PageController _pageController;

  List<String> _getTabs(BuildContext context) => [
    context.l10n.helpFeaturesTab,
    context.l10n.helpInstructionsTab,
    context.l10n.helpNotesTab,
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _pageController = PageController();

    // 监听 TabController 变化
    _tabController.addListener(_handleTabChange);
  }

  void _handleTabChange() {
    if (!_tabController.indexIsChanging) {
      _pageController.animateToPage(
        _tabController.index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaPadding = MediaQuery.paddingOf(context);
    final pagePadding = EdgeInsets.fromLTRB(
      16,
      mediaPadding.top + kToolbarHeight + 44,
      16,
      mediaPadding.bottom + 20,
    );

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: McAppBar(
        title: context.l10n.help,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: McTabBar(
            controller: _tabController,
            labels: _getTabs(context),
          ),
        ),
      ),
      body: PageView(
        controller: _pageController,
        onPageChanged: (index) {
          _tabController.animateTo(index);
        },
        children: [
          _buildFeaturesPage(pagePadding),
          _buildInstructionsPage(pagePadding),
          _buildNotesPage(pagePadding),
        ],
      ),
    );
  }

  Widget _buildFeaturesPage(EdgeInsets padding) {
    final colors = context.mc.colors;

    return SingleChildScrollView(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 20),
          McSection(
            children: [
              _buildItem(
                icon: CupertinoIcons.home,
                title: context.l10n.helpFeatureHome,
                description: context.l10n.helpFeatureHomeDesc,
                color: colors.primary,
              ),
              _buildItem(
                icon: CupertinoIcons.calendar,
                title: context.l10n.helpFeatureSchedule,
                description: context.l10n.helpFeatureScheduleDesc,
                color: colors.success,
              ),
              _buildItem(
                icon: CupertinoIcons.chart_bar,
                title: context.l10n.helpFeatureScore,
                description: context.l10n.helpFeatureScoreDesc,
                color: colors.warning,
              ),
              _buildItem(
                icon: CupertinoIcons.person,
                title: context.l10n.helpFeatureProfile,
                description: context.l10n.helpFeatureProfileDesc,
                color: colors.indigo,
              ),
            ],
          ),
          const SizedBox(height: 24),
          McSection(
            children: [
              _buildItem(
                icon: CupertinoIcons.bus,
                title: context.l10n.helpFeatureBus,
                description: context.l10n.helpFeatureBusDesc,
                color: colors.danger,
              ),
              _buildItem(
                icon: CupertinoIcons.book,
                title: context.l10n.helpFeatureProgram,
                description: context.l10n.helpFeatureProgramDesc,
                color: colors.purple,
              ),
            ],
          ),
          const SizedBox(height: 24),
          McSection(
            children: [
              _buildItem(
                icon: CupertinoIcons.bolt,
                title: context.l10n.helpFeatureElectricity,
                description: context.l10n.helpFeatureElectricityDesc,
                color: colors.yellow,
              ),
              _buildItem(
                icon: CupertinoIcons.creditcard,
                title: context.l10n.helpFeaturePayment,
                description: context.l10n.helpFeaturePaymentDesc,
                color: colors.pink,
              ),
              _buildItem(
                icon: CupertinoIcons.map,
                title: context.l10n.campusMap,
                description: context.l10n.helpFeatureMapDesc,
                color: colors.success,
              ),
              _buildItem(
                icon: CupertinoIcons.link,
                title: context.l10n.helpFeatureLinks,
                description: context.l10n.helpFeatureLinksDesc,
                color: colors.primary,
              ),
              _buildItem(
                icon: CupertinoIcons.square_grid_2x2,
                title: context.l10n.shortcuts,
                description: [
                  context.l10n.helpShortcuts,
                  if (PlatformUtils.isAndroid)
                    context.l10n.helpAndroidShortcuts,
                ].join('\n'),
                color: colors.purple,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInstructionsPage(EdgeInsets padding) {
    final colors = context.mc.colors;

    return SingleChildScrollView(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 20),
          McSection(
            children: [
              _buildItem(
                icon: CupertinoIcons.person_circle,
                title: context.l10n.helpInstructionLogin,
                description: context.l10n.helpInstructionLoginDesc,
                color: colors.primary,
              ),
              _buildItem(
                icon: CupertinoIcons.calendar_badge_plus,
                title: context.l10n.helpInstructionCourse,
                description: context.l10n.helpInstructionCourseDesc,
                color: colors.success,
              ),
              _buildItem(
                icon: CupertinoIcons.bell,
                title: context.l10n.helpInstructionReminder,
                description: context.l10n.helpInstructionReminderDesc,
                color: colors.warning,
              ),
              _buildItem(
                icon: CupertinoIcons.arrow_2_circlepath,
                title: context.l10n.helpInstructionSync,
                description: context.l10n.helpInstructionSyncDesc,
                color: colors.cyan,
              ),
              _buildItem(
                icon: CupertinoIcons.square_grid_2x2,
                title: context.l10n.helpInstructionWidget,
                description: context.l10n.helpInstructionWidgetDesc,
                color: colors.purple,
              ),
              _buildItem(
                icon: CupertinoIcons.calendar,
                title: context.l10n.calendarSubscription,
                description: context.l10n.helpInstructionCalendarDesc,
                color: colors.success,
              ),
              _buildItem(
                icon: CupertinoIcons.bolt,
                title: context.l10n.electricityManagement,
                description: context.l10n.helpInstructionElectricityDesc,
                color: colors.warning,
              ),
              _buildItem(
                icon: CupertinoIcons.link,
                title: context.l10n.mcpTitle,
                description: context.l10n.helpInstructionMcpDesc,
                color: colors.primary,
              ),
              _buildItem(
                icon: CupertinoIcons.chevron_left_slash_chevron_right,
                title: context.l10n.developerMode,
                description: context.l10n.helpInstructionDeveloperModeDesc,
                color: colors.indigo,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNotesPage(EdgeInsets padding) {
    final colors = context.mc.colors;

    return SingleChildScrollView(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 20),
          McSection(
            children: [
              _buildItem(
                icon: CupertinoIcons.arrow_clockwise,
                title: context.l10n.helpNoteUpdate,
                color: colors.success,
              ),
              _buildItem(
                icon: CupertinoIcons.exclamationmark_triangle,
                title: context.l10n.helpNoteData,
                color: colors.warning,
              ),
              _buildItem(
                icon: CupertinoIcons.chat_bubble_text,
                title: context.l10n.helpNoteFeedback,
                color: colors.primary,
              ),
              _buildItem(
                icon: CupertinoIcons.lock_shield,
                title: context.l10n.helpNotePrivacy,
                color: colors.indigo,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItem({
    required IconData icon,
    required String title,
    required Color color,
    String? description,
  }) {
    return McListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: ShapeDecoration(
          color: color.withValues(alpha: 0.12),
          shape: McSmoothCorners.shape(McRadii.controlBorder),
        ),
        child: Icon(icon, size: 20, color: color),
      ),
      title: Text(title),
      subtitle: description == null ? null : Text(description),
    );
  }
}
