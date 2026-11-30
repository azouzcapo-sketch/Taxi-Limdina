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
  final double baseFare;
  final double perKm;
  final double minFare;
  final double commissionPercent;
  const TaxiSettings({
    required this.adminPin,
    required this.baseFare,
    required this.perKm,
    required this.minFare,
    required this.commissionPercent,
  });

  double priceFor(double km) {
    final p = baseFare + perKm * km;
    final v = p < minFare ? minFare : p;
    return (v * 2).ceil() / 2; // arrondi au demi-dinar
  }

  double driverShare(double price) => price * (1 - commissionPercent / 100);

  Map<String, Object?> toMap() => {
        'adminPin': adminPin,
        'baseFare': baseFare,
        'perKm': perKm,
        'minFare': minFare,
        'commissionPercent': commissionPercent,
      };

  static TaxiSettings fromMap(Map<String, dynamic>? m, TaxiSettings d) {
    if (m == null) return d;
    double n(String k, double def) => (m[k] as num?)?.toDouble() ?? def;
    return TaxiSettings(
      adminPin: (m['adminPin'] as String?) ?? d.adminPin,
      baseFare: n('baseFare', d.baseFare),
      perKm: n('perKm', d.perKm),
      minFare: n('minFare', d.minFare),
      commissionPercent: n('commissionPercent', d.commissionPercent),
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
  });

  double? get rating => ratingCount == 0 ? null : ratingSum / ratingCount;
  String get ratingLabel =>
      rating == null ? 'جديد' : '★ ${rating!.toStringAsFixed(1)} ($ratingCount)';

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
      );
}

/// Deux services : envoyer un colis, ou faire acheter quelque chose.
enum OrderKind { parcel, errand }

extension OrderKindX on OrderKind {
  String get label => switch (this) {
        OrderKind.parcel => 'بعث حاجة',
        OrderKind.errand => 'شري وجيب',
      };
}

/// Statut d'une livraison (nom de classe historique : Ride).
enum RideStatus { requested, accepted, arrived, started, completed, cancelled }

extension RideStatusX on RideStatus {
  String get label => switch (this) {
        RideStatus.requested => 'نلوّجو على ليفرور…',
        RideStatus.accepted => 'الليفرور ماشي لبلاصة الأخذ',
        RideStatus.arrived => 'الليفرور وصل لبلاصة الأخذ',
        RideStatus.started => 'الكوموند في الطريق ليك',
        RideStatus.completed => 'توصلت ✓',
        RideStatus.cancelled => 'الكوموند تلغات',
      };
  String get short => switch (this) {
        RideStatus.requested => 'تستنّى',
        RideStatus.accepted => 'مقبولة',
        RideStatus.arrived => 'عند الأخذ',
        RideStatus.started => 'في الطريق',
        RideStatus.completed => 'توصلت',
        RideStatus.cancelled => 'تلغات',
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
  });

  /// Ce que le client paie en cash au livreur.
  double get totalToPay => price + (itemsCost ?? 0);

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
        kind: m['kind'] == 'errand' ? OrderKind.errand : OrderKind.parcel,
        item: '${m['item'] ?? ''}',
        recipientName: '${m['recipientName'] ?? ''}',
        recipientPhone: '${m['recipientPhone'] ?? ''}',
        budget: (m['budget'] as num?)?.toDouble(),
        itemsCost: (m['itemsCost'] as num?)?.toDouble(),
        completedAt: (m['completedAtMs'] as num?) == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch((m['completedAtMs'] as num).toInt()),
      );
}
