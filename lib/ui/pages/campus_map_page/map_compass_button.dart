import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Normalizes a map rotation, in degrees, into the interval `(-180, 180]`.
///
/// flutter_map reports the rotation of the camera, which can be any multiple of
/// a full turn after repeated gestures. Normalizing it keeps the compass needle
/// and the "is the map facing north" check stable.
double normalizeMapRotation(double degrees) {
  if (!degrees.isFinite) return 0;
  final normalized = (degrees + 180) % 360 - 180;
  return normalized == -180 ? 180 : normalized;
}

/// Smallest signed rotation, in degrees, that turns [from] back to north (0°).
///
/// The value always lies in `(-180, 180]`, so the map never spins the long way
/// round when the user asks for north.
double shortestRotationToNorth(double from) => -normalizeMapRotation(from);

/// A compass control that shows where north currently is and restores north-up
/// when pressed.
///
/// The needle follows the map rotation: positive [rotation] values rotate the
/// map clockwise, so the needle (which points at true north) follows the same
/// direction.
class MapCompassButton extends StatelessWidget {
  const MapCompassButton({
    super.key,
    required this.rotation,
    required this.onResetNorth,
    required this.tooltip,
    this.size = 44,
  });

  /// Current map rotation in degrees, where `0` means north is up.
  final double rotation;

  /// Called when the user asks to align the map back to north.
  final VoidCallback onResetNorth;

  /// Tooltip/semantics label, usually "reset to north".
  final String tooltip;

  /// Width and height of the control. Matches the other map controls.
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    final normalized = normalizeMapRotation(rotation);
    final isNorthUp = normalized.abs() < 0.5;

    return MapGlassPanel(
      radius: 22,
      child: SizedBox.square(
        dimension: size,
        child: McAnimatedButton(
          key: const ValueKey('map-compass-button'),
          onTap: onResetNorth,
          scaleOnPress: 0.92,
          child: Tooltip(
            message: tooltip,
            child: Center(
              child: Transform.rotate(
                angle: normalized * math.pi / 180,
                child: Icon(
                  CupertinoIcons.location_north_fill,
                  size: 22,
                  color: isNorthUp ? colors.secondaryLabel : colors.primary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 地图悬浮控件共用的玻璃底：液态玻璃，或不支持时的毛玻璃。
class MapGlassPanel extends StatelessWidget {
  const MapGlassPanel({
    super.key,
    required this.radius,
    required this.child,
    this.blurSigma = 10,
    this.density = McGlassDensity.regular,
  });

  final double radius;
  final double blurSigma;
  final McGlassDensity density;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    return McGlass(
      radius: radius,
      blurSigma: blurSigma,
      density: density,
      // cardOverlay 在深色下是浅色叠加层，不能当玻璃底色。
      color: McGlassTheme.isLiquid(context) ? colors.card : colors.cardOverlay,
      side: BorderSide(
        color: colors.separator.withValues(alpha: 0.2),
        width: 0.5,
      ),
      child: child,
    );
  }
}
