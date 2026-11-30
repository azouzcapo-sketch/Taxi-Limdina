import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notifications sur le téléphone (application ouverte ou en arrière-plan).
/// Pour recevoir des alertes application fermée, il faudra Firebase Cloud
/// Messaging + un serveur (Cloud Functions, offre payante Blaze).
class Notifier {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static int _id = 0;

  static Future<void> init() async {
    try {
      await _plugin.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ));
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {}
  }

  static Future<void> show(String title, String body) async {
    HapticFeedback.heavyImpact();
    if (!_ready) return;
    try {
      await _plugin.show(
        _id++ % 1000,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'taxi_limdina_events',
            'Taxi Limdina',
            channelDescription: 'Nouvelles courses et suivi',
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
      );
    } catch (_) {}
  }
}
