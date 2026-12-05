import 'package:flutter/material.dart';

import '../core/premium_widgets.dart';
import '../core/widgets.dart';
import '../app/config.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';

Future<void> _check(BuildContext context, AppState state) async {
  final message = await state.patreon.checkSubscription();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _connect(BuildContext context, AppState state) async {
  await state.patreon.connect();
  final error = state.patreon.error;
  if (error == null || !context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(error), duration: const Duration(seconds: 6)));
}

Future<void> _switchAccount(BuildContext context, AppState state) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('pw_switch_title')),
      content: Text(tr('pw_switch_body')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('cancel'))),
        TextButton(onPressed: state.patreon.openPatreonWebsite, child: Text(tr('pw_open_patreon'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('pw_continue'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await state.patreon.switchAccount();
}

Widget _busyIcon(bool busy, IconData icon) => busy
    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
    : Icon(icon);

class PaywallScreen extends StatelessWidget {
  final AppState state;
  const PaywallScreen({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('pw_title'))),
      body: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final patreon = state.patreon;
          if (state.isPremium) return _ActiveView(state: state);
          if (patreon.awaitingAuthorization) return _WaitingView(state: state);
          if (patreon.connected) return _ConnectedNoTierView(state: state);
          return _OfferView(state: state);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Offre : donner envie, expliquer, puis connecter.
// ---------------------------------------------------------------------------
class _OfferView extends StatelessWidget {
  final AppState state;
  const _OfferView({required this.state});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final st = PremiumStats.of(state);
    final patreon = state.patreon;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
      // Héros
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF0B3327), Color(0xFF124B36), Color(0xFF3A5A2A)]),
        ),
        child: Stack(children: [
          Positioned(right: -30, top: -30, child: SizedBox(width: 170, height: 170, child: CustomPaint(painter: StarPainter(const Color(0x44E8D3A2))))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const PremiumBadge(),
              const SizedBox(height: 12),
              Text(tr('pw_hero_title'), style: tt.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(tr('pw_hero_body'), style: tt.bodyMedium?.copyWith(color: const Color(0xFFF3EAD3), height: 1.5)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 22),

      // Ce que tu débloques
      Text(tr('pw_unlock_title'), style: tt.titleLarge?.copyWith(color: cs.primary)),
      const SizedBox(height: 10),
      _Feature(icon: Icons.auto_stories_rounded, title: tr('pw_f_events', {'n': st.events}), body: tr('pw_f_events_body')),
      _Feature(icon: Icons.people_alt_rounded, title: tr('pw_f_persons', {'n': st.persons}), body: tr('pw_f_persons_body')),
      _Feature(icon: Icons.account_tree_rounded, title: tr('pw_f_tree'), body: tr('pw_f_tree_body')),
      _Feature(icon: Icons.map_rounded, title: tr('pw_f_map', {'n': st.places}), body: tr('pw_f_map_body')),
      _Feature(icon: Icons.menu_book_rounded, title: tr('pw_f_library'), body: tr('pw_f_library_body')),
      const SizedBox(height: 16),

      // Gratuit / Premium
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(children: [
            Row(children: [
              Expanded(flex: 5, child: Text(tr('pw_compare'), style: tt.titleSmall)),
              Expanded(flex: 3, child: Text(tr('free_short'), textAlign: TextAlign.center, style: tt.labelLarge)),
              const Expanded(flex: 3, child: Center(child: PremiumBadge(compact: true))),
            ]),
            const Divider(),
            _row(context, tr('cmp_events'), '${st.freeEvents}', '${st.events}'),
            _row(context, tr('cmp_persons'), '${st.freePersons}', '${st.persons}'),
            _row(context, tr('cmp_places'), '${st.freePlaces}', '${st.places}'),
            _row(context, tr('cmp_tree'), '—', '✓'),
            _row(context, tr('cmp_library'), '—', '✓'),
            _row(context, tr('cmp_weekly'), '✓', '✓'),
          ]),
        ),
      ),
      const SizedBox(height: 22),

      // Pourquoi soutenir / niveaux / adhésion : absents de la version Google Play.
      if (!AppConfig.isPlayStore) ...[
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: premiumGold.withOpacity(.12), borderRadius: BorderRadius.circular(18),
            border: Border.all(color: premiumGoldDeep.withOpacity(.4))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.favorite_rounded, color: premiumGoldDeep),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('pw_why_title'), style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 8),
          Text(tr('pw_why_body'), style: tt.bodyMedium?.copyWith(height: 1.5)),
        ]),
      ),
      const SizedBox(height: 22),

      // Niveaux
      Text(tr('pw_tiers_title'), style: tt.titleLarge?.copyWith(color: cs.primary)),
      const SizedBox(height: 10),
      _Tier(name: 'Traveller', price: tr('pw_price', {'p': '2'}), body: tr('pw_tier_traveller'), icon: Icons.favorite_border_rounded),
      _Tier(name: 'Explorer', price: tr('pw_price', {'p': '5'}), body: tr('pw_tier_explorer'), icon: Icons.explore_rounded, highlight: true),
      _Tier(name: 'Companion', price: tr('pw_price', {'p': '10'}), body: tr('pw_tier_companion'), icon: Icons.volunteer_activism_rounded),
      const SizedBox(height: 18),
      ],

      // Actions
      if (!AppConfig.isPlayStore) ...[
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: premiumGold, foregroundColor: const Color(0xFF3A2A0C),
          padding: const EdgeInsets.symmetric(vertical: 16),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        onPressed: patreon.openMembershipPage,
        icon: const Icon(Icons.favorite_rounded),
        label: Text(tr('pw_become_member')),
      ),
      const SizedBox(height: 10),
      ],
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
        onPressed: patreon.busy ? null : () => _connect(context, state),
        icon: _busyIcon(patreon.busy, Icons.link_rounded),
        label: Text(tr('pw_already_member')),
      ),
      if (patreon.error != null) ...[
        const SizedBox(height: 12),
        Text(patreon.error!, style: TextStyle(color: cs.error), textAlign: TextAlign.center),
      ],
      const SizedBox(height: 16),
      Text(tr(AppConfig.isPlayStore ? 'play_pw_note' : 'pw_footer'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant), textAlign: TextAlign.center),
    ]);
  }

  Widget _row(BuildContext context, String label, String free, String premium) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(flex: 5, child: Text(label, style: tt.bodyMedium)),
        Expanded(flex: 3, child: Text(free, textAlign: TextAlign.center, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant))),
        Expanded(flex: 3, child: Text(premium, textAlign: TextAlign.center, style: tt.titleSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w800))),
      ]),
    );
  }
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _Feature({required this.icon, required this.title, required this.body});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 42, height: 42,
          decoration: BoxDecoration(color: cs.primary.withOpacity(.10), borderRadius: BorderRadius.circular(13)),
          child: Icon(icon, color: cs.primary),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(body, style: tt.bodySmall?.copyWith(height: 1.4, color: cs.onSurfaceVariant)),
        ])),
      ]),
    );
  }
}

