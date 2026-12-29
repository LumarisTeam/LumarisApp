import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode, CupertinoIcons;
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
import '../../components/mc_date_strip.dart';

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

    return McPageScaffold.builder(
      title: l10n.emptyClassroomTitle,
      bodyBuilder: (context, mediaPadding) => const EmptyClassroomContent(),
    );
  }
}

class EmptyClassroomContent extends ConsumerWidget {
  const EmptyClassroomContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(emptyClassroomStoreProvider);
    final notifier = ref.read(emptyClassroomStoreProvider.notifier);
    final insets = MediaQuery.paddingOf(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        insets.left + 16,
        insets.top + 8,
        insets.right + 16,
        insets.bottom + 32,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _FilterCard(state: state, notifier: notifier),
              const SizedBox(height: McSpacing.xl),
              _ResultsSection(state: state, notifier: notifier),
            ],
          ),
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
    return McPageScaffold(
      navigationBarStyle: McNavigationBarStyle.compact,
      title: context.l10n.emptyClassroomTitle,
      slivers: [
        McSliverCenter(
          child: Padding(
            padding: const EdgeInsets.all(McSpacing.lg),
            child: McEmpty.placeholder(
              icon: icon,
              title: title,
              description: description,
            ),
          ),
        ),
      ],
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

    final List<McPopoverMenuItem<int>> buildingItems = [
      McPopoverMenuItem<int>(value: 0, label: l10n.emptyClassroomAny),
      for (final building in state.buildings)
        McPopoverMenuItem<int>(value: building.id, label: building.name),
    ];

    final List<McPopoverMenuItem<int>> roomTypeItems = [
      McPopoverMenuItem<int>(value: 0, label: l10n.emptyClassroomAny),
      for (final type in state.roomTypes)
        McPopoverMenuItem<int>(value: type.id, label: type.name),
    ];
    final String roomTypeName = state.selectedRoomTypeId == 0
        ? l10n.emptyClassroomAny
        : state.roomTypes
                  .where((type) => type.id == state.selectedRoomTypeId)
                  .map((type) => type.name)
                  .firstOrNull ??
              '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        McSection(
          children: [
            McMenuTile<int>(
              title: Text(l10n.emptyClassroomCampus),
              selectedValue: state.campusId,
              items: campusItems,
              enabled: !state.isLoadingFilters && campusItems.isNotEmpty,
              loading: state.isLoadingFilters,
              onSelected: notifier.selectCampus,
            ),
            McMenuTile<int>(
              title: Text(l10n.emptyClassroomBuilding),
              selectedValue: state.selectedBuildingId,
              items: buildingItems,
              enabled: !state.isLoadingFilters && state.buildings.isNotEmpty,
              onSelected: notifier.selectBuilding,
            ),
            Column(
              children: [
                McButton.ghost(
                  padding: EdgeInsets.zero,
                  onPressed: () => _pickDate(context, selected),
                  child: _FieldRow(
                    label: l10n.emptyClassroomDate,
                    value: selectedLabel,
                    icon: CupertinoIcons.calendar,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    McSpacing.sm,
                    0,
                    McSpacing.sm,
                    10,
                  ),
                  child: McDateStrip(
                    dates: dates,
                    selectedDate: selected,
                    onSelected: (index) => notifier.selectDate(dates[index]),
                  ),
                ),
              ],
            ),
            _Disclosure(
              label: l10n.emptyClassroomPeriod,
              value: _periodLabel(context),
              preview: _QuickPeriods(state: state, notifier: notifier),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  McSpacing.md,
                  McSpacing.xxs,
                  McSpacing.md,
                  McSpacing.sm,
                ),
                child: Wrap(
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
              ),
            ),
            _Disclosure(
              label: l10n.emptyClassroomMoreFilters,
              value: [
                if (state.minSeats.isNotEmpty) '≥ ${state.minSeats}',
                if (state.selectedRoomTypeId != 0) roomTypeName,
              ].join(' '),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: McSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.emptyClassroomMinSeats,
                            style: McTextStyles.navTitle(context),
                          ),
                        ),
                        Expanded(
                          child: _MinSeatsField(
                            value: state.minSeats,
                            onChanged: notifier.setMinSeats,
                          ),
                        ),
                      ],
                    ),
                  ),
                  McMenuTile<int>(
                    title: Text(l10n.emptyClassroomRoomType),
                    selectedValue: state.selectedRoomTypeId,
                    items: roomTypeItems,
                    enabled:
                        !state.isLoadingFilters && state.roomTypes.isNotEmpty,
                    onSelected: notifier.selectRoomType,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: McSpacing.md),
        McButton.primary(
          expand: true,
          onPressed: state.isLoadingFilters || state.filterError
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
          loading: state.isQuerying,
          child: Text(
            state.isQuerying
                ? l10n.emptyClassroomQuerying
                : l10n.emptyClassroomQuery,
          ),
        ),
      ],
    );
  }

  String _periodLabel(BuildContext context) {
    final l10n = context.l10n;
    final selected = state.units
        .where((unit) => state.selectedUnits.contains(unit.value))
        .toList();
    if (selected.isEmpty) return '—';
    if (selected.length == state.units.length) {
      return l10n.emptyClassroomPeriodAll;
    }
    final part = selected.first.dayPart;
    if (selected.every((unit) => unit.dayPart == part) &&
        state.units.where((unit) => unit.dayPart == part).length ==
            selected.length) {
      final label = _dayParts(context)[part];
      if (label != null) return label;
    }
    return selected
        .map((unit) => unit.number > 0 ? unit.value : unit.name)
        .join(' ');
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
      contentPadding: const EdgeInsets.fromLTRB(
        McSpacing.md,
        0,
        McSpacing.md,
        McSpacing.md,
      ),
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 200,
              child: MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(platformBrightness: context.mc.colors.brightness),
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
                    expand: true,
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: Text(context.l10n.cancel),
                  ),
                ),
                const SizedBox(width: McSpacing.sm),
                Expanded(
                  child: McButton.primary(
                    expand: true,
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

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label;
  final String value;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(
        horizontal: McSpacing.md,
        vertical: McSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            flex: value.isEmpty ? 1 : 2,
            child: Text(
              label,
              // 可展开的行外层是 CupertinoButton，默认会加粗。
              style: McTextStyles.navTitle(context).copyWith(
                fontWeight: FontWeight.w400,
                color: context.mc.foreground,
              ),
            ),
          ),
          if (value.isNotEmpty)
            Expanded(
              flex: 3,
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: McTextStyles.navTitle(context).copyWith(
                  fontWeight: FontWeight.w400,
                  color: context.mc.secondaryLabel,
                ),
              ),
            ),
          const SizedBox(width: McSpacing.xs),
          Icon(icon, size: 16, color: context.mc.tertiaryLabel),
        ],
      ),
    );
  }
}

