import 'package:firebase_core/firebase_core.dart';
import 'models.dart';

class TaxiConfig {
  static const appName = 'Taxi Limdina';

  /// Tarifs de départ. L'Admin les change ensuite depuis son application.
  static const defaults = TaxiSettings(
    adminPin: '0000',
    baseFare: 2.0,
    perKm: 0.9,
    minFare: 3.0,
    commissionPercent: 15,
  );

  /// Ville par défaut si le GPS ne répond pas (Tunis). [À CHANGER]
  static const defaultLat = 36.8065;
  static const defaultLng = 10.1815;

  /// Préfixe des collections Firestore.
  static const prefix = 'tl_';
}

/// Projet Firebase propre à Taxi Limdina (valeurs de google-services.json).
class TaxiFirebase {
  static const apiKey = 'A_REMPLIR';
  static const appId = 'A_REMPLIR';
  static const messagingSenderId = 'A_REMPLIR';
  static const projectId = 'A_REMPLIR';

  static bool get isConfigured => !apiKey.startsWith('A_REMPLIR');

  static const options = FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    storageBucket: '$projectId.firebasestorage.app',
  );
}
