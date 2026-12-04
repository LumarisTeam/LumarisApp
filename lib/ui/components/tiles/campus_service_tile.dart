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
    required this.accentColor,
    required this.content,
    required this.onTap,
    this.isMetric = false,
    this.isLoading = false,
    this.contentColor,
  });

  final String title;
  final IconData icon;
  final Color accentColor;
  final String content;
  final VoidCallback onTap;
  final bool isMetric;
  final bool isLoading;
  final Color? contentColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.mc.colors;
    final BorderRadius radius = McRadii.tileBorder;
    return Semantics(
      button: true,
      label: [title, content].join('，'),
      onTap: onTap,
      excludeSemantics: true,
      child: McCard.elevated(
        radius: McRadii.tile,
        padding: EdgeInsets.zero,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            customBorder: McSmoothCorners.shape(radius),
            child: isLoading
                ? Center(
                    child: LoadingStateView(
                      title: content,
                      subtitle: '',
                      compact: true,
                      padding: const EdgeInsets.all(16),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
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
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(icon, size: 24, color: accentColor),
                              ),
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
        ),
      ),
    );
  }
}
