import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'config.dart';
import 'models.dart';

/// Accès Firestore commun aux 3 applications Limdina Express.
///   le_config/settings  tarifs + code admin
///   le_drivers/{uid}    name, phone, plate, moto, status, online, position, seenAt
///   le_rides/{id}       client, pickup, dest, prix, statut, chauffeur, position chauffeur
class TaxiRepo {
  final _db = FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> _c(String n) =>
      _db.collection('${TaxiConfig.prefix}$n');

  String? uid;

  Future<String> signIn() async {
    final auth = FirebaseAuth.instance;
    final u = auth.currentUser ?? (await auth.signInAnonymously()).user!;
    uid = u.uid;
    return u.uid;
  }

  // ---------------- Comptes client (e-mail) ----------------
  /// Client connecté avec un e-mail (pas un compte anonyme).
  bool get hasEmailUser {
    final u = FirebaseAuth.instance.currentUser;
    return u != null && !u.isAnonymous && (u.email ?? '').isNotEmpty;
  }

  Future<String> signUpEmail({
    required String email,
    required String password,
    required String name,
    required String phone,
  }) async {
    final auth = FirebaseAuth.instance;
    if (auth.currentUser?.isAnonymous == true) await auth.signOut();
    final cred = await auth.createUserWithEmailAndPassword(email: email, password: password);
    final u = cred.user!;
    uid = u.uid;
    await u.updateDisplayName(name);
    try { await u.sendEmailVerification(); } catch (_) {}
    await _c('clients').doc(u.uid).set({
      'name': name,
      'phone': phone,
      'email': email,
      'createdAtMs': _now,
    });
    return u.uid;
  }

  Future<String> signInEmail(String email, String password) async {
    final auth = FirebaseAuth.instance;
    if (auth.currentUser?.isAnonymous == true) await auth.signOut();
    final cred = await auth.signInWithEmailAndPassword(email: email, password: password);
    uid = cred.user!.uid;
    return uid!;
  }

  /// Le client a-t-il confirmé son e-mail (lien reçu par e-mail) ?
  bool get emailVerified => FirebaseAuth.instance.currentUser?.emailVerified ?? false;

