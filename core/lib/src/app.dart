import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';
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

  /// Après connexion / déconnexion d'un compte client.
  void setUid(String id) {
    uid = id;
    notifyListeners();
  }

  Future<void> clearLocal() async {
    local = {};
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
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
      uid = await repo.signIn().timeout(const Duration(seconds: 20));
    } else {
      // Application client : connexion par e-mail, faite dans l'application.
      uid = repo.hasEmailUser ? (FirebaseAuth.instance.currentUser!.uid) : '';
      repo.uid = uid.isEmpty ? null : uid;
    }
  } catch (e) {
    error = e.toString();
  }
  if (repo == null || error != null) {
    runApp(_ErrorApp(title: title, error: error ?? 'Firebase'));
    return;
  }
  final app = TaxiApp(repo, uid, prefsKey);
  await app.start();
  await Notifier.init();
  runApp(ChangeNotifierProvider.value(
    value: app,
    child: MaterialApp(
      title: title,
      debugShowCheckedModeBanner: false,
      theme: taxiTheme(),
      locale: const Locale('ar', 'TN'),
      supportedLocales: const [Locale('ar', 'TN'), Locale('fr', 'FR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    ),
  ));
}

class _ErrorApp extends StatelessWidget {
  final String title;
  final String error;
  const _ErrorApp({required this.title, required this.error});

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
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.wifi_off, color: TC.yellow, size: 56),
                    const SizedBox(height: 16),
                    const Text('ما نجمناش نتّصلو بالسيرفور.\nثبّت في الإنترنت، سكّر الـapplication وعاود حلّها.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 16)),
                    const SizedBox(height: 16),
                    const Text(TaxiConfig.version, style: TextStyle(color: TC.onDarkMuted)),
                    const SizedBox(height: 8),
                    SelectableText(error.length > 300 ? error.substring(0, 300) : error,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(color: TC.yellow, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
