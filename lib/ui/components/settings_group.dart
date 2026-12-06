import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

class SettingsSectionTitle extends StatelessWidget {
  const SettingsSectionTitle({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Semantics(
          header: true,
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
              color: context.mc.secondaryLabel,
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return McCard.grouped(child: Column(children: children));
  }
}

/// 保留 McListTile 的布局，并为可操作的设置项提供水波反馈。
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    required this.title,
    super.key,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.contentPadding,
    this.showChevron = false,
    this.subtitleTextStyle,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? contentPadding;
  final bool showChevron;
  final TextStyle? subtitleTextStyle;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        splashFactory: InkRipple.splashFactory,
        child: McListTile(
          title: title,
          subtitle: subtitle,
          leading: leading,
          trailing: trailing,
          contentPadding: contentPadding,
          borderRadius: BorderRadius.zero,
          showChevron: showChevron,
          subtitleTextStyle: subtitleTextStyle,
        ),
      ),
    );
  }
}