class _Tier extends StatelessWidget {
  final String name, price, body;
  final IconData icon;
  final bool highlight;
  const _Tier({required this.name, required this.price, required this.body, required this.icon, this.highlight = false});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: highlight ? premiumGold.withOpacity(.14) : cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: highlight ? premiumGoldDeep : cs.outline.withOpacity(.4), width: highlight ? 1.6 : 1),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: highlight ? premiumGoldDeep : cs.primary),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(name, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            Text(price, style: tt.labelLarge?.copyWith(color: cs.primary)),
            if (highlight) Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: premiumGoldDeep, borderRadius: BorderRadius.circular(10)),
              child: Text(tr('pw_recommended'), style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 4),
          Text(body, style: tt.bodySmall?.copyWith(height: 1.4)),
        ])),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Premium actif : remercier.
// ---------------------------------------------------------------------------
class _ActiveView extends StatelessWidget {
  final AppState state;
  const _ActiveView({required this.state});
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final patreon = state.patreon;
    return ListView(padding: const EdgeInsets.all(24), children: [
      const SizedBox(height: 12),
      const Icon(Icons.verified_rounded, size: 72, color: premiumGoldDeep),
      const SizedBox(height: 14),
      Text(tr('thanks_title'), style: tt.headlineSmall, textAlign: TextAlign.center),
      if (patreon.accountName != null) ...[
        const SizedBox(height: 6),
        Text(tr('connected_as', {'name': patreon.accountName!}),
            style: tt.titleSmall?.copyWith(color: cs.primary), textAlign: TextAlign.center),
      ],
      if (patreon.tierName != null) ...[
        const SizedBox(height: 4),
        Text(tr('tier_label', {'tier': patreon.tierName!}), textAlign: TextAlign.center),
      ],
      const SizedBox(height: 12),
      Text(tr('pw_active_body'), textAlign: TextAlign.center, style: tt.bodyMedium?.copyWith(height: 1.5)),
      const SizedBox(height: 22),
      OutlinedButton.icon(
        onPressed: patreon.busy ? null : () => _check(context, state),
        icon: _busyIcon(patreon.busy, Icons.refresh),
        label: Text(tr('pw_refresh')),
      ),
      const SizedBox(height: 4),
      TextButton.icon(
        onPressed: patreon.busy ? null : () => _switchAccount(context, state),
        icon: const Icon(Icons.swap_horiz),
        label: Text(tr('pw_switch_title')),
      ),
      TextButton.icon(
        onPressed: patreon.busy ? null : patreon.disconnect,
        icon: const Icon(Icons.logout),
        label: Text(tr('pw_disconnect')),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// En attente du retour de Patreon.
// ---------------------------------------------------------------------------
class _WaitingView extends StatelessWidget {
  final AppState state;
  const _WaitingView({required this.state});
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final patreon = state.patreon;
    return Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(width: 44, height: 44, child: CircularProgressIndicator(strokeWidth: 3)),
        const SizedBox(height: 20),
        Text(tr('pw_waiting_title'), style: tt.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(tr('pw_waiting_body'), textAlign: TextAlign.center),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: patreon.busy ? null : () => _check(context, state),
          icon: const Icon(Icons.check_circle_outline),
          label: Text(tr('pw_i_authorized')),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: patreon.busy ? null : () => _connect(context, state), child: Text(tr('pw_reopen'))),
        TextButton(onPressed: patreon.cancelPending, child: Text(tr('cancel'))),
        if (patreon.error != null) ...[
          const SizedBox(height: 8),
          Text(patreon.error!, style: TextStyle(color: cs.error), textAlign: TextAlign.center),
        ],
      ]),
    ));
  }
}

