import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tl_core/tl_core.dart';

/// Service « En ligne » : garde l'application vivante quand le livreur est en
/// ligne, même écran éteint ou application en arrière-plan, pour qu'il reçoive
/// une notification à chaque nouvelle commande et que sa position reste à jour.
/// (Gratuit : pas besoin de Cloud Functions / offre Blaze.)
class OnlineService {
  static bool _inited = false;

  static void _init() {
    if (_inited) return;
    _inited = true;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'limdina_express_online',
        channelName: 'Limdina Express – en ligne',
        channelDescription: 'Reste connecté pour recevoir les commandes',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(20000),
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  static Future<bool> get running => FlutterForegroundTask.isRunningService;

  static Future<void> start() async {
    try {
      _init();
      if (await FlutterForegroundTask.isRunningService) return;
      await FlutterForegroundTask.startService(
        notificationTitle: tr('Limdina Express · إنتي في الخدمة', 'Limdina Express · Tu es en ligne'),
        notificationText: tr('توصلك نوتيفيكاسيون كي تجي كوموند جديدة', 'Tu seras prévenu à chaque nouvelle commande'),
        callback: onlineServiceCallback,
      );
    } catch (_) {}
  }

  static Future<void> stop() async {
    try {
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (_) {}
  }
}

@pragma('vm:entry-point')
void onlineServiceCallback() {
  FlutterForegroundTask.setTaskHandler(_OnlineHandler());
}

class _OnlineHandler extends TaskHandler {
  TaxiRepo? _repo;
  String? _uid;
  Driver? _driver;
  String? _activeRideId;
  Set<String>? _seen;
  final _subs = <StreamSubscription>[];

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('tl_driver');
      if (raw != null) {
        final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        L.lang = '${m['lang'] ?? 'ar'}';
      }
    } catch (_) {}
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: TaxiFirebase.options);
      }
      await Notifier.init(askPermission: false);
      _uid = FirebaseAuth.instance.currentUser?.uid;
      if (_uid == null) return;
      final repo = _repo = TaxiRepo();
      _subs.add(repo.watchDriver(_uid!).listen((d) {
        _driver = d;
        if (d == null || !d.online || d.status != DriverStatus.approved) {
          FlutterForegroundTask.stopService();
        }
      }, onError: (_) {}));
      _subs.add(repo.watchDriverRides(_uid!).listen((rides) {
        String? active;
        for (final r in rides) {
          if (r.status.isActive) {
            active = r.id;
            break;
          }
        }
        _activeRideId = active;
      }, onError: (_) {}));
      _subs.add(repo.watchOpenRides().listen(_onOpenRides, onError: (_) {}));
    } catch (_) {}
  }

  void _onOpenRides(List<Ride> rides) {
    final ids = rides.map((r) => r.id).toSet();
    final seen = _seen;
    _seen = {...?seen, ...ids};
    final d = _driver;
    if (seen == null || d == null || !d.online || _activeRideId != null) return;
    for (final r in rides) {
      if (seen.contains(r.id) || !d.canTake(r)) continue;
      final from = r.pickupLabel.isEmpty ? tr('حريف', 'client') : r.pickupLabel;
      final to = r.destLabel.isEmpty ? '' : r.destLabel;
      Notifier.show(
        tr('كوموند جديدة · ${money(r.price)}', 'Nouvelle commande · ${money(r.price)}'),
        tr('${r.serviceLabel}: $from ← $to (${r.distanceKm} كم)', '${r.serviceLabel} : $from → $to (${r.distanceKm} km)'),
        id: r.id.hashCode & 0x7fffffff,
      );
    }
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    _sendPosition();
  }

  Future<void> _sendPosition() async {
    final repo = _repo, uid = _uid;
    if (repo == null || uid == null) return;
    try {
      final p = await currentPosition();
      if (p != null) await repo.updateDriverPosition(uid, p, rideId: _activeRideId);
    } catch (_) {}
  }

  @override
  Future<void> onDestroy(DateTime timestamp) async {
    for (final s in _subs) {
      await s.cancel();
    }
  }
}
