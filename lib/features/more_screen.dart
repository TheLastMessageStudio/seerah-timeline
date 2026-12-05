import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/config.dart';
import '../core/premium_widgets.dart';
import '../core/widgets.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'nav.dart';

/// Onglet « Plus » : toutes les rubriques secondaires, lisibles d'un coup d'œil.
class MoreScreen extends StatelessWidget {
  final AppState state;
  const MoreScreen({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
        children: [
          ScreenTitle(tr('nav_more')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: state.isPremium ? _ThanksCard(state: state) : SupportCard(state: state),
          ),
          _section(context, tr('more_read')),
          _tile(context, Icons.menu_book_rounded, tr('nav_books'), tr('more_books_sub'), () => context.push('/library'),
              premium: !state.hasEntitlement('library')),
          _tile(context, Icons.account_tree_rounded, tr('family_tree'), tr('more_tree_sub'), () => openFamilyTree(context),
              premium: !state.hasEntitlement('family_tree')),
          _tile(context, Icons.calendar_month_rounded, tr('nav_calendar'), tr('more_calendar_sub'), () => context.push('/calendar')),
          _tile(context, Icons.bookmark_rounded, tr('personal_reading'), tr('more_favorites_sub'), () => context.push('/favorites')),
          if (state.isAdmin) ...[
            _section(context, tr('admin_title')),
            _tile(context, Icons.admin_panel_settings_rounded, tr('admin_title'), tr('admin_more_sub'), () => context.push('/admin')),
          ],
          _section(context, tr('more_app')),
          _tile(context, Icons.workspace_premium_rounded, tr('premium'),
              state.isPremium ? tr('premium_active') : tr('more_premium_sub'), () => openPaywall(context, state)),
          _tile(context, Icons.settings_rounded, tr('settings'), tr('more_settings_sub'), () => openSettings(context)),
          _tile(context, Icons.privacy_tip_outlined, tr('privacy'), tr('more_privacy_sub'),
              () => launchUrl(Uri.parse(AppConfig.privacyUrl), mode: LaunchMode.externalApplication)),
          const SizedBox(height: 18),
          Center(child: Text('${tr('app_name')} · ${tr('version', {'v': AppConfig.version})}', style: tt.bodySmall)),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 6),
        child: Text(title.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                letterSpacing: 1.2, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.secondary)),
      );

  Widget _tile(BuildContext context, IconData icon, String title, String subtitle, VoidCallback onTap, {bool premium = false}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: cs.primary.withOpacity(.10), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: cs.primary),
          ),
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: premium ? const PremiumBadge(compact: true) : const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _ThanksCard extends StatelessWidget {
  final AppState state;
  const _ThanksCard({required this.state});
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final name = state.patreon.accountName;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: const Color(0xFF1A5640),
      ),
      child: Row(children: [
        const Icon(Icons.verified_rounded, color: premiumGold, size: 34),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('thanks_title'), style: tt.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            name == null ? tr('thanks_body') : tr('connected_as', {'name': name}),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tt.bodySmall?.copyWith(color: const Color(0xFFEDE3C8)),
          ),
        ])),
      ]),
    );
  }
}
