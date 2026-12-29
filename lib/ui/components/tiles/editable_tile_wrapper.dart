import 'dart:async';

import 'package:flutter/gestures.dart' show EagerGestureRecognizer;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/actions/app_action.dart';
import '../../../state/tile_edit_notifier.dart';

/// Wrapper for tiles that adds edit mode functionality
class EditableTileWrapper extends ConsumerStatefulWidget {
  final Widget child;
  final String tileId;
  final int index;
  final bool isDragging;
  final AppAction? action;
  final VoidCallback? onResizeStart;
  final ValueChanged<Offset>? onResize;
  final VoidCallback? onResizeEnd;
  final VoidCallback? onResizeCancel;

  const EditableTileWrapper({
    super.key,
    required this.child,
    required this.tileId,
    required this.index,
    this.isDragging = false,
    this.action,
    this.onResizeStart,
    this.onResize,
    this.onResizeEnd,
    this.onResizeCancel,
  });

  @override
  ConsumerState<EditableTileWrapper> createState() =>
      _EditableTileWrapperState();
}

class _EditableTileWrapperState extends ConsumerState<EditableTileWrapper>
    with SingleTickerProviderStateMixin {
  late AnimationController _jiggleController;
  late Animation<double> _jiggleAnimation;
  Timer? _jiggleDelayTimer;

  int? _resizePointer;
  Offset _resizeStart = Offset.zero;

  void _beginResize(PointerDownEvent event) {
    if (_resizePointer != null) return;
    _resizePointer = event.pointer;
    _resizeStart = event.position;
    widget.onResizeStart?.call();
  }

  void _moveResize(PointerMoveEvent event) {
    if (event.pointer != _resizePointer) return;
    widget.onResize?.call(event.position - _resizeStart);
  }

  void _endResize(PointerEvent event) {
    if (event.pointer != _resizePointer) return;
    _resizePointer = null;
    if (event is PointerCancelEvent) {
      widget.onResizeCancel?.call();
    } else {
      widget.onResizeEnd?.call();
    }
  }

  @override
  void initState() {
    super.initState();

    _jiggleController = AnimationController(
      duration: const Duration(milliseconds: 250),
      vsync: this,
    );
    // Slight rotation back and forth
    _jiggleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.015), weight: 25),
      TweenSequenceItem(tween: Tween(begin: 0.015, end: -0.015), weight: 50),
      TweenSequenceItem(tween: Tween(begin: -0.015, end: 0.0), weight: 25),
    ]).animate(_jiggleController);
  }

  @override
  void dispose() {
    _jiggleDelayTimer?.cancel();
    _jiggleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tileEditState = ref.watch(tileEditControllerProvider);
    final controller = ref.read(tileEditControllerProvider.notifier);
    final isEditMode = tileEditState.isEditMode;
    final reduceMotion = McMotion.reduceMotionOf(context);
    final shouldJiggle = isEditMode && !reduceMotion && !widget.isDragging;

    if (shouldJiggle) {
      if (!_jiggleController.isAnimating &&
          !(_jiggleDelayTimer?.isActive ?? false)) {
        // Create a slightly random offset so they don't all jiggle exactly identical
        final delay = Duration(milliseconds: widget.index * 50);
        void startJiggle() {
          if (mounted && ref.read(tileEditControllerProvider).isEditMode) {
            _jiggleController.repeat();
          }
        }

        if (delay == Duration.zero) {
          startJiggle();
        } else {
          _jiggleDelayTimer = Timer(delay, startJiggle);
        }
      }
    } else {
      _jiggleDelayTimer?.cancel();
      _jiggleDelayTimer = null;
      _jiggleController.stop();
      _jiggleController.reset();
    }

    final colors = context.mc.colors;
    final content = Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        McSmoothCorners.clip(
          borderRadius: McRadii.tileBorder,
          child: widget.child,
        ),
        if (isEditMode && !widget.isDragging) ...[
          Positioned.fill(
            child: AbsorbPointer(
              child: Container(
                color: Colors.transparent,
                alignment: Alignment.topRight,
                padding: const EdgeInsets.all(McSpacing.xs),
                child: reduceMotion
                    ? Container(
                        padding: const EdgeInsets.all(McSpacing.xxs),
                        decoration: BoxDecoration(
                          color: colors.secondaryLabel.withValues(alpha: 0.9),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          CupertinoIcons.line_horizontal_3,
                          color: colors.onAccent,
                          size: 16,
                        ),
                      )
                    : null,
              ),
            ),
          ),
          Positioned(top: 0, left: 0, child: _buildHideButton(controller)),
          if (widget.action case final action?)
            Positioned(
              right: 0,
              bottom: 0,
              child: RawGestureDetector(
                key: ValueKey('resize:${action.id}'),
                behavior: HitTestBehavior.opaque,
                gestures: {
                  EagerGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        EagerGestureRecognizer
                      >(EagerGestureRecognizer.new, (recognizer) {}),
                },
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _beginResize,
                  onPointerMove: _moveResize,
                  onPointerUp: _endResize,
                  onPointerCancel: _endResize,
                  child: SizedBox.square(
                    dimension: 44,
                    child: Align(
                      alignment: const Alignment(1.4, 1.4),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.primary,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Icon(
                            CupertinoIcons.resize,
                            color: colors.onAccent,
                            size: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    );

    if (widget.isDragging) {
      // Keep the overlay transparent outside the tile's smooth silhouette.
      // A held tile stays steady and hides edit controls beneath the finger.
      return IgnorePointer(
        child: Material(
          type: MaterialType.transparency,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: content,
            builder: (context, progress, child) => Transform.scale(
              scale: reduceMotion ? 1 : 1 + 0.035 * progress,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: McSmoothCorners.shape(McRadii.tileBorder),
                  shadows: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12 * progress),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06 * progress),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: child,
              ),
            ),
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _jiggleAnimation,
        child: content,
        builder: (context, child) => Transform.rotate(
          angle: shouldJiggle ? _jiggleAnimation.value : 0,
          child: child,
        ),
      ),
    );
  }

  Widget _buildHideButton(TileEditNotifier controller) {
    final colors = context.mc.colors;

    return GestureDetector(
      onTap: () async {
        try {
          await controller.toggleVisibility(widget.tileId);
        } catch (e) {
          // Ignore error, or log it if needed
        }
      },
      child: Container(
        padding: const EdgeInsets.all(McSpacing.xxs),
        decoration: BoxDecoration(
          color: colors.secondaryLabel.withValues(alpha: 0.9),
          shape: BoxShape.circle,
        ),
        child: Icon(
          CupertinoIcons.minus, // Simple minus
          color: colors.onAccent,
          size: 16,
        ),
      ),
    );
  }
}
