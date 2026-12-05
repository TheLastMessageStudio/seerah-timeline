import 'dart:convert';
import 'package:flutter/services.dart';
import '../l10n/strings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../app/config.dart';
import '../services/notification_service.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/patreon_service.dart';

class AppState extends ChangeNotifier {
  late Repository repo;
  final patreon = PatreonService();
  late SharedPreferences _prefs;

  bool ready = false;
  Set<String> favorites = {};
  Set<String> read = {};
  List<String> history = [];
  final Map<String, String> bookPositions = {};
  ThemeMode themeMode = ThemeMode.system;
  double textScale = 1.0;
  String lang = 'fr';
  bool debugPremium = false; // uniquement en mode debug
  bool debugAdminPreview = false; // aperçu administrateur : contourne les dates de sortie
  final Map<String, DateTime> scheduledEventDates = {};
  List<Map<String, dynamic>> releaseScheduleRows = [];
  List<Map<String, dynamic>> _bundledSchedule = [];
  /// Vrai quand le calendrier affiché vient du serveur (modifié par l'administrateur).
  bool scheduleFromServer = false;
  bool releaseNotifications = true;
  /// Aperçu administrateur en version publiée : lève les verrous de sortie.
  bool adminPreview = false;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString('lang');
    final device = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    lang = Strings.supported.contains(saved)
        ? saved!
        : (Strings.supported.contains(device) ? device : 'en');
    Strings.lang = lang;
    repo = await Repository.load(lang: lang);
    try {
      final rawSchedule = await rootBundle.loadString('assets/data/release_schedule.json');
      _bundledSchedule = (jsonDecode(rawSchedule) as List).cast<Map<String, dynamic>>();
    } catch (_) { /* le projet reste utilisable sans calendrier éditorial */ }
    _applySchedule(_bundledSchedule);
    // Dernier calendrier reçu du serveur, pour rester juste hors ligne.
    final cached = _prefs.getString('remote_schedule');
    if (cached != null) {
      try {
        _applySchedule((jsonDecode(cached) as List).cast<Map<String, dynamic>>());
        scheduleFromServer = true;
      } catch (_) {}
    }
    releaseNotifications = _prefs.getBool('release_notifications') ?? true;
    adminPreview = _prefs.getBool('admin_preview') ?? false;
    favorites = (_prefs.getStringList('favorites') ?? []).toSet();
    read = (_prefs.getStringList('read') ?? []).toSet();
    history = _prefs.getStringList('history') ?? [];
    for (final key in _prefs.getKeys().where((k) => k.startsWith('book_position_'))) {
      final value = _prefs.getString(key);
      if (value != null && value.isNotEmpty) bookPositions[key.substring('book_position_'.length)] = value;
    }
    debugPremium = kDebugMode && (_prefs.getBool('debug_premium_preview') ?? false);
    debugAdminPreview = kDebugMode && (_prefs.getBool('debug_admin_preview') ?? false);
    themeMode = ThemeMode.values[(_prefs.getInt('theme') ?? 0).clamp(0, 2)];
    textScale = _prefs.getDouble('scale') ?? 1.0;
    patreon.addListener(notifyListeners);
    ready = true;
    notifyListeners();
    patreon.init();
    refreshSchedule();
  }

  // ----- Calendrier de sortie -----
  void _applySchedule(List<Map<String, dynamic>> rows) {
    final sorted = [...rows]..sort((a, b) => (a['releaseDate'] as String).compareTo(b['releaseDate'] as String));
    releaseScheduleRows = sorted;
    scheduledEventDates.clear();
    for (final row in sorted) {
      final parsed = DateTime.tryParse(row['releaseDate'] as String? ?? '');
      if (parsed == null) continue;
      final date = DateTime(parsed.year, parsed.month, parsed.day, 10);
      for (final id in (row['eventIds'] as List).cast<String>()) { scheduledEventDates[id] = date; }
    }
  }

  List<Map<String, dynamic>> get bundledSchedule => _bundledSchedule;

  /// Récupère le calendrier publié par l'administrateur, puis reprogramme les notifications.
  Future<void> refreshSchedule() async {
    try {
      final r = await http.get(Uri.parse('${AppConfig.apiBase}/v1/app/schedule')).timeout(const Duration(seconds: 60));
      if (r.statusCode == 200) {
        final data = jsonDecode(r.body) as Map<String, dynamic>;
        final rows = data['schedule'];
        if (rows is List && rows.isNotEmpty) {
          final list = rows.cast<Map<String, dynamic>>();
          _applySchedule(list);
          scheduleFromServer = true;
          await _prefs.setString('remote_schedule', jsonEncode(list));
        } else {
          _applySchedule(_bundledSchedule);
          scheduleFromServer = false;
          await _prefs.remove('remote_schedule');
        }
        notifyListeners();
      }
    } catch (_) { /* hors ligne : on garde le dernier calendrier connu */ }
    await rescheduleNotifications();
  }

  /// Administrateur : publie un nouveau calendrier pour tous les utilisateurs.
  /// [rows] null = revenir au calendrier d'origine de l'application.
  Future<void> publishSchedule(List<Map<String, dynamic>>? rows) async {
    final response = await patreon.adminPut('/v1/admin/schedule', {'schedule': rows});
    if (response.statusCode == 403) throw Exception(tr('admin_err_forbidden'));
    if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
    if (rows == null) {
      _applySchedule(_bundledSchedule);
      scheduleFromServer = false;
      await _prefs.remove('remote_schedule');
    } else {
      _applySchedule(rows);
      scheduleFromServer = true;
      await _prefs.setString('remote_schedule', jsonEncode(rows));
    }
    notifyListeners();
    await rescheduleNotifications();
  }

  // ----- Notifications -----
  Future<void> rescheduleNotifications() async {
    if (!releaseNotifications) {
      await NotificationService.cancelAll();
      return;
    }
    await NotificationService.scheduleReleases(
      rows: releaseScheduleRows,
      title: tr('notif_release_title'),
      body: (n) => tr('notif_release_body', {'n': n}),
    );
  }

  /// Au premier lancement, demande une seule fois l'autorisation de notifier.
  Future<void> askNotificationPermissionOnce() async {
    if (_prefs.getBool('notif_permission_asked') == true) return;
    await _prefs.setBool('notif_permission_asked', true);
    if (releaseNotifications) {
      await NotificationService.requestPermission();
      await rescheduleNotifications();
    }
  }

  Future<void> setReleaseNotifications(bool v) async {
    releaseNotifications = v;
    await _prefs.setBool('release_notifications', v);
    notifyListeners();
    if (v) await NotificationService.requestPermission();
    await rescheduleNotifications();
  }

  // ----- Nouvelles sorties depuis la dernière visite -----
  /// Fiches sorties depuis le dernier lot vu (null s'il n'y a rien de nouveau).
  List<Event>? unseenReleases() {
    final now = DateTime.now();
    final released = releaseScheduleRows.where((row) {
      final d = DateTime.tryParse(row['releaseDate'] as String? ?? '');
      return d != null && !now.isBefore(DateTime(d.year, d.month, d.day, 10));
    }).toList();
    if (released.isEmpty) return null;
    final latest = released.last['releaseDate'] as String;
    final seen = _prefs.getString('last_seen_release');
    if (seen == null) {
      // Première ouverture : on ne signale pas d'anciennes sorties.
      _prefs.setString('last_seen_release', latest);
      return null;
    }
    if (seen.compareTo(latest) >= 0) return null;
    final ids = released.where((r) => (r['releaseDate'] as String).compareTo(seen) > 0)
        .expand((r) => (r['eventIds'] as List).cast<String>());
    return ids.map(repo.event).whereType<Event>().toList();
  }

  void markReleasesSeen() {
    if (releaseScheduleRows.isEmpty) return;
    final now = DateTime.now();
    final released = releaseScheduleRows.where((row) {
      final d = DateTime.tryParse(row['releaseDate'] as String? ?? '');
      return d != null && !now.isBefore(DateTime(d.year, d.month, d.day, 10));
    });
    if (released.isNotEmpty) _prefs.setString('last_seen_release', released.last['releaseDate'] as String);
  }

  // ----- Administration -----
  bool get isAdmin => patreon.isAdmin;

  void setAdminPreview(bool v) {
    adminPreview = v;
    _prefs.setBool('admin_preview', v);
    notifyListeners();
  }

  /// Verrous de sortie levés : mode debug, ou administrateur avec l'aperçu activé.
  bool get _previewAll => (kDebugMode && debugAdminPreview) || (isAdmin && adminPreview);

  // ----- Premium -----
  bool get isPremium => patreon.premium || (kDebugMode && (debugPremium || debugAdminPreview));

  bool hasEntitlement(String code) =>
      patreon.entitlements.contains(code) ||
      (kDebugMode && (debugPremium || debugAdminPreview));

  bool isWaitingForRelease(String eventId) {
    if (_previewAll) return false;
    final release = scheduledEventDates[eventId];
    return release != null && DateTime.now().isBefore(release);
  }

  bool _hasReleasedRelatedEvent(Iterable<Event> events) =>
      events.isEmpty || events.any((event) => !isWaitingForRelease(event.id));

  bool canOpenEvent(Event e) =>
      !isWaitingForRelease(e.id) && (hasEntitlement('events') || (repo.period(e.periodId)?.free ?? false));

  bool canOpenPerson(Person p) =>
      _hasReleasedRelatedEvent(repo.eventsOfPerson(p.id)) && (hasEntitlement('biographies') || p.free);

  bool canOpenPlace(Place p) =>
      _hasReleasedRelatedEvent(repo.eventsOfPlace(p.id)) && (hasEntitlement('map') || p.free);

  bool periodUnlocked(Period p) => hasEntitlement('events') || p.free;

  void setDebugAdminPreview(bool v) {
    debugAdminPreview = kDebugMode && v;
    _prefs.setBool('debug_admin_preview', debugAdminPreview);
    notifyListeners();
  }

  void setDebugPremium(bool v) {
    debugPremium = kDebugMode && v;
    _prefs.setBool('debug_premium_preview', debugPremium);
    notifyListeners();
  }

  // ----- Lecture -----
  Event? get lastEvent => history.isEmpty ? null : repo.event(history.first);

  List<Event> get latestReleasedEvents {
    final now = DateTime.now();
    final releasedRows = releaseScheduleRows.where((row) {
      final parsed = DateTime.parse(row['releaseDate'] as String);
      return !now.isBefore(DateTime(parsed.year, parsed.month, parsed.day, 10));
    }).toList();
    final ids = releasedRows.isEmpty
        ? const ['birth_prophet', 'abdullah_death', 'halimah_nursing', 'chest_opening', 'aminah_death']
        : (releasedRows.last['eventIds'] as List).cast<String>();
    return ids.map(repo.event).whereType<Event>().toList();
  }
  int get readCount => repo.events.where((e) => read.contains(e.id)).length;

  double progress(String periodId) {
    final list = repo.eventsOfPeriod(periodId);
    if (list.isEmpty) return 0;
    return list.where((e) => read.contains(e.id)).length / list.length;
  }

  void visit(String id) {
    history.remove(id);
    history.insert(0, id);
    if (history.length > 15) history = history.sublist(0, 15);
    _prefs.setStringList('history', history);
    notifyListeners();
  }

  void toggleRead(String id) {
    read.contains(id) ? read.remove(id) : read.add(id);
    _prefs.setStringList('read', read.toList());
    notifyListeners();
  }

  void toggleFavorite(String id) {
    favorites.contains(id) ? favorites.remove(id) : favorites.add(id);
    _prefs.setStringList('favorites', favorites.toList());
    notifyListeners();
  }

  void resetProgress() {
    read.clear();
    history.clear();
    _prefs.setStringList('read', []);
    _prefs.setStringList('history', []);
    notifyListeners();
  }

  // ----- Bibliothèque : reprise de lecture -----
  String? bookPosition(String bookId) => bookPositions[bookId];

  Future<void> saveBookPosition(String bookId, String passageId) async {
    bookPositions[bookId] = passageId;
    await _prefs.setString('book_position_$bookId', passageId);
    notifyListeners();
  }

  // ----- Préférences -----
  Future<void> setLang(String l) async {
    if (l == lang) return;
    lang = l;
    Strings.lang = l;
    _prefs.setString('lang', l);
    repo = await Repository.load(lang: l);
    notifyListeners();
  }

  void setThemeMode(ThemeMode m) {
    themeMode = m;
    _prefs.setInt('theme', m.index);
    notifyListeners();
  }

  void setTextScale(double v) {
    textScale = v;
    _prefs.setDouble('scale', v);
    notifyListeners();
  }
}
