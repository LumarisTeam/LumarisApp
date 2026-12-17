import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoActivityIndicator,
        CupertinoDatePicker,
        CupertinoDatePickerMode,
        CupertinoIcons;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/education/models/classroom_models.dart';
import '../../../routes/router.dart';
import '../../../state/app_states.dart';
import '../../../state/empty_classroom_store.dart';
import '../../../state/school_store.dart';
import '../../../state/user_store.dart';
import '../../components/loading_state_view.dart';
import '../../components/mc_date_strip.dart';
import '../../components/page_app_bar.dart';

/// 空教室查询页。
///
/// 纯表单查询：选择校区 / 教学楼 / 日期 / 节次 / 容量 / 类型，点查询后
/// 展示空闲教室。状态由 autoDispose 的 [emptyClassroomStoreProvider] 持有，
/// 离开页面即丢弃。
class EmptyClassroomPage extends ConsumerWidget {
  const EmptyClassroomPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;

    if (kIsWeb) {
      return _UnsupportedView(
        icon: CupertinoIcons.desktopcomputer,
        title: l10n.webNotSupported,
      );
    }

    final school = ref.watch(
      schoolStoreProvider.select((state) => state.school),
    );
    if (school?.code.toUpperCase() != 'XAUAT') {
      return _UnsupportedView(
        icon: CupertinoIcons.rectangle_grid_2x2,
        title: l10n.emptyClassroomUnsupportedSchool,
      );
    }

    final bool isLogin = ref.watch(
      userStoreProvider.select((state) => state.isLogin),
    );
    if (!isLogin) {
      return _UnsupportedView(
        icon: CupertinoIcons.person_crop_circle,
        title: l10n.guestMode,
        description: l10n.guestModeSubtitle,
      );
    }

    final state = ref.watch(emptyClassroomStoreProvider);
    final notifier = ref.read(emptyClassroomStoreProvider.notifier);

    return Scaffold(
      backgroundColor: context.mc.groupedBackground,
      appBar: PageAppBar(title: l10n.emptyClassroomTitle),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _FilterCard(state: state, notifier: notifier),
                    const SizedBox(height: 16),
                    _ResultsSection(state: state, notifier: notifier),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnsupportedView extends StatelessWidget {
  const _UnsupportedView({
    required this.icon,
    required this.title,
    this.description = '',
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.mc.groupedBackground,
      appBar: PageAppBar(title: context.l10n.emptyClassroomTitle),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: McEmpty.placeholder(
          icon: icon,
          title: title,
          description: description,
        ),
      ),
    );
  }
}

class _FilterCard extends StatelessWidget {
  const _FilterCard({required this.state, required this.notifier});

  final EmptyClassroomState state;
  final EmptyClassroomNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final start = _today();
    final List<DateTime> dates = List<DateTime>.generate(
      14,
      (index) => start.add(Duration(days: index)),
    );
    final DateTime selected = DateTime.tryParse(state.selectedDate) ?? start;
    final String locale = Localizations.localeOf(context).toString();
    final String selectedLabel = DateFormat.yMMMEd(locale).format(selected);

    final List<McPopoverMenuItem<int>> campusItems = [
      for (final campus in state.campuses)
        McPopoverMenuItem<int>(value: campus.id, label: campus.name),
    ];
    final String campusName =
        state.campuses
            .where((campus) => campus.id == state.campusId)
            .map((campus) => campus.name)
            .firstOrNull ??
        '';

    final List<McPopoverMenuItem<int>> buildingItems = [
      McPopoverMenuItem<int>(value: 0, label: l10n.emptyClassroomAllBuildings),
      for (final building in state.buildings)
        McPopoverMenuItem<int>(value: building.id, label: building.name),
    ];
    final String buildingName = state.selectedBuildingId == 0
        ? l10n.emptyClassroomAllBuildings
        : state.buildings
                  .where((building) => building.id == state.selectedBuildingId)
                  .map((building) => building.name)
                  .firstOrNull ??
              '';

