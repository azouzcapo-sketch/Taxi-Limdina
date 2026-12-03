import 'i18n.dart';

class GeoPoint2 {
  final double lat;
  final double lng;
  const GeoPoint2(this.lat, this.lng);

  Map<String, Object?> toMap() => {'lat': lat, 'lng': lng};
  static GeoPoint2? fromMap(Object? m) {
    if (m is! Map) return null;
    final lat = (m['lat'] as num?)?.toDouble();
    final lng = (m['lng'] as num?)?.toDouble();
    return (lat == null || lng == null) ? null : GeoPoint2(lat, lng);
  }
}

class TaxiSettings {
  final String adminPin;
  // Livraison (colis et achats)
  final double baseFare;
  final double perKm;
  final double minFare;
  // Taxi (voiture)
  final double rideBase;
  final double ridePerKm;
  final double rideMin;
  final double commissionPercent;
  // Services ouverts aux clients
  final bool parcelOn;
  final bool errandOn;
  final bool rideOn;
  /// Taxi moto : fermé par défaut. Le transport de personnes à moto n'est pas
  /// autorisé en Tunisie sans autorisation du ministère du Transport.
  final bool motoRideOn;
  /// Paiement par carte (Konnect). Ne l'activer qu'après avoir déployé les
  /// Cloud Functions et saisi les clés Konnect (voir functions/README.md).
  final bool cardPaymentOn;
  const TaxiSettings({
    required this.adminPin,
    required this.baseFare,
    required this.perKm,
    required this.minFare,
    required this.commissionPercent,
    this.rideBase = 2.5,
    this.ridePerKm = 1.0,
    this.rideMin = 4.0,
    this.parcelOn = true,
    this.errandOn = true,
    this.rideOn = true,
    this.motoRideOn = false,
    this.cardPaymentOn = false,
  });

  /// « Achète et apporte » se paie uniquement par carte : le service reste
  /// fermé tant que le paiement par carte n'est pas actif.
  bool get errandAvailable => errandOn && cardPaymentOn;

  bool isOn(OrderKind k) => switch (k) {
        OrderKind.parcel => parcelOn,
        OrderKind.errand => errandAvailable,
        OrderKind.ride => rideOn || motoRideOn,
      };

  /// Le taxi moto suit les tarifs de livraison moto ; le taxi voiture, les siens.
  double priceFor(double km, [OrderKind kind = OrderKind.parcel, bool moto = false]) {
    final ride = kind == OrderKind.ride && !moto;
    final p = (ride ? rideBase : baseFare) + (ride ? ridePerKm : perKm) * km;
    final min = ride ? rideMin : minFare;
    final v = p < min ? min : p;
    return (v * 2).ceil() / 2; // arrondi au demi-dinar
  }

  double driverShare(double price) => price * (1 - commissionPercent / 100);

  Map<String, Object?> toMap() => {
        'adminPin': adminPin,
        'baseFare': baseFare,
        'perKm': perKm,
        'minFare': minFare,
        'rideBase': rideBase,
        'ridePerKm': ridePerKm,
        'rideMin': rideMin,
        'commissionPercent': commissionPercent,
        'parcelOn': parcelOn,
        'errandOn': errandOn,
        'rideOn': rideOn,
        'motoRideOn': motoRideOn,
        'cardPaymentOn': cardPaymentOn,
      };

  static TaxiSettings fromMap(Map<String, dynamic>? m, TaxiSettings d) {
    if (m == null) return d;
    double n(String k, double def) => (m[k] as num?)?.toDouble() ?? def;
    bool b(String k, bool def) => (m[k] as bool?) ?? def;
    return TaxiSettings(
      adminPin: (m['adminPin'] as String?) ?? d.adminPin,
      baseFare: n('baseFare', d.baseFare),
      perKm: n('perKm', d.perKm),
      minFare: n('minFare', d.minFare),
      rideBase: n('rideBase', d.rideBase),
      ridePerKm: n('ridePerKm', d.ridePerKm),
      rideMin: n('rideMin', d.rideMin),
      commissionPercent: n('commissionPercent', d.commissionPercent),
      parcelOn: b('parcelOn', d.parcelOn),
      errandOn: b('errandOn', d.errandOn),
      rideOn: b('rideOn', d.rideOn),
      motoRideOn: b('motoRideOn', d.motoRideOn),
      cardPaymentOn: b('cardPaymentOn', d.cardPaymentOn),
    );
  }
}

