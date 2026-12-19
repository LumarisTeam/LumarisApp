import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../core/utils/platform_utils.dart';
import '../../../features/actions/action_executor.dart';
import '../../../features/actions/app_action.dart';
import '../../../features/actions/school_actions.dart';
import '../../../features/education/models/link_model.dart';
import '../../../state/school_store.dart';
import '../../../state/user_store.dart';
import '../../components/loading_state_view.dart';
import '../../components/page_app_bar.dart';

class LinkPage extends ConsumerStatefulWidget {
  const LinkPage({super.key});

  @override
  ConsumerState<LinkPage> createState() => _LinkPageState();
}

class _LinkPageState extends ConsumerState<LinkPage> {
  void _refreshLinks() {
    ref.invalidate(schoolLinksProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isLogin = ref.watch(userStoreProvider).isLogin;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: PageAppBar(
        title: l10n.campusNavigation,
        actions: [
          if (isLogin)
            IconButton(
              onPressed: _refreshLinks,
              icon: const Icon(CupertinoIcons.arrow_clockwise),
              tooltip: l10n.refreshData,
            ),
        ],
      ),
      body: !isLogin
          ? _LinkMessage(
              title: l10n.guestMode,
              subtitle: l10n.guestModeSubtitle,
            )
          : FutureBuilder<List<CategoryModel>>(
              future: ref.watch(schoolLinksProvider.future),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return LoadingStateView(
                    title: l10n.linkLoading,
                    subtitle: l10n.linkLoadingSubtitle,
                  );
                }
                if (snapshot.hasError) {
                  return _LinkMessage(title: l10n.loadFailed);
                }
                final categories = snapshot.data ?? [];
                if (categories.isEmpty) {
                  return _LinkMessage(
                    title: l10n.linkNoData,
                    subtitle: l10n.linkNoDataSubtitle,
                  );
                }
                final mediaPadding = MediaQuery.paddingOf(context);
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        mediaPadding.top + 12,
                        20,
                        mediaPadding.bottom + 32,
                      ),
                      itemCount: categories.length,
                      itemBuilder: (context, index) => Padding(
                        padding: const EdgeInsets.only(bottom: 28),
                        child: ScoreBuilder(categoryList: categories[index]),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _LinkMessage extends StatelessWidget {
  const _LinkMessage({required this.title, this.subtitle = ''});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.mc.colors.secondaryLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ScoreBuilder extends ConsumerWidget {
  final CategoryModel categoryList;

  const ScoreBuilder({super.key, required this.categoryList});

  Future<bool> _launchURL(LinkModel link, WidgetRef ref) async {
    final uri = Uri.tryParse(link.url);
    if (uri == null || !uri.hasScheme) return false;
    if (PlatformUtils.isMobile &&
        const {'http', 'https'}.contains(uri.scheme)) {
      final school = ref.read(schoolStoreProvider).school?.code ?? '';
      final id = schoolActionId(school, link.key);
      final action = ref.read(actionsProvider)[id];
      if (action != null &&
          action.target == uri &&
          supportsEmbeddedBrowser(action)) {
        final result = await ref
            .read(actionExecutorProvider)
            .run(id, ActionSource.home);
        return result == ActionResult.browser || result == ActionResult.opened;
      }
    }
    try {
      return await canLaunchUrl(uri) &&
          await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.mc.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text(
            categoryList.name,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: colors.secondaryLabel,
            ),
          ),
        ),
        if (categoryList.links.isNotEmpty)
          McCard.groupedList(
            radius: McRadii.xl,
            dividerIndent: McSpacing.lg,
            children: [
              for (final link in categoryList.links)
                _LinkItem(
                  link: link,
                  onTap: () async {
                    if (!await _launchURL(link, ref) && context.mounted) {
                      McFeedback.showMessage(
                        context,
                        message: context.l10n.loadFailed,
                      );
                    }
                  },
                ),
            ],
          ),
      ],
    );
  }
}

class _LinkItem extends StatelessWidget {
  const _LinkItem({required this.link, required this.onTap});

  final LinkModel link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return McListTile(
      borderRadius: BorderRadius.zero,
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 19),
      titleTextStyle: TextStyle(fontSize: 17, color: context.mc.primary),
      title: Text(link.name),
      trailing: const Icon(CupertinoIcons.arrow_right, size: 20),
    );
  }
}
