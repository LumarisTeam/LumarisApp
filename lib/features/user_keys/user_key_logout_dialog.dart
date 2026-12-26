import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'user_key_check_row.dart';
import 'user_key_copy_store.dart';

class UserKeyLogoutChoice {
  const UserKeyLogoutChoice({this.removeCopies = false});
  final bool removeCopies;
}

/// 确认退出；取消时返回 null。
Future<UserKeyLogoutChoice?> showUserKeyLogoutDialog(
  BuildContext context,
) async {
  bool remove = false;
  final l = AppLocalizations.of(context);
  final confirmed = await showMcDialog<bool>(
    context: context,
    title: l.confirmLogoutTitle,
    content: StatefulBuilder(
      key: const ValueKey('logoutDialog'),
      builder: (context, update) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.accessKeysLogoutHint, style: const TextStyle(fontSize: 15)),
          // 其他平台不保存本机副本，没有可清理的内容。
          if (UserKeyCopyStore.isPlatformSupported) ...[
            const SizedBox(height: 8),
            UserKeyCheckRow(
              label: l.accessKeysRemoveCopies,
              value: remove,
              onChanged: (value) => update(() => remove = value),
            ),
          ],
        ],
      ),
    ),
    actions: [
      McDialogAction(label: l.cancel, value: false),
      McDialogAction(label: l.logout, value: true, isDestructiveAction: true),
    ],
  );
  return confirmed == true ? UserKeyLogoutChoice(removeCopies: remove) : null;
}
