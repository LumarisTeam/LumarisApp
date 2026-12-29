import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/state/settings_store.dart';

// 添加字体设置组件
class FontFamilySetting extends ConsumerWidget {
  const FontFamilySetting({super.key});

  static const List<String> _fontOptions = [
    '',
    'Arial',
    'Roboto',
    'San Francisco',
    'Segoe UI',
    '微软雅黑',
    'Microsoft YaHei',
    'PingFang SC',
    'Helvetica Neue',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsStoreProvider);
    final settingsStore = ref.read(settingsStoreProvider.notifier);
    final colors = context.mc.colors;
    final l10n = context.l10n;

    return McListTile(
      leading: Icon(CupertinoIcons.textformat, size: 20, color: colors.primary),
      title: Text(l10n.fontSetting),
      subtitle: Text(l10n.fontSettingSubtitle),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _fontOptions.contains(settings.fontFamily)
                ? settings.fontFamily.isEmpty
                      ? l10n.systemDefault
                      : settings.fontFamily
                : l10n.customFont,
          ),
          const SizedBox(width: 6),
          Icon(
            CupertinoIcons.chevron_right,
            size: 18,
            color: colors.tertiaryLabel,
          ),
        ],
      ),
      onTap: () => _showFontPicker(
        context: context,
        currentFamily: settings.fontFamily,
        onChanged: settingsStore.setFontFamily,
      ),
    );
  }

  Future<void> _showFontPicker({
    required BuildContext context,
    required String currentFamily,
    required Future<void> Function(String family) onChanged,
  }) async {
    final l10n = context.l10n;
    final selected = await showMcActionSheet<String>(
      context: context,
      title: l10n.fontSetting,
      options: [
        for (final option in _fontOptions)
          McActionSheetOption(
            value: option,
            label: option.isEmpty ? l10n.systemDefault : option,
          ),
      ],
      selectedValue: currentFamily,
      cancelText: l10n.cancel,
    );

    if (selected != null) {
      await onChanged(selected);
    }
  }
}
