import 'package:firebase_core/firebase_core.dart';
import 'models.dart';

class TaxiConfig {
  static const appName = 'Taxi Limdina';
  static const version = 'v1.1.1';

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

  /// Une demande sans chauffeur est annulée après ce délai.
  static const requestTimeout = Duration(minutes: 5);

  /// Préfixe des collections Firestore.
  static const prefix = 'tl_';
}

/// Projet Firebase propre à Taxi Limdina (valeurs de google-services.json).
class TaxiFirebase {
  static const apiKey = 'AIzaSyDPIya4khFs0dUNWBYRbtTsHt0aEcwvbv4';
  static const appId = '1:491638869996:android:0459af84996e07d9833ac9';
  static const messagingSenderId = '491638869996';
  static const projectId = 'taxi-limdina';

  static bool get isConfigured => !apiKey.startsWith('A_REMPLIR');

  static const options = FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    storageBucket: '$projectId.firebasestorage.app',
  );
}
