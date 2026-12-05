import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/config.dart';

/// Version publiée sur GitHub (dernière « Release »), relayée par le serveur.
class UpdateInfo {
  final String version;
  final String notes;
  final String downloadUrl;
  const UpdateInfo(this.version, this.notes, this.downloadUrl);
}

/// Vérifie s'il existe une version plus récente que celle installée.
class UpdateService {
  static const _lastCheckKey = 'update_last_check';
  static const _dismissedKey = 'update_dismissed_version';

  /// Compare deux versions « 1.2.3 » (un éventuel « v » et suffixe « +18 » sont ignorés).
  static int compare(String a, String b) {
    List<int> parts(String v) => v
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .split('-')
        .first
        .split('.')
        .map((x) => int.tryParse(x) ?? 0)
        .toList();
    final pa = parts(a), pb = parts(b);
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }

  /// [force] : ignore l'intervalle de 6 h et la version déjà refusée (bouton manuel).
  static Future<UpdateInfo?> check({bool force = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - (prefs.getInt(_lastCheckKey) ?? 0) < const Duration(hours: 6).inMilliseconds) return null;
    final response = await http
        .get(Uri.parse('${AppConfig.apiBase}/v1/app/latest'))
        .timeout(const Duration(seconds: 60));
    if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
    await prefs.setInt(_lastCheckKey, now);
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final version = data['version'] as String?;
    final url = data['download_url'] as String?;
    if (version == null || url == null || compare(version, AppConfig.version) <= 0) return null;
    if (!force && prefs.getString(_dismissedKey) == version) return null;
    return UpdateInfo(version, (data['notes'] as String?) ?? '', url);
  }

  static Future<void> dismiss(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dismissedKey, version);
  }

  static Future<void> download(UpdateInfo info) =>
      launchUrl(Uri.parse(info.downloadUrl), mode: LaunchMode.externalApplication);
}