/// Compte client (inscription par e-mail).
class Client {
  final String id;
  final String name;
  final String phone;
  final String email;
  final DateTime createdAt;
  final bool blocked;
  final bool deleted;
  const Client({
    required this.id,
    required this.name,
    required this.phone,
    required this.email,
    required this.createdAt,
    this.blocked = false,
    this.deleted = false,
  });

  static Client fromMap(String id, Map<String, dynamic> m) => Client(
        id: id,
        name: '${m['name'] ?? ''}',
        phone: '${m['phone'] ?? ''}',
        email: '${m['email'] ?? ''}',
        createdAt: DateTime.fromMillisecondsSinceEpoch((m['createdAtMs'] as num?)?.toInt() ?? 0),
        blocked: m['blocked'] == true,
        deleted: m['deleted'] == true,
      );
}

enum DriverStatus { pending, approved, blocked }

class Driver {
  final String id;
  final String name;
  final String phone;
  final String plate;
  final String moto;
  final DriverStatus status;
  final bool online;
  final GeoPoint2? position;
  final DateTime? seenAt;
  final double ratingSum;
  final int ratingCount;
  final Vehicle vehicle;
  final String taxiLicense;
  const Driver({
    required this.id,
    required this.name,
    required this.phone,
    required this.plate,
    required this.moto,
    this.status = DriverStatus.pending,
    this.online = false,
    this.position,
    this.seenAt,
    this.ratingSum = 0,
    this.ratingCount = 0,
    this.vehicle = Vehicle.moto,
    this.taxiLicense = '',
  });

  /// Un taxi (voiture) fait aussi les livraisons ; une moto, seulement les livraisons.
  bool canDo(OrderKind k, {bool motoRide = false}) =>
      k.isDelivery || (k == OrderKind.ride && (motoRide ? vehicle == Vehicle.moto : vehicle == Vehicle.car));
  bool canTake(Ride r) => !r.awaitingPayment && canDo(r.kind, motoRide: r.motoRide);
  String get vehicleLabel => vehicle == Vehicle.car ? tr('تاكسي', 'Taxi') : tr('موتو', 'Moto');

  double? get rating => ratingCount == 0 ? null : ratingSum / ratingCount;
  String get ratingLabel =>
      rating == null ? tr('جديد', 'Nouveau') : '★ ${rating!.toStringAsFixed(1)} ($ratingCount)';

  static Driver fromMap(String id, Map<String, dynamic> m) => Driver(
        id: id,
        name: m['name'] ?? '',
        phone: m['phone'] ?? '',
        plate: m['plate'] ?? '',
        moto: m['moto'] ?? '',
        status: DriverStatus.values.firstWhere((s) => s.name == m['status'],
            orElse: () => DriverStatus.pending),
        online: m['online'] ?? false,
        position: GeoPoint2.fromMap(m['position']),
        seenAt: (m['seenAt'] as num?) == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch((m['seenAt'] as num).toInt()),
        ratingSum: (m['ratingSum'] as num?)?.toDouble() ?? 0,
        ratingCount: (m['ratingCount'] as num?)?.toInt() ?? 0,
        vehicle: m['vehicle'] == 'car' ? Vehicle.car : Vehicle.moto,
        taxiLicense: '${m['taxiLicense'] ?? ''}',
      );
}

/// Trois services : envoyer un colis, faire acheter, ou un taxi (voiture).
enum OrderKind { parcel, errand, ride }

extension OrderKindX on OrderKind {
  String get label => switch (this) {
        OrderKind.parcel => tr('بعث حاجة', 'Envoyer un colis'),
        OrderKind.errand => tr('شري وجيب', 'Courses à domicile'),
        OrderKind.ride => tr('تاكسي', 'Taxi'),
      };
  bool get isDelivery => this != OrderKind.ride;
}

extension RideKindLabel on Ride {
  String get serviceLabel =>
      kind == OrderKind.ride ? (motoRide ? tr('تاكسي موتو', 'Taxi moto') : tr('تاكسي', 'Taxi')) : kind.label;
}

OrderKind orderKindFrom(Object? v) => switch (v) {
      'errand' => OrderKind.errand,
      'ride' => OrderKind.ride,
      _ => OrderKind.parcel,
    };

/// Véhicule du livreur / chauffeur.
enum Vehicle { moto, car }

/// Statut d'une livraison (nom de classe historique : Ride).
enum RideStatus { requested, accepted, arrived, started, completed, cancelled }

