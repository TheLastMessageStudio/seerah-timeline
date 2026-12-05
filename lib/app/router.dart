import '../l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../features/event_detail_screen.dart';
import '../features/book_detail_screen.dart';
import '../features/book_reader_screen.dart';
import '../features/pdf_book_screen.dart';
import '../features/release_screen.dart';
import '../features/corpus_reader_screen.dart';
import '../features/paywall_screen.dart';
import '../features/persons_screen.dart';
import '../features/family_tree_screen.dart';
import '../features/graph_screen.dart';
import '../features/root_screen.dart';
import '../features/settings_screen.dart';
import '../features/timeline_screen.dart';
import '../features/book_library_screen.dart';
import '../features/calendar_screen.dart';
import '../features/favorites_screen.dart';
import '../features/admin_screen.dart';
import '../core/wide_layout.dart';
import '../state/app_state.dart';

/// Page de lecture : colonne centrée sur grand écran (version web, tablette).
GoRoute framed(String path, GoRouterWidgetBuilder builder) =>
    GoRoute(path: path, builder: (c, st) => ReadableFrame(child: builder(c, st)));

GoRouter buildRouter(AppState s) {
  Widget missing() => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(tr('not_found'))),
      );

  return GoRouter(
    // Le lien seerahtimeline://patreon/callback est traité par PatreonService (app_links).
    // Si Flutter le transmet quand même au routeur, on reste sur l'accueil au lieu
    // d'afficher « Page Not Found ».
    // Les données se chargent au démarrage. Un lien direct (version web, page
    // rechargée sur une fiche) attend sur l'accueil puis revient à sa page.
    refreshListenable: _ReadyNotifier(s),
    redirect: (c, st) {
      final uri = st.uri;
      if (uri.scheme == 'seerahtimeline' || uri.host == 'patreon' || uri.path.startsWith('/callback')) {
        return '/';
      }
      if (!s.ready && uri.path != '/') {
        return Uri(path: '/', queryParameters: {'from': uri.toString()}).toString();
      }
      final from = uri.queryParameters['from'];
      if (s.ready && uri.path == '/' && from != null && from.startsWith('/')) return from;
      return null;
    },
    errorBuilder: (c, st) => missing(),
    routes: [
      GoRoute(
        path: '/',
        builder: (c, st) => ListenableBuilder(
          listenable: s,
          builder: (_, __) => s.ready
              ? RootScreen(state: s)
              : const Scaffold(body: Center(child: CircularProgressIndicator())),
        ),
      ),
      framed(
        '/event/:id',
        (c, st) {
          final e = s.repo.event(st.pathParameters['id']!);
          if (e == null) return missing();
          if (!s.canOpenEvent(e)) {
            return s.isWaitingForRelease(e.id)
                ? ReleaseScreen(state: s, eventId: e.id)
                : PaywallScreen(state: s);
          }
          return EventDetailScreen(state: s, event: e);
        },
      ),
      GoRoute(path: '/graph', builder: (c, st) => GraphScreen(state: s)),
      GoRoute(path: '/family-tree', builder: (c, st) => FamilyTreeScreen(state: s)),
      framed(
        '/person/:id',
        (c, st) {
          final p = s.repo.person(st.pathParameters['id']!);
          if (p == null) return missing();
          if (!s.canOpenPerson(p)) {
            final related = s.repo.eventsOfPerson(p.id);
            if (related.isNotEmpty && related.every((event) => s.isWaitingForRelease(event.id))) {
              return ReleaseScreen(state: s, eventId: related.first.id);
            }
            return PaywallScreen(state: s);
          }
          return PersonDetailScreen(state: s, person: p);
        },
      ),
      framed(
        '/period/:id',
        (c, st) {
          final p = s.repo.period(st.pathParameters['id']!);
          return p == null ? missing() : (s.periodUnlocked(p) ? PeriodScreen(state: s, period: p) : PaywallScreen(state: s));
        },
      ),
      framed(
        '/book/:id',
        (c, st) {
          final book = s.repo.book(st.pathParameters['id']!);
          return book == null ? missing() : (s.hasEntitlement('library') ? BookDetailScreen(book: book) : PaywallScreen(state: s));
        },
      ),
      framed(
        '/book/:id/read',
        (c, st) {
          final book = s.repo.book(st.pathParameters['id']!);
          return book == null
              ? missing()
              : !s.hasEntitlement('library')
                  ? PaywallScreen(state: s)
                  : BookReaderScreen(
                  state: s,
                  book: book,
                  eventId: st.uri.queryParameters['event'],
                );
        },
      ),
      GoRoute(
        path: '/pdf/:id',
        builder: (c, st) {
          final book = s.repo.book(st.pathParameters['id']!);
          return book == null ? missing() : (s.hasEntitlement('library') ? PdfBookScreen(book: book) : PaywallScreen(state: s));
        },
      ),
      framed('/release', (c, st) => ReleaseScreen(state: s, eventId: st.uri.queryParameters['event'])),
      framed(
        '/hadith/:id',
        (c, st) {
          final book = s.repo.book(st.pathParameters['id']!);
          return book == null ? missing() : (s.hasEntitlement('library') ? CorpusReaderScreen(id: book.id, title: book.title) : PaywallScreen(state: s));
        },
      ),
      framed(
        '/quran',
        (c, st) => s.hasEntitlement('library') ? CorpusReaderScreen(id: 'quran_ar', title: s.repo.book('quran_ar')?.title ?? 'القرآن الكريم', quran: true) : PaywallScreen(state: s),
      ),
      framed('/settings', (c, st) => SettingsScreen(state: s)),
      framed('/library', (c, st) => BookLibraryScreen(state: s)),
      framed('/admin', (c, st) => ListenableBuilder(listenable: s, builder: (_, __) => AdminScreen(state: s))),
      framed(
        '/calendar',
        (c, st) => Scaffold(appBar: AppBar(title: Text(tr('nav_calendar'))), body: CalendarScreen(state: s)),
      ),
      framed(
        '/favorites',
        (c, st) => Scaffold(
          appBar: AppBar(title: Text(tr('personal_reading'))),
          body: ListenableBuilder(listenable: s, builder: (_, __) => FavoritesScreen(state: s, showTitle: false)),
        ),
      ),
      framed('/paywall', (c, st) => PaywallScreen(state: s)),
    ],
  );
}

/// Prévient le routeur une seule fois, quand les données sont prêtes.
class _ReadyNotifier extends ChangeNotifier {
  _ReadyNotifier(this._state) {
    _state.addListener(_onChange);
  }
  final AppState _state;
  bool _ready = false;

  void _onChange() {
    if (_state.ready != _ready) {
      _ready = _state.ready;
      notifyListeners();
    }
  }
}