    final List<McPopoverMenuItem<int>> roomTypeItems = [
      McPopoverMenuItem<int>(value: 0, label: l10n.emptyClassroomAllRoomTypes),
      for (final type in state.roomTypes)
        McPopoverMenuItem<int>(value: type.id, label: type.name),
    ];
    final String roomTypeName = state.selectedRoomTypeId == 0
        ? l10n.emptyClassroomAllRoomTypes
        : state.roomTypes
                  .where((type) => type.id == state.selectedRoomTypeId)
                  .map((type) => type.name)
                  .firstOrNull ??
              '';

    return McCard.grouped(
      child: Column(
        children: [
          _FormFieldBlock(
            label: l10n.emptyClassroomCampus,
            child: _MenuField(
              value: campusName,
              selectedValue: state.campusId,
              items: campusItems,
              enabled: !state.isLoadingFilters && state.campuses.isNotEmpty,
              loading: state.isLoadingFilters,
              onSelected: notifier.selectCampus,
            ),
          ),
          _divider(context),
          _FormFieldBlock(
            label: l10n.emptyClassroomBuilding,
            child: _MenuField(
              value: buildingName,
              selectedValue: state.selectedBuildingId,
              items: buildingItems,
              enabled: !state.isLoadingFilters && state.buildings.isNotEmpty,
              loading: state.isLoadingFilters,
              onSelected: notifier.selectBuilding,
            ),
          ),
          _divider(context),
          _FormFieldBlock(
            label: l10n.emptyClassroomDate,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    selectedLabel,
                    style: context.mc.textMuted,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: Icon(
                    CupertinoIcons.calendar,
                    size: 20,
                    color: colors.primary,
                  ),
                  tooltip: l10n.emptyClassroomSelectDate,
                  onPressed: () => _pickDate(context, selected),
                ),
              ],
            ),
            child: McDateStrip(
              dates: dates,
              selectedDate: selected,
              onSelected: (index) => notifier.selectDate(dates[index]),
            ),
          ),
          _divider(context),
          _FormFieldBlock(
            label: l10n.emptyClassroomPeriod,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _QuickPeriods(state: state, notifier: notifier),
                const SizedBox(height: 8),
                if (state.isLoadingFilters)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Center(child: CupertinoActivityIndicator()),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final unit in state.units)
                        _UnitChip(
                          unit: unit,
                          selected: state.selectedUnits.contains(unit.value),
                          onTap: () => notifier.toggleUnit(unit.value),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          _divider(context),
          _FormFieldBlock(
            label: l10n.emptyClassroomMinSeats,
            child: _MinSeatsField(
              value: state.minSeats,
              onChanged: notifier.setMinSeats,
            ),
          ),
          _divider(context),
          _FormFieldBlock(
            label: l10n.emptyClassroomRoomType,
            child: _MenuField(
              value: roomTypeName,
              selectedValue: state.selectedRoomTypeId,
              items: roomTypeItems,
              enabled: !state.isLoadingFilters && state.roomTypes.isNotEmpty,
              loading: state.isLoadingFilters,
              onSelected: notifier.selectRoomType,
            ),
          ),
          _divider(context),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: McButton.primary(
              onPressed:
                  state.isQuerying ||
                      state.isLoadingFilters ||
                      state.filterError
                  ? null
                  : () {
                      if (state.selectedUnits.isEmpty) {
                        McFeedback.showMessage(
                          context,
                          message: l10n.emptyClassroomSelectPeriodFirst,
                        );
                        return;
                      }
                      notifier.query();
                    },
              child: state.isQuerying
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CupertinoActivityIndicator(
                          radius: 8,
                          color: colors.primaryForeground,
                        ),
                        const SizedBox(width: 8),
                        Text(l10n.emptyClassroomQuerying),
                      ],
                    )
                  : Text(l10n.emptyClassroomQuery),
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      color: context.mc.colors.separator.withValues(alpha: 0.5),
    );
  }

  Future<void> _pickDate(BuildContext context, DateTime selected) async {
    final DateTime today = _today();
    final DateTime maximum = today.add(const Duration(days: 60));
    DateTime picked = selected.isBefore(today)
        ? today
        : selected.isAfter(maximum)
        ? maximum
        : selected;

    final DateTime? result = await showMcBottomSheet<DateTime>(
      context: context,
      maxHeight: 360,
      contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 200,
              child: MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(platformBrightness: context.mc.colors.brightness),
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: picked,
                  minimumDate: today,
                  maximumDate: maximum,
                  onDateTimeChanged: (value) {
                    picked = value;
                  },
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: McButton.secondary(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: Text(context.l10n.cancel),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: McButton.primary(
                    onPressed: () => Navigator.of(sheetContext).pop(picked),
                    child: Text(context.l10n.confirm),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );

    if (result != null) {
      notifier.selectDate(result);
    }
  }
}

class _FormFieldBlock extends StatelessWidget {
  const _FormFieldBlock({
    required this.label,
    required this.child,
    this.trailing,
  });

  final String label;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: context.mc.textMuted)),
              ?trailing,
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _MenuField extends StatelessWidget {
  const _MenuField({
    required this.value,
    required this.selectedValue,
    required this.items,
    required this.onSelected,
    this.enabled = true,
    this.loading = false,
  });

  final String value;
  final int selectedValue;
  final List<McPopoverMenuItem<int>> items;
  final ValueChanged<int> onSelected;
  final bool enabled;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    return McPopoverMenu<int>(
      items: items,
      selectedValue: selectedValue,
      enabled: enabled,
      matchTriggerWidth: true,
      offset: const Offset(0, 6),
      onSelected: onSelected,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: ShapeDecoration(
          color: colors.surfaceRaised,
          shape: McSmoothCorners.shape(
            McRadii.controlBorder,
            side: BorderSide(color: colors.borderStrong),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: enabled ? colors.foreground : colors.tertiaryLabel,
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (loading)
              const CupertinoActivityIndicator(radius: 8)
            else
              Icon(
                CupertinoIcons.chevron_down,
                size: 16,
                color: colors.secondaryLabel,
              ),
          ],
        ),
      ),
    );
  }
}