extension RideStatusX on RideStatus {
  String get label => switch (this) {
        RideStatus.requested => tr('نلوّجو على ليفرور…', 'On cherche un livreur…'),
        RideStatus.accepted => tr('الليفرور ماشي لبلاصة الأخذ', 'Le livreur va au point de retrait'),
        RideStatus.arrived => tr('الليفرور وصل لبلاصة الأخذ', 'Le livreur est au point de retrait'),
        RideStatus.started => tr('الكوموند في الطريق ليك', 'Ta commande est en route'),
        RideStatus.completed => tr('توصلت ✓', 'Livrée ✓'),
        RideStatus.cancelled => tr('الكوموند تلغات', 'Commande annulée'),
      };
  String get short => switch (this) {
        RideStatus.requested => tr('تستنّى', 'En attente'),
        RideStatus.accepted => tr('مقبولة', 'Acceptée'),
        RideStatus.arrived => tr('عند الأخذ', 'Au retrait'),
        RideStatus.started => tr('في الطريق', 'En route'),
        RideStatus.completed => tr('توصلت', 'Livrée'),
        RideStatus.cancelled => tr('تلغات', 'Annulée'),
      };
  bool get isActive =>
      this == RideStatus.requested ||
      this == RideStatus.accepted ||
      this == RideStatus.arrived ||
      this == RideStatus.started;
}

class Ride {
  final String id;
  final String clientId;
  final String clientName;
  final String clientPhone;
  final GeoPoint2 pickup;
  final String pickupLabel;
  final GeoPoint2 dest;
  final String destLabel;
  final double distanceKm;
  final double price;
  final RideStatus status;
  final String? driverId;
  final String? driverName;
  final String? driverPhone;
  final String? driverPlate;
  final GeoPoint2? driverPos;
  final DateTime createdAt;
  /// Commission enregistrée à la fin de la course (null = anciennes courses).
  final double? commissionPercent;
  final int? rating;
  final String? ratingComment;
  final String? cancelReason;
  final double? driverRating;
  final DateTime? completedAt;
  final OrderKind kind;
  /// Quoi transporter, ou liste des achats.
  final String item;
  /// Destinataire (colis), si ce n'est pas le client.
  final String recipientName;
  final String recipientPhone;
  /// Achats : plafond donné par le client, puis montant réel payé par le livreur.
  final double? budget;
  final double? itemsCost;
  /// Taxi : nombre de passagers.
  final int passengers;
  /// Taxi : moto au lieu de voiture.
  final bool motoRide;
  /// Payé par carte (Konnect) au lieu de cash.
  final bool payByCard;
  /// Paiement carte confirmé par le serveur (webhook Konnect).
  final bool paid;
  /// Montant prépayé par carte (livraison + plafond des achats).
  final double? paidAmount;
  final DateTime? paidAt;

  const Ride({
    required this.id,
    required this.clientId,
    required this.clientName,
    required this.clientPhone,
    required this.pickup,
    required this.pickupLabel,
    required this.dest,
    required this.destLabel,
    required this.distanceKm,
    required this.price,
    required this.status,
    required this.createdAt,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.driverPlate,
    this.driverPos,
    this.commissionPercent,
    this.rating,
    this.ratingComment,
    this.cancelReason,
    this.driverRating,
    this.completedAt,
    this.kind = OrderKind.parcel,
    this.item = '',
    this.recipientName = '',
    this.recipientPhone = '',
    this.budget,
    this.itemsCost,
    this.passengers = 1,
    this.motoRide = false,
    this.payByCard = false,
    this.paid = false,
    this.paidAmount,
    this.paidAt,
  });

  /// Début de la recherche d'un livreur (après paiement pour la carte).
  DateTime get openSince => paidAt ?? createdAt;

  /// Commande carte pas encore payée : invisible pour les livreurs.
  bool get awaitingPayment => payByCard && !paid;

  /// Montant carte à payer d'avance : livraison + plafond des achats.
  double get cardAmount => price + (budget ?? 0);

  /// Achats payés par carte : ce qu'il faut rendre au client (plafond − réel).
  double get refundDue =>
      payByCard && paid && itemsCost != null && budget != null && budget! > itemsCost!
          ? budget! - itemsCost!
          : 0;

