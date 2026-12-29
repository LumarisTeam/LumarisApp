import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:url_launcher/url_launcher.dart';

class AuthorPage extends StatelessWidget {
  const AuthorPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;

    return McPageScaffold(
      navigationBarStyle: McNavigationBarStyle.compact,
      physics: null,
      title: l10n.aboutAuthor,
      backgroundColor: colors.groupedBackground,
      padding: const EdgeInsets.fromLTRB(
        McSpacing.md,
        0,
        McSpacing.md,
        McSpacing.xxl,
      ),
      maxContentWidth: 600,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(context),
          const SizedBox(height: McSpacing.xxl),
          _buildTeamSection(context),
          const SizedBox(height: McSpacing.xl),
          McSectionHeader(title: Text(l10n.specialThanks)),
          _buildThanksSection(context),
          const SizedBox(height: McSpacing.xl),
          _buildContactSection(context),
          const SizedBox(height: 48),
          _buildFooter(context),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    return Column(
      children: [
        const SizedBox(height: McSpacing.md),
        Container(
          width: 100,
          height: 100,
          decoration: ShapeDecoration(
            shape: McSmoothCorners.shape(McRadii.tileBorder),
            shadows: [
              BoxShadow(
                color: colors.shadowColor,
                blurRadius: 20,
                offset: const Offset(0, 8),
                spreadRadius: -2,
              ),
            ],
          ),
          child: McSmoothCorners.clip(
            borderRadius: McRadii.tileBorder,
            child: Image.asset('assets/icon.webp', fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: McSpacing.lg),
        Text(
          'Lumaris Team',
          style: McTextStyles.title(context).copyWith(
            fontWeight: FontWeight.bold,
            color: colors.label,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.tagline,
          textAlign: TextAlign.center,
          style: McTextStyles.subhead(
            context,
          ).copyWith(color: colors.secondaryLabel),
        ),
      ],
    );
  }

  Widget _buildTeamSection(BuildContext context) {
    final colors = context.mc.colors;
    final members = [
      {'name': 'LuckyFish', 'role': 'Lead Developer'},
      {'name': 'zealous', 'role': 'Developer'},
      {'name': 'borry', 'role': 'Developer'},
      {'name': 'YoChine_Lanee', 'role': 'Developer'},
      {'name': 'To-fly-high', 'role': 'Developer'},
      {'name': 'Alpharc', 'role': 'Developer'},
      {'name': '白熊', 'role': 'Developer'},
      {'name': 'ZionPu', 'role': 'Developer'},
    ];

    return McSection(
      header: Text(context.l10n.coreTeam),
      children: [
        for (final member in members)
          McListTile(
            leading: Container(
              width: 36,
              height: 36,
              decoration: ShapeDecoration(
                color: colors.primary.withValues(alpha: 0.1),
                shape: McSmoothCorners.shape(McRadii.controlBorder),
              ),
              child: Icon(
                CupertinoIcons.person_fill,
                size: 20,
                color: colors.primary,
              ),
            ),
            title: Text(member['name']!),
            subtitle: Text(member['role']!),
            showChevron: true,
            onTap: () {
              // Future: Show profile or GitHub
            },
          ),
      ],
    );
  }

  Widget _buildThanksSection(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    return McCard.elevated(
      padding: const EdgeInsets.all(McSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(CupertinoIcons.heart_fill, color: colors.danger, size: 18),
              const SizedBox(width: McSpacing.xs),
              Text(
                l10n.thanksTitle,
                style: McTextStyles.navTitle(
                  context,
                ).copyWith(fontWeight: FontWeight.w600, color: colors.label),
              ),
            ],
          ),
          const SizedBox(height: McSpacing.sm),
          Text(
            l10n.thanksContent,
            style: TextStyle(
              fontSize: 15,
              height: 1.5,
              color: colors.label.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactSection(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    final items = [
      {
        'title': l10n.githubRepository,
        'icon': CupertinoIcons.doc_text_fill,
        'color': colors.secondaryLabel,
        'url': 'https://github.com/LumarisTeam/LumarisApp',
      },
      {
        'title': l10n.joinUs,
        'icon': CupertinoIcons.person_2_fill,
        'color': colors.primary,
        'url': 'https://iosclub.org',
      },
    ];

    return McSection(
      header: Text(l10n.contactUs),
      children: [
        for (final item in items)
          McListTile(
            leading: Icon(
              item['icon'] as IconData,
              color: item['color'] as Color,
            ),
            title: Text(item['title'] as String),
            showChevron: true,
            onTap: () async {
              final url = Uri.parse(item['url'] as String);
              if (await canLaunchUrl(url)) {
                await launchUrl(url, mode: LaunchMode.externalApplication);
              }
            },
          ),
      ],
    );
  }

  Widget _buildFooter(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    return Column(
      children: [
        Text(
          '© 2026 Lumaris Team',
          style: McTextStyles.footnote(
            context,
          ).copyWith(color: colors.tertiaryLabel),
        ),
        const SizedBox(height: McSpacing.xxs),
        Text(
          l10n.madeWithLove,
          style: McTextStyles.label(
            context,
          ).copyWith(color: colors.quaternaryLabel),
        ),
      ],
    );
  }
}
