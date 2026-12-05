import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Notifications locales des sorties de nouvelles fiches.
///
/// Les dates de sortie sont connues à l'avance (calendrier éditorial) : chaque
/// sortie est programmée sur le téléphone, sans serveur de notifications.
/// Version du plugin fixée à 18.0.1 (API à paramètres positionnels).
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'releases',
      'Nouvelles fiches',
      channelDescription: 'Sorties hebdomadaires de nouvelles fiches de la Sîra',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  );

  static Future<void> init() async {
    if (!supported || _ready) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notifications indisponibles : $e');
    }
  }

  /// Android 13+ : demande l'autorisation d'afficher des notifications.
  static Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Programme une notification à 10 h (heure du téléphone) pour chaque sortie à venir.
  static Future<int> scheduleReleases({
    required List<Map<String, dynamic>> rows,
    required String title,
    required String Function(int count) body,
  }) async {
    if (!supported) return 0;
    await init();
    if (!_ready) return 0;
    var scheduled = 0;
    try {
      await _plugin.cancelAll();
      final now = DateTime.now();
      for (var i = 0; i < rows.length; i++) {
        final parsed = DateTime.tryParse(rows[i]['releaseDate']?.toString() ?? '');
        if (parsed == null) continue;
        final local = DateTime(parsed.year, parsed.month, parsed.day, 10);
        if (!local.isAfter(now)) continue;
        final count = (rows[i]['eventIds'] as List?)?.length ?? 0;
        await _plugin.zonedSchedule(
          1000 + i,
          title,
          body(count),
          tz.TZDateTime.from(local, tz.UTC),
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        );
        scheduled++;
      }
    } catch (e) {
      debugPrint('Programmation des notifications impossible : $e');
    }
    return scheduled;
  }

  static Future<void> cancelAll() async {
    if (!supported || !_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }

  /// Notification immédiate, pour tester depuis l'écran d'administration.
  static Future<void> showTest(String title, String body) async {
    if (!supported) return;
    await init();
    if (!_ready) return;
    try {
      await _plugin.show(999, title, body, _details);
    } catch (e) {
      debugPrint('Notification de test impossible : $e');
    }
  }
}