class _QuickPeriods extends StatelessWidget {
  const _QuickPeriods({required this.state, required this.notifier});

  final EmptyClassroomState state;
  final EmptyClassroomNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final List<ClassroomUnit> morning = _unitsOf('MORNING');
    final List<ClassroomUnit> noon = _unitsOf('NOON');
    final List<ClassroomUnit> afternoon = _unitsOf('AFTERNOON');
    final List<ClassroomUnit> evening = _unitsOf('EVENING');
    final List<ClassroomUnit> all = state.units;

    return Wrap(
      spacing: 2,
      children: [
        if (morning.isNotEmpty)
          _quick(context, l10n.emptyClassroomPeriodMorning, morning),
        if (noon.isNotEmpty)
          _quick(context, l10n.emptyClassroomPeriodNoon, noon),
        if (afternoon.isNotEmpty)
          _quick(context, l10n.emptyClassroomPeriodAfternoon, afternoon),
        if (evening.isNotEmpty)
          _quick(context, l10n.emptyClassroomPeriodEvening, evening),
        if (all.isNotEmpty) _quick(context, l10n.emptyClassroomPeriodAll, all),
      ],
    );
  }

  List<ClassroomUnit> _unitsOf(String dayPart) {
    return state.units.where((unit) => unit.dayPart == dayPart).toList();
  }

  Widget _quick(BuildContext context, String label, List<ClassroomUnit> units) {
    return McButton.ghost(
      onPressed: () => notifier.selectUnits(units.map((unit) => unit.value)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          color: context.mc.colors.primary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _UnitChip extends StatelessWidget {
  const _UnitChip({
    required this.unit,
    required this.selected,
    required this.onTap,
  });

  final ClassroomUnit unit;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    final String label = unit.number > 0
        ? context.l10n.periodUnit(unit.number)
        : unit.name;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label ${unit.time}',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: McMotion.standard,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: ShapeDecoration(
            color: selected ? colors.primarySoft : colors.surfaceRaised,
            shape: McSmoothCorners.shape(
              McRadii.controlBorder,
              side: BorderSide(
                color: selected ? colors.primary : colors.borderStrong,
              ),
            ),
          ),
          child: ExcludeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? colors.primary : colors.foreground,
                  ),
                ),
                Text(
                  unit.time,
                  style: context.mc.textMuted.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MinSeatsField extends StatefulWidget {
  const _MinSeatsField({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_MinSeatsField> createState() => _MinSeatsFieldState();
}

class _MinSeatsFieldState extends State<_MinSeatsField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(covariant _MinSeatsField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return McField.text(
      controller: _controller,
      placeholder: context.l10n.emptyClassroomMinSeatsHint,
      keyboardType: TextInputType.number,
      onChanged: widget.onChanged,
    );
  }
}

class _ResultsSection extends StatelessWidget {
  const _ResultsSection({required this.state, required this.notifier});

  final EmptyClassroomState state;
  final EmptyClassroomNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    if (state.isQuerying) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: LoadingStateView(
          title: l10n.emptyClassroomQuerying,
          compact: true,
          showCard: true,
        ),
      );
    }

    if (state.authExpired) {
      return McEmpty.retry(
        title: l10n.emptyClassroomSessionExpired,
        description: '',
        retryLabel: l10n.emptyClassroomGoLogin,
        onRetry: () async {
          final bool? loggedIn = await AppRouter.push<bool>(
            AppRoutes.login,
            extra: {'isOnlyLoginMember': false},
          );
          if (loggedIn == true) {
            await notifier.retryLoadFilters();
          }
        },
      );
    }

    if (state.errorMessage.isNotEmpty) {
      final String message = switch (state.errorMessage) {
        'period_required' => l10n.emptyClassroomSelectPeriodFirst,
        'invalid_min_seats' => l10n.emptyClassroomInvalidMinSeats,
        'network_error' => l10n.networkError,
        'load_failed' => l10n.emptyClassroomLoadFailed,
        final value => value,
      };
      return McEmpty.retry(
        title: message,
        description: '',
        retryLabel: l10n.retry,
        onRetry: state.filterError ? notifier.retryLoadFilters : notifier.retry,
      );
    }

    if (!state.hasQueried) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: McEmpty.placeholder(
          icon: CupertinoIcons.rectangle_grid_2x2,
          title: l10n.emptyClassroomInitialHint,
          description: l10n.emptyClassroomInitialHintDescription,
        ),
      );
    }

    if (state.results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: McEmpty.placeholder(
          icon: CupertinoIcons.search,
          title: l10n.emptyClassroomNoResult,
          description: l10n.emptyClassroomNoResultHint,
        ),
      );
    }

    final Map<String, List<FreeRoom>> grouped = <String, List<FreeRoom>>{};
    for (final room in state.results) {
      final String key = room.buildingName.isEmpty ? '—' : room.buildingName;
      grouped.putIfAbsent(key, () => <FreeRoom>[]).add(room);
    }
    for (final rooms in grouped.values) {
      rooms.sort((a, b) => a.name.compareTo(b.name));
    }
    final List<String> buildings = grouped.keys.toList()..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            l10n.emptyClassroomResultCount(state.results.length),
            style: context.mc.textMuted,
          ),
        ),
        for (final building in buildings) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
            child: Text(
              l10n.emptyClassroomBuildingCount(
                building,
                grouped[building]!.length,
              ),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.mc.foreground,
              ),
            ),
          ),
          McCard.grouped(
            child: Column(
              children: [
                for (final (index, room) in grouped[building]!.indexed) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: context.mc.colors.separator.withValues(alpha: 0.5),
                    ),
                  _RoomTile(room: room),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room});

  final FreeRoom room;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    return McListTile(
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: colors.primarySoft,
          shape: McSmoothCorners.shape(McRadii.controlBorder),
        ),
        child: Text(
          room.floor > 0 ? '${room.floor}F' : '—',
          style: TextStyle(
            color: colors.primary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: Text(room.name),
      subtitle: Text(
        l10n.emptyClassroomRoomSubtitle(
          room.floor,
          room.roomTypeName,
          room.seats,
        ),
      ),
      showChevron: false,
    );
  }
}

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}
