import 'package:flutter/material.dart';

import '../features/nav.dart';
import '../app/config.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'widgets.dart';

const premiumGold = Color(0xFFD7B96F);
const premiumGoldDeep = Color(0xFFB28A43);

/// Chiffres réels de l'application, pour montrer ce que Premium débloque.
class PremiumStats {
  final int events, freeEvents, persons, freePersons, places, freePlaces, books;
  const PremiumStats(this.events, this.freeEvents, this.persons, this.freePersons, this.places, this.freePlaces, this.books);

  factory PremiumStats.of(AppState s) {
    final repo = s.repo;
    final freePeriods = repo.periods.where((p) => p.free).map((p) => p.id).toSet();
    return PremiumStats(
      repo.events.length,
      repo.events.where((e) => freePeriods.contains(e.periodId)).length,
      repo.persons.length,
      repo.persons.where((p) => p.free).length,
      repo.places.length,
      repo.places.where((p) => p.free).length,
      // Seuls les ouvrages réellement lisibles dans cette version sont annoncés.
      repo.books.where((b) => b.availability != 'metadata_only').length,
    );
  }
}

/// Petite pastille dorée « Premium » à la place d'un simple cadenas.
class PremiumBadge extends StatelessWidget {
  final bool compact;
  const PremiumBadge({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 2 : 3),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [premiumGold, premiumGoldDeep]),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.workspace_premium_rounded, size: compact ? 11 : 13, color: const Color(0xFF3A2A0C)),
          const SizedBox(width: 3),
          Text(tr('premium_badge'),
              style: TextStyle(fontSize: compact ? 9.5 : 11, fontWeight: FontWeight.w800, color: const Color(0xFF3A2A0C))),
        ]),
      );
}

/// Pastille « Bientôt » pour une fiche verrouillée par le calendrier de sortie.
class SoonBadge extends StatelessWidget {
  const SoonBadge({super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: cs.surfaceContainer, borderRadius: BorderRadius.circular(20), border: Border.all(color: cs.outline.withOpacity(.5))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.schedule_rounded, size: 12, color: cs.primary),
        const SizedBox(width: 3),
        Text(tr('soon_badge'), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: cs.primary)),
      ]),
    );
  }
}

/// Grande carte d'appel au soutien (Accueil, onglet Plus).
class SupportCard extends StatelessWidget {
  final AppState state;
  const SupportCard({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final st = PremiumStats.of(state);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: const Color(0xFF2A2210),
        border: Border.all(color: premiumGoldDeep.withOpacity(.5)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => openPaywall(context, state),
          child: Stack(children: [
                        Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.favorite_rounded, color: premiumGold, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tr(AppConfig.isPlayStore ? 'play_support_title' : 'support_title'), style: tt.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800))),
                ]),
                const SizedBox(height: 8),
                Text(tr(AppConfig.isPlayStore ? 'play_support_body' : 'support_body'), style: tt.bodyMedium?.copyWith(color: const Color(0xFFFFF3D9), height: 1.45)),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  _pill(tr('stat_events', {'n': st.events})),
                  _pill(tr('stat_persons', {'n': st.persons})),
                  _pill(tr('stat_tree')),
                  _pill(tr('stat_library')),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: Text(AppConfig.isPlayStore ? '' : tr('support_cta_hint'), style: tt.labelMedium?.copyWith(color: premiumGold))),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: premiumGold, foregroundColor: const Color(0xFF3A2A0C), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
                    onPressed: () => openPaywall(context, state),
                    child: Text(tr(AppConfig.isPlayStore ? 'play_cta' : 'support_cta')),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _pill(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0x44F3DFA8))),
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
      );
}

/// Encart discret en fin de fiche gratuite : donne envie d'aller plus loin.
class PremiumTeaser extends StatelessWidget {
  final AppState state;
  final String title;
  final String body;
  const PremiumTeaser({super.key, required this.state, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: premiumGold.withOpacity(.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: premiumGoldDeep.withOpacity(.45)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const PremiumBadge(),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 8),
        Text(body, style: tt.bodyMedium?.copyWith(height: 1.45, color: cs.onSurface)),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton.icon(
            onPressed: () => openPaywall(context, state),
            icon: const Icon(Icons.lock_open_rounded, size: 18),
            label: Text(tr(AppConfig.isPlayStore ? 'play_cta' : 'teaser_cta')),
          ),
        ),
      ]),
    );
  }
}
