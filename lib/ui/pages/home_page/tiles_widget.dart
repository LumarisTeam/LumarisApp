import 'package:flutter/services.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoActionSheet,
        CupertinoActionSheetAction,
        showCupertinoModalPopup;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../core/utils/platform_utils.dart';
import '../../../features/actions/action_executor.dart';
import '../../../features/actions/action_settings.dart';
import '../../../features/actions/app_action.dart';
import '../../../routes/router.dart';
import '../../../state/schedule_store.dart';
import '../../../state/tile_edit_notifier.dart';
import '../../components/tiles/bus_tile.dart';
import '../../components/tiles/editable_tile_wrapper.dart';
import '../../components/tiles/electricity_tile.dart';
import '../../components/tiles/payment_tile.dart';
import '../../components/tiles/tile_edit_controls.dart';
import '../setting_page/action_page.dart';

class TilesWidget extends ConsumerStatefulWidget {
  const TilesWidget({super.key});

  @override
  ConsumerState<TilesWidget> createState() => _TilesWidgetState();
}

class _TilesWidgetState extends ConsumerState<TilesWidget>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  late final TileEditNotifier _tileEditController;
  String? _resizing;
  ActionSize? _preview;

  void _resize(AppAction action, Offset delta, double width) {
    if (_resizing != null && _resizing != action.id) return;
    final initial = ref.read(actionSettingsProvider).size(action);
    final columns = _columns(width);
    final step = (width + _gap(width)) / columns;
    final target = nearestActionSize(
      action.sizes,
      initial,
      delta / step,
      columns,
    );
    if (target == _preview) return;
    if (_preview != null) HapticFeedback.selectionClick();
    setState(() {
      _resizing = action.id;
      _preview = target;
    });
  }

  Future<void> _finishResize(AppAction action, {bool cancel = false}) async {
    _tileEditController.endResize();
    if (_resizing != action.id) return;
    final target = _preview;
    setState(() {
      _preview = null;
      _resizing = null;
    });
    if (cancel || target == null) return;
    final current = ref.read(actionSettingsProvider);
    if (target == current.size(action)) return;
    try {
      await ref
          .read(actionSettingsProvider.notifier)
          .save(current.changed('size:${action.id}', target.name));
    } catch (_) {
      if (mounted) {
        McFeedback.showMessage(context, message: context.l10n.saveFailedRetry);
      }
    }
  }

  Future<void> _showActions(AppAction action) async {
    final text = context.l10n;
    final brightness = context.mc.colors.brightness;
    final desktop = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (popup) => MediaQuery(
        data: MediaQuery.of(popup).copyWith(platformBrightness: brightness),
        child: CupertinoActionSheet(
          title: Text(action.title(text)),
          actions: [
            if (PlatformUtils.isAndroid)
              CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(popup, true),
                child: Text(text.addToDesktop),
              ),
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(popup, false),
              child: Text(text.shortcuts),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(popup),
            child: Text(text.cancel),
          ),
        ),
      ),
    );
    if (!mounted || desktop == null) return;
    if (desktop) {
      await pinAction(context, action);
    } else {
      await AppRouter.push(
        '${AppRoutes.actions}?section=detail&id=${action.id}',
      );
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _tileEditController = ref.read(tileEditControllerProvider.notifier);
    // Listen to app lifecycle changes
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _tileEditController.forceExitEditMode();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // Handle app going to background
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (ref.read(tileEditControllerProvider).isEditMode) {
        // Save changes when app goes to background
        _tileEditController.forceExitEditMode();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin
    final edit = ref.watch(tileEditControllerProvider);
    ref.listen(tileEditControllerProvider.select((state) => state.isEditMode), (
      _,
      editing,
    ) {
      if (!editing) {
        _resizing = null;
        _preview = null;
      }
    });
    final settings = ref.watch(actionSettingsProvider);
    final registry = {
      for (final action in ref.watch(actionsProvider).values)
        action.tileId: action,
    };
    final all = edit.config.getVisibleTiles();
    final visible = all
        .map((tile) => registry[tile.id])
        .whereType<AppAction>()
        .toList();
    final sizes = [
      for (final action in visible)
        if (edit.isEditMode && action.id == _resizing)
          _preview!
        else
          settings.size(action),
    ];
    return Column(
      children: [
        const TileEditControls(),
        if (edit.isEditMode) const AvailableTilesList(),
        if (visible.isEmpty)
          const EmptyTilesMessage()
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final gaps = <(Rect, int)>[];
                final rects = packActions(
                  sizes,
                  constraints.maxWidth,
                  gaps: edit.isEditMode ? gaps : null,
                );
                return SizedBox(
                  width: constraints.maxWidth,
                  height: rects
                      .map((rect) => rect.bottom)
                      .reduce(
                        (first, second) => first > second ? first : second,
                      ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final (gap, before) in gaps)
                        Positioned.fromRect(
                          rect: gap,
                          child: DragTarget<String>(
                            onAcceptWithDetails: (details) {
                              final from = all.indexWhere(
                                (tile) => tile.id == details.data,
                              );
                              if (from < 0) return;
                              final insertion = before == visible.length
                                  ? all.length
                                  : all.indexWhere(
                                      (tile) =>
                                          tile.id == visible[before].tileId,
                                    );
                              final to = from < insertion
                                  ? insertion - 1
                                  : insertion;
                              if (from != to) {
                                _tileEditController.reorderTile(
                                  details.data,
                                  from,
                                  to,
                                );
                              }
                            },
                            builder: (context, candidates, rejected) =>
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: context.mc.colors.primary.withValues(
                                      alpha: candidates.isEmpty ? 0 : .12,
                                    ),
                                    borderRadius: McRadii.tileBorder,
                                  ),
                                ),
                          ),
                        ),
                      for (final (index, action) in visible.indexed)
                        AnimatedPositioned.fromRect(
                          duration: McMotion.reduceMotionOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 155),
                          curve: Curves.easeOutCubic,
                          key: ValueKey(action.id),
                          rect: rects[index],
                          child: edit.isEditMode
                              ? DragTarget<String>(
                                  onWillAcceptWithDetails: (details) =>
                                      details.data != action.tileId,
                                  onAcceptWithDetails: (details) {
                                    final from = all.indexWhere(
                                      (tile) => tile.id == details.data,
                                    );
                                    final to = all.indexWhere(
                                      (tile) => tile.id == action.tileId,
                                    );
                                    if (from >= 0 && to >= 0) {
                                      _tileEditController.reorderTile(
                                        details.data,
                                        from,
                                        to,
                                      );
                                    }
                                  },
                                  builder: (context, candidates, rejected) =>
                                      Opacity(
                                        opacity: candidates.isEmpty ? 1 : 0.6,
                                        child: LongPressDraggable<String>(
                                          data: action.tileId,
                                          feedback: SizedBox.fromSize(
                                            size: rects[index].size,
                                            child: EditableTileWrapper(
                                              tileId: action.tileId,
                                              index: index,
                                              isDragging: true,
                                              child: _ActionCard(
                                                action,
                                                sizes[index],
                                              ),
                                            ),
                                          ),
                                          childWhenDragging:
                                              const SizedBox.shrink(),
                                          child: EditableTileWrapper(
                                            tileId: action.tileId,
                                            index: index,
                                            action: action,
                                            onResizeStart:
                                                _tileEditController.beginResize,
                                            onResize: (delta) => _resize(
                                              action,
                                              delta,
                                              constraints.maxWidth,
                                            ),
                                            onResizeEnd: () =>
                                                _finishResize(action),
                                            onResizeCancel: () => _finishResize(
                                              action,
                                              cancel: true,
                                            ),
                                            child: _ActionCard(
                                              action,
                                              sizes[index],
                                            ),
                                          ),
                                        ),
                                      ),
                                )
                              : McAnimatedCard(
                                  delay: Duration(
                                    milliseconds: 80 * index.clamp(0, 5),
                                  ),
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onLongPress: () => _showActions(action),
                                    child: _ActionCard(action, sizes[index]),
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
    );
  }
}

int _columns(double width) => width >= 568
    ? 6
    : width < 260
    ? 2
    : 4;
double _gap(double width) => width < 260 ? 8.0 : 16.0;

ActionSize nearestActionSize(
  List<ActionSize> sizes,
  ActionSize initial,
  Offset delta,
  int columns,
) {
  final target =
      Offset(
        initial.columns.clamp(1, columns).toDouble(),
        initial.rows.toDouble(),
      ) +
      delta;
  double distance(ActionSize size) =>
      (target -
              Offset(
                size.columns.clamp(1, columns).toDouble(),
                size.rows.toDouble(),
              ))
          .distanceSquared;
  var best = initial;
  for (final size in sizes) {
    if (distance(size) < distance(best)) best = size;
  }
  return best;
}

List<Rect> packActions(
  List<ActionSize> sizes,
  double width, {
  List<(Rect, int)>? gaps,
}) {
  final columns = _columns(width);
  final gap = _gap(width);
  final step = (width + gap) / columns;
  final used = <int>{};
  final result = <Rect>[];
  int cursor = 0;
  void skipCell() {
    if (gaps != null && !used.contains(cursor)) {
      final cell = Rect.fromLTWH(
        cursor % columns * step,
        cursor ~/ columns * step,
        step,
        step,
      );
      gaps.add((cell, result.length));
    }
    cursor++;
  }

  for (final size in sizes) {
    final span = size.columns.clamp(1, columns);
    while (cursor % columns + span > columns ||
        List.generate(span, (offset) => cursor + offset).any(used.contains)) {
      skipCell();
    }
    result.add(
      Rect.fromLTWH(
        cursor % columns * step,
        cursor ~/ columns * step,
        span * step - gap,
        size.rows * step - gap,
      ),
    );
    for (int row = 0; row < size.rows; row++) {
      for (int offset = 0; offset < span; offset++) {
        used.add(cursor + row * columns + offset);
      }
    }
    cursor += span;
  }
  if (gaps != null && used.isNotEmpty) {
    final end =
        (used.reduce((first, second) => first > second ? first : second) ~/
                columns +
            1) *
        columns;
    while (cursor < end) {
      skipCell();
    }
  }
  return result;
}

class _ActionCard extends ConsumerWidget {
  const _ActionCard(this.action, this.size);
  final AppAction action;
  final ActionSize size;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(actionSettingsProvider);
    if (size != ActionSize.small) {
      final customIcon = settings.iconChoice(action) == null
          ? null
          : settings.iconWidget(action, size: 28);
      switch (action.id) {
        case 'payment':
          return PaymentTile(customIcon: customIcon);
        case 'electricity':
          return ElectricityTile(customIcon: customIcon);
        case 'bus':
          return BusTile(customIcon: customIcon);
      }
    }
    final text = context.l10n;
    String title = action.title(text);
    final shortTitle = action.shortTitle?.call(text);
    final labelWidth = size == ActionSize.row ? 102.0 : size.columns * 62.0;
    const labelStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w500);
    if (shortTitle != null &&
        shortTitle.characters.length < title.characters.length) {
      if ((size == ActionSize.small || size == ActionSize.square) &&
          title.characters.length > 4) {
        title = shortTitle;
      } else {
        final painter = TextPainter(
          text: TextSpan(
            text: title,
            style: DefaultTextStyle.of(context).style.merge(labelStyle),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: size.rows,
        )..layout(maxWidth: labelWidth);
        if (painter.didExceedMaxLines) title = shortTitle;
        painter.dispose();
      }
    }
    if (size == ActionSize.wide && action.id == 'schedule') {
      ref.watch(scheduleStoreProvider);
      final courses = ref
          .read(scheduleStoreProvider.notifier)
          .getHomeCourses(showTomorrow: false)
          .courses;
      title =
          '${text.todayScheduleLabel} · ${courses.isEmpty ? text.noCourseToday : courses.map((course) => course.courseName).join(' · ')}';
    }
    return McCard.elevated(
      radius: McRadii.tile,
      padding: const EdgeInsets.all(6),
      onPressed: () async {
        final result = await ref
            .read(actionExecutorProvider)
            .run(action.id, ActionSource.home);
        if (context.mounted &&
            result != ActionResult.opened &&
            result != ActionResult.browser &&
            result != ActionResult.cancelled) {
          McFeedback.showMessage(context, message: text.loadFailed);
        }
      },
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Flex(
            direction: size == ActionSize.row ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            children: [
              settings.iconWidget(
                action,
                color: context.mc.colors.primary,
                size: size == ActionSize.small ? 27 : 30,
              ),
              SizedBox(height: 5, width: size == ActionSize.row ? 8 : 0),
              SizedBox(
                width: labelWidth,
                child: Text(
                  title,
                  semanticsLabel: shortTitle == title
                      ? action.title(text)
                      : null,
                  textAlign: TextAlign.center,
                  maxLines: size.rows,
                  overflow: TextOverflow.ellipsis,
                  style: labelStyle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