// ---------------------------------------------------------------------------
// Compte relié, mais pas de niveau Premium.
// ---------------------------------------------------------------------------
class _ConnectedNoTierView extends StatelessWidget {
  final AppState state;
  const _ConnectedNoTierView({required this.state});
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final patreon = state.patreon;
    return ListView(padding: const EdgeInsets.all(24), children: [
      const SizedBox(height: 8),
      Icon(Icons.link_rounded, size: 56, color: cs.primary),
      const SizedBox(height: 12),
      Text(tr('pw_linked_title'), style: tt.headlineSmall, textAlign: TextAlign.center),
      if (patreon.accountName != null) ...[
        const SizedBox(height: 4),
        Text(tr('connected_as', {'name': patreon.accountName!}),
            style: tt.titleSmall?.copyWith(color: cs.primary), textAlign: TextAlign.center),
      ],
      const SizedBox(height: 10),
      Text(tr(AppConfig.isPlayStore ? 'play_linked_body' : 'pw_linked_body'), textAlign: TextAlign.center, style: tt.bodyMedium?.copyWith(height: 1.5)),
      const SizedBox(height: 20),
      if (!AppConfig.isPlayStore) ...[
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: premiumGold, foregroundColor: const Color(0xFF3A2A0C), padding: const EdgeInsets.symmetric(vertical: 14)),
        onPressed: patreon.openMembershipPage,
        icon: const Icon(Icons.workspace_premium_rounded),
        label: Text(tr('pw_choose_tier')),
      ),
      const SizedBox(height: 10),
      ],
      OutlinedButton.icon(
        onPressed: patreon.busy ? null : () => _check(context, state),
        icon: _busyIcon(patreon.busy, Icons.refresh),
        label: Text(tr('pw_check')),
      ),
      TextButton.icon(
        onPressed: patreon.busy ? null : () => _switchAccount(context, state),
        icon: const Icon(Icons.swap_horiz),
        label: Text(tr('pw_switch_title')),
      ),
      TextButton.icon(
        onPressed: patreon.busy ? null : patreon.disconnect,
        icon: const Icon(Icons.logout),
        label: Text(tr('pw_disconnect')),
      ),
      if (patreon.error != null) ...[
        const SizedBox(height: 8),
        Text(patreon.error!, style: TextStyle(color: cs.error), textAlign: TextAlign.center),
      ],
    ]);
  }
}