  /// Relit le compte chez Firebase (après un clic sur le lien de confirmation).
  Future<bool> reloadEmailVerified() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return false;
    await u.reload();
    return FirebaseAuth.instance.currentUser?.emailVerified ?? false;
  }

  Future<void> sendEmailVerification() async =>
      FirebaseAuth.instance.currentUser?.sendEmailVerification();

  Future<void> resetPassword(String email) =>
      FirebaseAuth.instance.sendPasswordResetEmail(email: email);

  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
    uid = null;
  }

  /// Profil du client (nom, téléphone), enregistré à l'inscription.
  Future<Map<String, String>> clientProfile(String id) async {
    final d = await _c('clients').doc(id).get();
    final m = d.data() ?? const {};
    return {
      'name': '${m['name'] ?? FirebaseAuth.instance.currentUser?.displayName ?? ''}',
      'phone': '${m['phone'] ?? ''}',
      'email': '${m['email'] ?? FirebaseAuth.instance.currentUser?.email ?? ''}',
    };
  }

  Future<void> updateClientProfile(String id, {required String name, required String phone}) =>
      _c('clients').doc(id).set({'name': name, 'phone': phone}, SetOptions(merge: true));

  int get _now => DateTime.now().millisecondsSinceEpoch;

  // ---------------- Réglages ----------------
  Stream<TaxiSettings> watchSettings() => _c('config').doc('settings').snapshots().map(
      (d) => TaxiSettings.fromMap(d.data(), TaxiConfig.defaults));

  /// Le code admin est rangé à part (tl_secret), jamais lisible par les clients.
  Future<void> saveSettings(TaxiSettings s) async {
    final b = _db.batch();
    b.set(_c('config').doc('settings'), s.toMap()..remove('adminPin'));
    b.set(_c('secret').doc('admin'), {'pin': s.adminPin});
    await b.commit();
  }

  Future<String> currentAdminPin() async {
    final d = await _c('secret').doc('admin').get();
    return '${d.data()?['pin'] ?? TaxiConfig.defaults.adminPin}';
  }

  /// Connexion admin : les règles Firestore vérifient le code.
  /// Renvoie false si le code est faux.
  Future<bool> adminLogin(String pin, {String? legacyPin}) async {
    // Tant que les règles de sécurité ne sont pas publiées, on vérifie ici.
    try {
      final d = await _c('secret').doc('admin').get();
      final expected = '${d.data()?['pin'] ?? legacyPin ?? TaxiConfig.defaults.adminPin}';
      if (pin != expected) return false;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }
    try {
      await _c('admins').doc(uid).set({'pin': pin, 'atMs': _now});
      return true;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return false;
      rethrow;
    }
  }

  // ---------------- Chauffeurs ----------------
  Future<void> registerDriver({
    required String name,
    required String phone,
    required String plate,
    required String moto,
    Vehicle vehicle = Vehicle.moto,
    String taxiLicense = '',
  }) async {
    final ref = _c('drivers').doc(uid);
    final exists = (await ref.get()).exists;
    await ref.set({
      'name': name,
      'phone': phone,
      'plate': plate,
      'moto': moto,
      'vehicle': vehicle.name,
      'taxiLicense': taxiLicense,
      if (!exists) 'status': DriverStatus.pending.name,
      if (!exists) 'online': false,
      'seenAt': _now,
    }, SetOptions(merge: true));
  }

  Stream<Driver?> watchDriver(String id) => _c('drivers').doc(id).snapshots().map(
      (d) => d.data() == null ? null : Driver.fromMap(d.id, d.data()!));

  Stream<List<Client>> watchClients() => _c('clients').snapshots().map((q) =>
      q.docs.map((d) => Client.fromMap(d.id, d.data())).where((c) => !c.deleted).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  /// null = compte supprimé par l'admin.
  Stream<Client?> watchClient(String id) => _c('clients').doc(id).snapshots().map(
      (d) => d.data() == null ? null : Client.fromMap(d.id, d.data()!));

  Future<void> setClientBlocked(String id, bool blocked) =>
      _c('clients').doc(id).update({'blocked': blocked});

  /// Supprime le profil : le client ne peut plus utiliser l'application.
  /// (Son e-mail reste dans Firebase Authentication tant qu'on ne l'y supprime pas.)
  /// Le profil est marqué supprimé (et bloqué) pour que le compte e-mail
  /// ne puisse pas revenir en se reconnectant.
  Future<void> deleteClient(String id) =>
      _c('clients').doc(id).update({'deleted': true, 'blocked': true});

  /// Le client supprime lui-même son compte (exigence Google Play) :
  /// mot de passe redemandé, données personnelles effacées, compte e-mail supprimé.
  Future<void> deleteMyAccount(String password) async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    await u.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: u.email ?? '', password: password));
    await _c('clients').doc(u.uid).set({
      'deleted': true,
      'blocked': true,
      'name': '',
      'phone': '',
      'email': '',
      'deletedAtMs': _now,
    }, SetOptions(merge: true));
    await u.delete();
    uid = null;
  }

  /// Crée le profil s'il manque (compte e-mail créé avant cette version).
  Future<void> ensureClientProfile(String id) async {
    final ref = _c('clients').doc(id);
    if ((await ref.get()).exists) return;
    final u = FirebaseAuth.instance.currentUser;
    await ref.set({
      'name': u?.displayName ?? '',
      'phone': '',
      'email': u?.email ?? '',
      'createdAtMs': _now,
    });
  }

  Future<void> deleteDriver(String id) => _c('drivers').doc(id).delete();

  Stream<List<Driver>> watchDrivers() => _c('drivers').snapshots().map((q) =>
      q.docs.map((d) => Driver.fromMap(d.id, d.data())).toList()
        ..sort((a, b) => a.status.index.compareTo(b.status.index)));

  Future<void> setDriverStatus(String id, DriverStatus s) => _c('drivers')
      .doc(id)
      .update({'status': s.name, if (s != DriverStatus.approved) 'online': false});

  Future<void> setOnline(String id, bool online, GeoPoint2? pos) =>
      _c('drivers').doc(id).update({
        'online': online,
        if (pos != null) 'position': pos.toMap(),
        'seenAt': _now,
      });

  Future<void> updateDriverPosition(String id, GeoPoint2 pos, {String? rideId}) async {
    final b = _db.batch();
    b.update(_c('drivers').doc(id), {'position': pos.toMap(), 'seenAt': _now});
    if (rideId != null) b.update(_c('rides').doc(rideId), {'driverPos': pos.toMap()});
    await b.commit();
  }

  // ---------------- Courses ----------------
  Future<String> requestRide(Ride r) async {
    final ref = await _c('rides').add(r.toNewMap());
    return ref.id;
  }

  Stream<Ride?> watchRide(String id) => _c('rides').doc(id).snapshots().map(
      (d) => d.data() == null ? null : Ride.fromMap(d.id, d.data()!));

  List<Ride> _sorted(QuerySnapshot<Map<String, dynamic>> q) =>
      q.docs.map((d) => Ride.fromMap(d.id, d.data())).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  Stream<List<Ride>> watchClientRides(String clientId) => _c('rides')
      .where('clientId', isEqualTo: clientId)
      .limit(100)
      .snapshots()
      .map(_sorted);

  Stream<List<Ride>> watchDriverRides(String driverId) => _c('rides')
      .where('driverId', isEqualTo: driverId)
      .limit(300)
      .snapshots()
      .map(_sorted);

  /// Demandes en attente (moins de 30 minutes).
  Stream<List<Ride>> watchOpenRides() => _c('rides')
      .where('status', isEqualTo: RideStatus.requested.name)
      .limit(50)
      .snapshots()
      .map((q) => _sorted(q)
          .where((r) =>
              !r.awaitingPayment &&
              DateTime.now().difference(r.openSince) <
              TaxiConfig.requestTimeout + const Duration(minutes: 1))
          .toList());

  Stream<List<Ride>> watchAllRides() => _c('rides')
      .orderBy('createdAtMs', descending: true)
      .limit(500)
      .snapshots()
      .map(_sorted);

  /// Le premier chauffeur qui accepte prend la course.
  Future<bool> acceptRide(String rideId, Driver d, GeoPoint2? pos) =>
      _db.runTransaction((tx) async {
        final ref = _c('rides').doc(rideId);
        final snap = await tx.get(ref);
        if (snap.data()?['status'] != RideStatus.requested.name) return false;
        tx.update(ref, {
          'status': RideStatus.accepted.name,
          'driverId': d.id,
          'driverName': d.name,
          'driverPhone': d.phone,
          'driverPlate': d.plate,
          if (d.rating != null) 'driverRating': double.parse(d.rating!.toStringAsFixed(1)),
          if (pos != null) 'driverPos': pos.toMap(),
          'acceptedAtMs': _now,
        });
        return true;
      });

  /// Fin de course : on garde la commission du moment pour les comptes.
  Future<void> completeRide(String rideId, double commissionPercent) =>
      _c('rides').doc(rideId).update({
        'status': RideStatus.completed.name,
        'completedAtMs': _now,
        'commissionPercent': commissionPercent,
      });

  Future<void> cancelRide(String rideId, String reason) =>
      _c('rides').doc(rideId).update({
        'status': RideStatus.cancelled.name,
        'cancelledAtMs': _now,
        'cancelReason': reason,
      });

  /// Note du client (1 à 5) : enregistrée sur la course et ajoutée au chauffeur.
  Future<void> rateRide(Ride r, int stars, String comment) async {
    final b = _db.batch();
    b.update(_c('rides').doc(r.id), {
      'rating': stars,
      if (comment.isNotEmpty) 'ratingComment': comment,
    });
    if (r.driverId != null) {
      b.update(_c('drivers').doc(r.driverId), {
        'ratingSum': FieldValue.increment(stars),
        'ratingCount': FieldValue.increment(1),
      });
    }
    await b.commit();
  }

  /// Achats : le livreur indique ce qu'il a payé au magasin.
  Future<void> setItemsCost(String rideId, double cost) =>
      _c('rides').doc(rideId).update({'itemsCost': cost});

  Future<void> deleteRide(String id) => _c('rides').doc(id).delete();

  /// Supprime plusieurs courses (par paquets de 400).
  Future<void> deleteRides(List<String> ids) async {
    for (var i = 0; i < ids.length; i += 400) {
      final b = _db.batch();
      for (final id in ids.skip(i).take(400)) {
        b.delete(_c('rides').doc(id));
      }
      await b.commit();
    }
  }

  Future<void> setRideStatus(String rideId, RideStatus s) => _c('rides')
      .doc(rideId)
      .update({'status': s.name, '${s.name}AtMs': _now});
}