class _Disclosure extends StatefulWidget {
  const _Disclosure({
    required this.label,
    required this.value,
    required this.child,
    this.preview,
  });
  final String label;
  final String value;
  final Widget child;
  final Widget? preview;
  @override
  State<_Disclosure> createState() => _DisclosureState();
}

class _DisclosureState extends State<_Disclosure> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Semantics(
        expanded: expanded,
        child: McButton.ghost(
          padding: EdgeInsets.zero,
          onPressed: () => setState(() => expanded = !expanded),
          child: _FieldRow(
            label: widget.label,
            value: widget.value,
            icon: expanded
                ? CupertinoIcons.chevron_up
                : CupertinoIcons.chevron_down,
          ),
        ),
      ),
      if (widget.preview case final preview?)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            McSpacing.md,
            0,
            McSpacing.md,
            McSpacing.sm,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: preview,
          ),
        ),
      AnimatedSize(
        alignment: Alignment.topCenter,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : McMotion.standard,
        curve: Curves.easeOut,
        child: expanded ? widget.child : const SizedBox(width: double.infinity),
      ),
    ],
  );
}

Map<String, String> _dayParts(BuildContext context) => {
  'MORNING': context.l10n.emptyClassroomPeriodMorning,
  'NOON': context.l10n.emptyClassroomPeriodNoon,
  'AFTERNOON': context.l10n.emptyClassroomPeriodAfternoon,
  'EVENING': context.l10n.emptyClassroomPeriodEvening,
};

class _QuickPeriods extends StatelessWidget {
  const _QuickPeriods({required this.state, required this.notifier});