  /// Statut lisible par le client, selon le service.
  String get statusText => kind == OrderKind.ride
      ? switch (status) {
          RideStatus.requested => motoRide ? tr('نلوّجو على موتو…', 'On cherche une moto…') : tr('نلوّجو على تاكسي…', 'On cherche un taxi…'),
          RideStatus.accepted => motoRide ? tr('الموتو جاية ليك', 'La moto arrive') : tr('التاكسي جاي ليك', 'Le taxi arrive'),
          RideStatus.arrived => motoRide ? tr('الموتو وصلت، تستنّى فيك', 'La moto est là, elle t’attend') : tr('التاكسي وصل، يستنّى فيك', 'Le taxi est là, il t’attend'),
          RideStatus.started => tr('في الطريق', 'En route'),
          RideStatus.completed => tr('وصلت ✓', 'Arrivé ✓'),
          RideStatus.cancelled => tr('تلغات', 'Annulée'),
        }
      : status.label;

  /// Ce que le client paie en cash au livreur (0 si payé par carte).
  double get totalToPay => payByCard ? 0 : price + (itemsCost ?? 0);

  String get shortId =>
      id.length > 5 ? id.substring(0, 5).toUpperCase() : id.toUpperCase();

  Map<String, Object?> toNewMap() => {
        'clientId': clientId,
        'clientName': clientName,
        'clientPhone': clientPhone,
        'pickup': pickup.toMap(),
        'pickupLabel': pickupLabel,
        'dest': dest.toMap(),
        'destLabel': destLabel,
        'distanceKm': distanceKm,
        'price': price,
        'kind': kind.name,
        'item': item,
        'recipientName': recipientName,
        'recipientPhone': recipientPhone,
        if (budget != null) 'budget': budget,
        if (kind == OrderKind.ride) 'passengers': passengers,
        if (kind == OrderKind.ride) 'motoRide': motoRide,
        'payMethod': payByCard ? 'card' : 'cash',
        'paid': false,
        'status': RideStatus.requested.name,
        'createdAtMs': createdAt.millisecondsSinceEpoch,
      };

  static Ride fromMap(String id, Map<String, dynamic> m) => Ride(
        id: id,
        clientId: m['clientId'] ?? '',
        clientName: m['clientName'] ?? '',
        clientPhone: m['clientPhone'] ?? '',
        pickup: GeoPoint2.fromMap(m['pickup']) ?? const GeoPoint2(0, 0),
        pickupLabel: m['pickupLabel'] ?? '',
        dest: GeoPoint2.fromMap(m['dest']) ?? const GeoPoint2(0, 0),
        destLabel: m['destLabel'] ?? '',
        distanceKm: (m['distanceKm'] as num?)?.toDouble() ?? 0,
        price: (m['price'] as num?)?.toDouble() ?? 0,
        status: RideStatus.values.firstWhere((s) => s.name == m['status'],
            orElse: () => RideStatus.requested),
        driverId: m['driverId'] as String?,
        driverName: m['driverName'] as String?,
        driverPhone: m['driverPhone'] as String?,
        driverPlate: m['driverPlate'] as String?,
        driverPos: GeoPoint2.fromMap(m['driverPos']),
        createdAt: DateTime.fromMillisecondsSinceEpoch(
            (m['createdAtMs'] as num?)?.toInt() ?? 0),
        commissionPercent: (m['commissionPercent'] as num?)?.toDouble(),
        rating: (m['rating'] as num?)?.toInt(),
        ratingComment: m['ratingComment'] as String?,
        cancelReason: m['cancelReason'] as String?,
        driverRating: (m['driverRating'] as num?)?.toDouble(),
        kind: orderKindFrom(m['kind']),
        item: '${m['item'] ?? ''}',
        recipientName: '${m['recipientName'] ?? ''}',
        recipientPhone: '${m['recipientPhone'] ?? ''}',
        budget: (m['budget'] as num?)?.toDouble(),
        itemsCost: (m['itemsCost'] as num?)?.toDouble(),
        passengers: (m['passengers'] as num?)?.toInt() ?? 1,
        motoRide: m['motoRide'] == true,
        payByCard: m['payMethod'] == 'card',
        paid: m['paid'] == true,
        paidAmount: (m['paidAmount'] as num?)?.toDouble(),
        paidAt: (m['paidAtMs'] as num?) == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch((m['paidAtMs'] as num).toInt()),
        completedAt: (m['completedAtMs'] as num?) == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch((m['completedAtMs'] as num).toInt()),
      );
}
