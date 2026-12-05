import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app/config.dart';
import '../core/wide_layout.dart';
import '../l10n/strings.dart';
import '../services/update_service.dart';
import 'nav.dart';
import 'update_dialog.dart';
import '../state/app_state.dart';
import 'home_screen.dart';
import 'more_screen.dart';
import 'persons_screen.dart';
import 'places_screen.dart';
import 'timeline_screen.dart';

/// Écran racine : une seule navigation, la barre du bas à cinq onglets.
/// Les rubriques secondaires (Bibliothèque, Calendrier, Favoris, Arbre,
/// Réglages, Premium) sont regroupées dans l'onglet « Plus ».
class RootScreen extends StatefulWidget {
  final AppState state;
  const RootScreen({super.key, required this.state});
  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  int tab = 0; // 0 accueil, 1 chronologie, 2 personnes, 3 carte, 4 plus

  @override
  void initState() {
    super.initState();
    // Après le premier affichage : nouveautés, autorisation des notifications, mise à jour.
    WidgetsBinding.instance.addPostFrameCallback((_) => _startupChecks());
  }

  Future<void> _startupChecks() async {
    final s = widget.state;
    final fresh = s.unseenReleases();
    if (fresh != null && fresh.isNotEmpty && mounted) {
      s.markReleasesSeen();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(tr('new_releases', {'n': fresh.length})),
        action: SnackBarAction(label: tr('new_releases_open'), onPressed: () => openEvent(context, s, fresh.first)),
      ));
    }
    await s.askNotificationPermissionOnce();
    if (AppConfig.noSelfUpdate) return; // Play ou navigateur : pas de mise à jour GitHub
    try {
      final info = await UpdateService.check();
      if (info != null && mounted) await showUpdateDialog(context, info);
    } catch (_) { /* hors ligne : on réessaiera au prochain lancement */ }
  }

  void _go(int index) => setState(() => tab = index);

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final pages = <Widget>[
      HomeScreen(state: s, onOpenTab: _go, onCalendar: () => context.push('/calendar')),
      TimelineScreen(state: s, title: tr('nav_timeline')),
      PersonsScreen(state: s),
      PlacesScreen(state: s),
      MoreScreen(state: s),
    ];
    final items = <(IconData, IconData, String)>[
      (Icons.home_outlined, Icons.home_rounded, tr('nav_home')),
      (Icons.timeline_outlined, Icons.timeline_rounded, tr('nav_timeline')),
      (Icons.people_alt_outlined, Icons.people_alt_rounded, tr('nav_people')),
      (Icons.map_outlined, Icons.map_rounded, tr('nav_map')),
      (Icons.grid_view_outlined, Icons.grid_view_rounded, tr('nav_more')),
    ];
    final body = IndexedStack(index: tab, children: pages);
    return LayoutBuilder(builder: (context, box) {
      // Grand écran (navigateur, tablette) : menu latéral et contenu centré.
      if (box.maxWidth >= kWideBreakpoint) {
        final extended = box.maxWidth >= 1180;
        final scheme = Theme.of(context).colorScheme;
        return Scaffold(
          body: SafeArea(
            child: Row(children: [
              NavigationRail(
                extended: extended,
                minExtendedWidth: 220,
                selectedIndex: tab,
                onDestinationSelected: _go,
                labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset('assets/icon/icon.png', width: 40, height: 40, semanticLabel: tr('app_name')),
                    ),
                    if (extended) ...[
                      const SizedBox(width: 12),
                      Text(tr('app_name'), style: Theme.of(context).textTheme.titleLarge?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
                    ],
                  ]),
                ),
                destinations: [
                  for (final (icon, selected, label) in items)
                    NavigationRailDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: Text(label)),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1100), child: body),
                ),
              ),
            ]),
          ),
        );
      }
      return Scaffold(
        body: SafeArea(child: body),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: _go,
          destinations: [
            for (final (icon, selected, label) in items)
              NavigationDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: label),
          ],
        ),
      );
    });
  }
}
