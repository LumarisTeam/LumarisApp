import 'dart:math' as math;

import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../loading_state_view.dart';

/// Shared presentation for campus services. Data and navigation stay in callers.
class CampusServiceTile extends StatelessWidget {
  const CampusServiceTile({
    super.key,
    required this.title,
    required this.icon,
    this.customIcon,
    required this.accentColor,
    required this.content,
    required this.onTap,
    this.isMetric = false,
    this.isLoading = false,
    this.contentColor,
  });

  final String title;
  final IconData icon;
  final Widget? customIcon;
  final Color accentColor;
  final String content;
  final VoidCallback onTap;
  final bool isMetric;
  final bool isLoading;
  final Color? contentColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    return Semantics(
      button: true,
      label: [title, content].join('，'),
      onTap: onTap,
      excludeSemantics: true,
      child: McCard.elevated(
        radius: McRadii.tile,
        padding: EdgeInsets.zero,
        onPressed: onTap,
        child: isLoading
            ? Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: LoadingStateView(
                    title: content,
                    subtitle: '',
                    compact: true,
                    padding: const EdgeInsets.all(12),
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxHeight < 120 ||
                      constraints.maxWidth > constraints.maxHeight * 1.65) {
                    if (constraints.maxWidth < 100) {
                      return Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: _badge(32),
                        ),
                      );
                    }
                    final diameter = (constraints.maxHeight * .54).clamp(
                      28.0,
                      46.0,
                    );
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          _badge(diameter),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: SizedBox(
                                width: math.max(
                                  1,
                                  constraints.maxWidth - diameter - 34,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colors.secondaryLabel,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text(
                                        content,
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: isMetric ? 20 : 15,
                                          fontWeight: FontWeight.w600,
                                          color: contentColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.hasBoundedHeight
                            ? math.max(0, constraints.maxHeight - 32)
                            : 0,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _badge(44),
                          Padding(
                            padding: EdgeInsets.zero,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: colors.secondaryLabel,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  content,
                                  style: TextStyle(
                                    fontSize: isMetric ? 24 : 18,
                                    height: isMetric ? 1.15 : 1.3,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: isMetric ? -0.5 : 0,
                                    color: contentColor ?? colors.label,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _badge(double diameter) => Container(
    width: diameter,
    height: diameter,
    decoration: BoxDecoration(
      color: accentColor.withValues(alpha: 0.12),
      shape: BoxShape.circle,
    ),
    child: customIcon == null
        ? Icon(icon, size: diameter * .6, color: accentColor)
        : Padding(
            padding: EdgeInsets.all(diameter * .2),
            child: IconTheme.merge(
              data: IconThemeData(color: accentColor),
              child: FittedBox(child: customIcon),
            ),
          ),
  );
}
