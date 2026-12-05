import 'dart:convert';
import 'package:flutter/services.dart';
import 'models.dart';

class Repository {
  final List<Period> periods;
  final List<Event> events;
  final List<Person> persons;
  final List<Place> places;
  final List<Source> sources;
  final List<Book> books;
  final List<BookPassage> bookPassages;
  final List<Map<String, dynamic>> eventEvidence;
  final Map<String, List<QuizQuestion>> quizzes;

  Repository(this.periods, this.events, this.persons, this.places, this.sources, this.books, this.bookPassages, this.eventEvidence,
      [this.quizzes = const {}]);

  /// Quiz de l'événement (liste vide si aucun quiz n'est prévu pour lui).
  List<QuizQuestion> quizFor(String eventId) => quizzes[eventId] ?? const [];

  static Future<List<dynamic>> _list(String f) async =>
      jsonDecode(await rootBundle.loadString('assets/data/$f')) as List<dynamic>;

  /// Traductions : assets/data/i18n/<lang>/<fichier>, avec repli sur le français.
  static Future<Map<String, dynamic>> _tr(String lang, String f) async {
    for (final l in [lang, 'fr']) {
      try {
        return jsonDecode(await rootBundle.loadString('assets/data/i18n/$l/$f'))
            as Map<String, dynamic>;
      } catch (_) {}
    }
    return {};
  }

  static Future<List<Map<String, dynamic>>> _merged(String f, String lang) async {
    final base = await _list(f);
    final tr = await _tr(lang, f);
    return base.map((x) {
      final m = Map<String, dynamic>.from(x as Map);
      final t = tr[m['id']];
      if (t is Map) m.addAll(Map<String, dynamic>.from(t));
      return m;
    }).toList();
  }

  /// Liste des fichiers embarqués dans l'application (null si la liste est illisible :
  /// on suppose alors que tout est présent, comme avant).
  static Future<Set<String>?> _assetList() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      return manifest.listAssets().toSet();
    } catch (_) {
      return null;
    }
  }

  static Future<Repository> load({String lang = 'fr'}) async {
    final p = await _merged('periods.json', lang);
    final e = await _merged('events.json', lang);
    final pe = await _merged('persons.json', lang);
    final pl = await _merged('places.json', lang);
    final s = await _merged('sources.json', lang);
    final b = await _merged('books.json', lang);
    // Recueils (Coran, hadiths) : présents seulement si tools/import_corpora.py a été lancé
    // avant le build. Sinon le livre reste visible comme fiche, sans bouton de lecture.
    final assets = await _assetList();
    for (final m in b) {
      final av = m['availability'];
      final path = av == 'quran_import_required'
          ? 'assets/data/quran_ar.json'
          : (av == 'hadith_import_required' ? 'assets/data/hadith/${m['id']}.json' : null);
      if (path != null && assets != null && !assets.contains(path)) m['availability'] = 'metadata_only';
    }
    final bp = await _list('book_passages.json');
    final evidence = await _list('event_evidence.json');
    final quizRaw = await _tr(lang, 'quizzes.json');
    final quizzes = <String, List<QuizQuestion>>{
      for (final entry in quizRaw.entries)
        if (entry.value is List)
          entry.key: (entry.value as List)
              .map((q) => QuizQuestion.fromJson(Map<String, dynamic>.from(q as Map)))
              .where((q) => q.options.length >= 2 && q.answer >= 0 && q.answer < q.options.length)
              .toList(),
    };
    return Repository(
      p.map(Period.fromJson).toList(),
      e.map(Event.fromJson).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      pe.map(Person.fromJson).toList(),
      pl.map(Place.fromJson).toList(),
      s.map(Source.fromJson).toList(),
      b.map(Book.fromJson).toList(),
      bp.map((x) => BookPassage.fromJson(Map<String, dynamic>.from(x as Map))).toList(),
      evidence.map((x) => Map<String, dynamic>.from(x as Map)).toList(),
      quizzes,
    );
  }

  Period? period(String id) {
    for (final x in periods) {
      if (x.id == id) return x;
    }
    return null;
  }

  Event? event(String id) {
    for (final x in events) {
      if (x.id == id) return x;
    }
    return null;
  }

  Person? person(String id) {
    for (final x in persons) {
      if (x.id == id) return x;
    }
    return null;
  }

  Place? place(String id) {
    for (final x in places) {
      if (x.id == id) return x;
    }
    return null;
  }

  Book? book(String id) {
    for (final x in books) {
      if (x.id == id) return x;
    }
    return null;
  }

  List<Map<String, dynamic>> evidenceForEvent(String eventId) =>
      eventEvidence.where((e) => e['eventId'] == eventId).toList();

  List<BookPassage> passagesForBook(String id) =>
      bookPassages.where((p) => p.bookId == id).toList();

  List<BookPassage> passagesForEvent(String eventId) =>
      bookPassages.where((p) => p.eventIds.contains(eventId)).toList();

  Source? source(String id) {
    for (final x in sources) {
      if (x.id == id) return x;
    }
    return null;
  }

  List<Event> eventsOfPeriod(String id) => events.where((e) => e.periodId == id).toList();
  List<Event> eventsOfPerson(String id) => events.where((e) => e.personIds.contains(id)).toList();
  List<Event> eventsOfPlace(String id) => events.where((e) => e.placeIds.contains(id)).toList();

  Event? neighbor(Event e, int delta) {
    final i = events.indexWhere((x) => x.id == e.id) + delta;
    return (i >= 0 && i < events.length) ? events[i] : null;
  }
}