  final EmptyClassroomState state;
  final EmptyClassroomNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in _dayParts(context).entries)
          if (state.units.any((unit) => unit.dayPart == entry.key))
            _quick(
              context,
              entry.value,
              state.units.where((unit) => unit.dayPart == entry.key).toList(),
            ),
        if (state.units.isNotEmpty)
          _quick(context, l10n.emptyClassroomPeriodAll, state.units),
      ],
    );
  }

  Widget _quick(BuildContext context, String label, List<ClassroomUnit> units) {
    return McButton.secondary(
      size: McButtonSize.small,
      onPressed: () => notifier.selectUnits(units.map((unit) => unit.value)),
      child: Text(label),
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
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : McMotion.standard,
          padding: const EdgeInsets.symmetric(
            horizontal: McSpacing.sm,
            vertical: McSpacing.xs,
          ),
          decoration: ShapeDecoration(
            color: selected ? colors.primarySoft : colors.surfaceRaised,
            shape: McSmoothCorners.shape(
              McRadii.controlBorder,
              side: BorderSide(
                color: selected ? colors.primary : Colors.transparent,
              ),
            ),
          ),
          child: ExcludeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: McTextStyles.footnote(context).copyWith(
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
      placeholder: context.l10n.emptyClassroomAny,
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

    if (state.isQuerying) return const SizedBox.shrink();

    if (state.authExpired) {
      return McEmpty.retry(
        title: l10n.emptyClassroomSessionExpired,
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
        retryLabel: l10n.retry,
        onRetry: state.filterError ? notifier.retryLoadFilters : notifier.retry,
      );
    }

    if (!state.hasQueried) return const SizedBox.shrink();

    if (state.results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: McSpacing.xl),
        child: McEmpty.placeholder(
          icon: CupertinoIcons.search,
          title: l10n.emptyClassroomNoResult,
        ),
      );
    }

    return _BuildingResults(
      key: ObjectKey(state.results),
      rooms: state.results,
    );
  }
}

class _BuildingResults extends StatefulWidget {
  const _BuildingResults({super.key, required this.rooms});
  final List<FreeRoom> rooms;
  @override
  State<_BuildingResults> createState() => _BuildingResultsState();
}

class _BuildingResultsState extends State<_BuildingResults> {
  static const int pageSize = 5;
  final Map<String, List<FreeRoom>> grouped = {};
  late final List<String> buildings;
  String? expanded;
  int page = 0;

  @override
  void initState() {
    super.initState();
    for (final room in widget.rooms) {
      final key = room.buildingName.isEmpty ? '—' : room.buildingName;
      grouped.putIfAbsent(key, () => []).add(room);
    }
    for (final rooms in grouped.values) {
      rooms.sort((a, b) => a.name.compareTo(b.name));
    }
    buildings = grouped.keys.toList()..sort();
    expanded = buildings.first;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return McSection(
      header: buildings.length > 1
          ? Text(l10n.emptyClassroomResultCount(widget.rooms.length))
          : null,
      children: [
        for (final building in buildings) ...[
          Column(
            children: [
              Semantics(
                expanded: expanded == building,
                child: McButton.ghost(
                  padding: EdgeInsets.zero,
                  onPressed: () => setState(() {
                    expanded = expanded == building ? null : building;
                    page = 0;
                  }),
                  child: _FieldRow(
                    label: l10n.emptyClassroomBuildingCount(
                      building,
                      grouped[building]!.length,
                    ),
                    value: '',
                    icon: expanded == building
                        ? CupertinoIcons.chevron_up
                        : CupertinoIcons.chevron_down,
                  ),
                ),
              ),
              if (expanded == building) _pager(context, grouped[building]!),
            ],
          ),
          if (expanded == building)
            for (final room
                in grouped[building]!.skip(page * pageSize).take(pageSize))
              _room(context, room),
        ],
      ],
    );
  }

  Widget _pager(BuildContext context, List<FreeRoom> rooms) {
    final pages = (rooms.length / pageSize).ceil();
    if (pages <= 1) return const SizedBox.shrink();
    final labels = MaterialLocalizations.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: labels.previousPageTooltip,
          onPressed: page > 0 ? () => setState(() => page--) : null,
          icon: const Icon(CupertinoIcons.chevron_left, size: 18),
        ),
        Text('${page + 1} / $pages', style: context.mc.textMuted),
        IconButton(
          tooltip: labels.nextPageTooltip,
          onPressed: page + 1 < pages ? () => setState(() => page++) : null,
          icon: const Icon(CupertinoIcons.chevron_right, size: 18),
        ),
      ],
    );
  }

  Widget _room(BuildContext context, FreeRoom room) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: McSpacing.md,
        vertical: McSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              room.name,
              style: McTextStyles.navTitle(
                context,
              ).copyWith(color: context.mc.colors.primary),
            ),
          ),
          const SizedBox(width: McSpacing.xs),
          Expanded(
            flex: 3,
            child: Text(
              context.l10n.emptyClassroomRoomSubtitle(
                room.floor,
                room.roomTypeName,
                room.seats,
              ),
              textAlign: TextAlign.end,
              style: context.mc.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}
