import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';
import 'i18n.dart';
import 'models.dart';
import 'notify.dart';
import 'repo.dart';
import 'theme.dart';

/// Données partagées par les écrans d'une application.
class TaxiApp extends ChangeNotifier {
  final TaxiRepo repo;
  String uid;
  TaxiSettings settings = TaxiConfig.defaults;
  Map<String, String> local = {};
  final String _prefsKey;

  TaxiApp(this.repo, this.uid, this._prefsKey);

  Future<void> start() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) local = Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {}
    L.lang = local['lang'] ?? 'ar';
    repo.watchSettings().listen((s) {
      settings = s;
      notifyListeners();
    }, onError: (_) {});
    notifyListeners();
  }

  /// Infos mémorisées sur le téléphone (nom, téléphone…).
  Future<void> saveLocal(Map<String, String> values) async {
    local = {...local, ...values};
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(local));
  }

  /// عربي / Français : toute l'interface se reconstruit.
  Future<void> setLang(String lang) async {
    L.lang = lang;
    await saveLocal({'lang': lang});
  }

  /// Après connexion / déconnexion d'un compte client.
  void setUid(String id) {
    uid = id;
    notifyListeners();
  }

  Future<void> clearLocal() async {
    local = {'lang': L.lang};
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(local));
  }
}

/// Démarre une des 3 applications.
Future<void> runTaxiApp({
  required String title,
  required String prefsKey,
  required Widget home,
  bool anonymous = true,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  String? error;
  TaxiRepo? repo;
  String uid = '';
  try {
    if (!TaxiFirebase.isConfigured) {
      throw StateError('Firebase pas encore configuré (lib/src/config.dart).');
    }
    await Firebase.initializeApp(options: TaxiFirebase.options);
    repo = TaxiRepo();
    if (anonymous) {
      // 2 essais : une connexion lente au premier lancement ne bloque plus l'app.
      try {
        uid = await repo.signIn().timeout(Duration(seconds: 30));
      } on TimeoutException {
        uid = await repo.signIn().timeout(Duration(seconds: 30));
      }
    } else {
      // Application client : connexion par e-mail, faite dans l'application.
      uid = repo.hasEmailUser ? (FirebaseAuth.instance.currentUser!.uid) : '';
      repo.uid = uid.isEmpty ? null : uid;
    }
  } catch (e) {
    error = e.toString();
  }
  if (repo == null || error != null) {
    runApp(_ErrorApp(
        title: title,
        error: error ?? 'Firebase',
        onRetry: () => runTaxiApp(title: title, prefsKey: prefsKey, home: home, anonymous: anonymous)));
    return;
  }
  final app = TaxiApp(repo, uid, prefsKey);
  await app.start();
  await Notifier.init();
  runApp(ChangeNotifierProvider.value(
    value: app,
    child: Consumer<TaxiApp>(
      builder: (context, a, _) => MaterialApp(
      // Changer de langue reconstruit toute l'application.
      key: ValueKey(L.lang),
      title: title,
      debugShowCheckedModeBanner: false,
      theme: taxiTheme(),
      locale: L.fr ? Locale('fr', 'FR') : Locale('ar', 'TN'),
      supportedLocales: [Locale('ar', 'TN'), Locale('fr', 'FR')],
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    ),
    ),
  ));
}

class _ErrorApp extends StatelessWidget {
  final String title;
  final String error;
  final VoidCallback onRetry;
  _ErrorApp({required this.title, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: title,
        debugShowCheckedModeBanner: false,
        theme: taxiTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: TC.black,
            body: SafeArea(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.wifi_off, color: TC.yellow, size: 56),
                    SizedBox(height: 16),
                    Text(tr('ما نجمناش نتّصلو بالسيرفور.\nثبّت في الإنترنت وانزل "عاود جرّب".', 'Impossible de joindre le serveur.\nVérifie internet et appuie sur « Réessayer ».'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 16)),
                    SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: onRetry,
                      icon: Icon(Icons.refresh),
                      label: Text(tr('عاود جرّب', 'Réessayer')),
                    ),
                    SizedBox(height: 16),
                    Text(TaxiConfig.version, style: TextStyle(color: TC.onDarkMuted)),
                    SizedBox(height: 8),
                    SelectableText(error.length > 300 ? error.substring(0, 300) : error,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(color: TC.yellow, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
