import 'package:flutter/foundation.dart' show kIsWeb;

/// Réglages de publication de Seerah Timeline.
/// Chaque valeur peut être remplacée au build avec --dart-define=NOM=valeur.
class AppConfig {
  static const version = '1.0.0';

  /// Canal de distribution. Build Play Store :
  ///   flutter build appbundle --release --dart-define=DISTRIBUTION=play
  /// En mode Play : pas de vérification de mise à jour GitHub (Play s'en charge),
  /// pas de prix ni de bouton « Devenir membre » (règles de paiement Google Play) :
  /// l'app est « consultation seule », on peut seulement connecter un compte existant.
  static const distribution = String.fromEnvironment('DISTRIBUTION', defaultValue: 'github');
  static const isPlayStore = distribution == 'play';

  /// Version navigateur (flutter build web).
  static const isWeb = kIsWeb;

  /// Pas de vérification de mise à jour GitHub : Play s'en charge, et la
  /// version web est toujours la dernière publiée.
  static const noSelfUpdate = isPlayStore || isWeb;

  /// Serveur qui vérifie les abonnements Patreon (aucun secret ici).
  static const apiBase = String.fromEnvironment(
    'PATREON_API_BASE_URL',
    defaultValue: 'https://seerah-patreon-api.onrender.com',
  );

  /// Page des abonnements Patreon du projet (bouton « Devenir membre »).
  static const patreonPage = String.fromEnvironment(
    'PATREON_PAGE_URL',
    defaultValue: 'https://www.patreon.com/TheLastMessage/membership',
  );

  /// Politique de confidentialité, servie par le backend.
  static const privacyUrl = String.fromEnvironment(
    'PRIVACY_URL',
    defaultValue: 'https://seerah-patreon-api.onrender.com/privacy',
  );
}
