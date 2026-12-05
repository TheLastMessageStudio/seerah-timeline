import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/premium_widgets.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'nav.dart';
import 'search_delegate.dart';

class HomeScreen extends StatelessWidget {
  final AppState state;

  /// Ouvre un onglet de la barre du bas (1 chronologie, 2 personnes, 3 carte, 4 plus).
  final ValueChanged<int>? onOpenTab;
  final VoidCallback? onCalendar;
  const HomeScreen({super.key, required this.state, this.onOpenTab, this.onCalendar});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final repo = state.repo;
    final last = state.lastEvent;
    final total = repo.events.length;
    final done = state.readCount;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        // ---------- En-tête ----------
        Container(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 20),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFF0E0B07),
            borderRadius: BorderRadius.circular(18),
            image: const DecorationImage(
              image: AssetImage('assets/images/game/jabal_al_nur_game.webp'),
              fit: BoxFit.cover,
              alignment: Alignment(.6, 0),
              colorFilter: ColorFilter.mode(Color(0x8C0E0B07), BlendMode.darken),
            ),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(colorScheme: cs.copyWith(
              onSurface: Colors.white, onSurfaceVariant: const Color(0xD9FFFFFF),
              secondary: const Color(0xFFE0B85C), primary: const Color(0xFFE0B85C))),
            child: Builder(builder: (context) { final cs = Theme.of(context).colorScheme; return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text('السيرة النبوية', textDirection: TextDirection.rtl, textAlign: TextAlign.left, maxLines: 1,
                    style: TextStyle(color: cs.secondary, fontSize: 16, fontFamily: 'serif')),
              ),
              IconButton(tooltip: tr('search'), icon: Icon(Icons.search, color: cs.onSurface),
                  onPressed: () => showSearch(context: context, delegate: AppSearchDelegate(state))),
              IconButton(tooltip: tr('settings'), icon: Icon(Icons.settings_outlined, color: cs.onSurface),
                  onPressed: () => openSettings(context)),
            ]),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text(tr('app_name'), style: tt.headlineMedium?.copyWith(color: cs.onSurface)),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text(tr('app_tagline'), style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant, height: 1.5)),
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: total == 0 ? 0 : done / total, minHeight: 4,
                      color: const Color(0xFFE0B85C), backgroundColor: Colors.white24),
                ),
                const SizedBox(height: 6),
                Text(tr('events_read', {'done': done, 'total': total}),
                    style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
              ]),
            ),
          ]); }),
          ),
        ),
        const SizedBox(height: 14),

        // ---------- Raccourcis ----------
        Row(children: [
          _Shortcut(icon: Icons.timeline_rounded, label: tr('nav_timeline'), onTap: () => onOpenTab?.call(1)),
          _Shortcut(icon: Icons.people_alt_rounded, label: tr('nav_people'), onTap: () => onOpenTab?.call(2)),
          _Shortcut(icon: Icons.map_rounded, label: tr('nav_map'), onTap: () => onOpenTab?.call(3)),
          _Shortcut(icon: Icons.account_tree_rounded, label: tr('tree_short'), onTap: () => openFamilyTree(context)),
        ]),
        const SizedBox(height: 14),

        // ---------- Reprendre ----------
        if (last != null) ...[
          Card(
            margin: EdgeInsets.zero,
            color: cs.primaryContainer,
            child: ListTile(
              leading: Icon(Icons.play_circle_fill_rounded, color: cs.primary, size: 32),
              title: Text(tr('resume_reading'), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(last.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openEvent(context, state, last),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // ---------- Soutien ----------
        if (!state.isPremium) ...[
          SupportCard(state: state),
          const SizedBox(height: 18),
        ],

        // ---------- Périodes ----------
        _SectionTitle(icon: Icons.layers_rounded, title: tr('home_periods')),
        const SizedBox(height: 8),
        for (final p in repo.periods) _PeriodCard(state: state, period: p),

        // ---------- Sorties ----------
        const SizedBox(height: 6),
        _RecentReleases(state: state, onCalendar: onCalendar),
        const SizedBox(height: 10),
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: Icon(Icons.hourglass_bottom_rounded, color: cs.primary),
            title: Text(tr('next_release_title'), maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(tr('next_release_sub'), maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/release'),
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  const _SectionTitle({required this.icon, required this.title});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(children: [
      Icon(icon, color: cs.secondary, size: 20),
      const SizedBox(width: 8),
      Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(color: cs.primary))),
    ]);
  }
}

class _Shortcut extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Shortcut({required this.icon, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Material(
          color: cs.surfaceContainerLowest,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: cs.outline)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Column(children: [
                Icon(icon, color: cs.primary),
                const SizedBox(height: 6),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _PeriodCard extends StatelessWidget {
  final AppState state;
  final Period period;
  const _PeriodCard({required this.state, required this.period});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final count = state.repo.eventsOfPeriod(period.id).length;
    final prog = state.progress(period.id);
    final locked = !state.periodUnlocked(period);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openPeriod(context, state, period),
        child: Stack(children: [
                    Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(period.title, style: tt.titleLarge)),
                const SizedBox(width: 8),
                if (locked) const PremiumBadge() else Icon(Icons.chevron_right, color: cs.primary),
              ]),
              const SizedBox(height: 6),
              Text(period.intro, maxLines: 3, overflow: TextOverflow.ellipsis, style: tt.bodyMedium),
              const SizedBox(height: 12),
              ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: prog, minHeight: 5)),
              const SizedBox(height: 6),
              Text(tr('period_stats', {'n': count, 'p': (prog * 100).round()}), style: tt.bodySmall),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _RecentReleases extends StatelessWidget {
  final AppState state;
  final VoidCallback? onCalendar;
  const _RecentReleases({required this.state, this.onCalendar});
  @override
  Widget build(BuildContext context) {
    final events = state.latestReleasedEvents;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.new_releases_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('latest_releases'), style: tt.titleMedium)),
          ]),
          const SizedBox(height: 4),
          for (final e in events)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.article_outlined, size: 20, color: cs.primary),
              title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(e.dateLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: state.canOpenEvent(e)
                  ? const Icon(Icons.chevron_right, size: 18)
                  : (state.isWaitingForRelease(e.id) ? const SoonBadge() : const PremiumBadge(compact: true)),
              onTap: () => openEvent(context, state, e),
            ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(onPressed: onCalendar, icon: const Icon(Icons.calendar_month), label: Text(tr('open_calendar'))),
          ),
        ]),
      ),
    );
  }
}
