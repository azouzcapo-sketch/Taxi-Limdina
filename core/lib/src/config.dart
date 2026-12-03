import 'package:firebase_core/firebase_core.dart';
import 'models.dart';

class TaxiConfig {
  static const appName = 'Limdina Express';
  static const version = 'v2.6.0';

  /// Tarifs de départ. L'Admin les change ensuite depuis son application.
  static const defaults = TaxiSettings(
    adminPin: '0000',
    baseFare: 3.0,
    perKm: 0.8,
    minFare: 4.0,
    commissionPercent: 15,
  );

  /// Ville par défaut si le GPS ne répond pas (Tunis). [À CHANGER]
  static const defaultLat = 36.8065;
  static const defaultLng = 10.1815;

  /// Une demande sans livreur est annulée après ce délai.
  static const requestTimeout = Duration(minutes: 10);
  /// Région des Cloud Functions (paiement Konnect).
  static const functionsRegion = 'europe-west1';

  /// Préfixe des collections Firestore.
  static const prefix = 'le_';
}

/// Projet Firebase (créé sous le nom taxi-limdina) (valeurs de google-services.json).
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
