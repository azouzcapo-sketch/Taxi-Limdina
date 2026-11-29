import 'dart:math' as math;
import 'package:geolocator/geolocator.dart';
import 'config.dart';
import 'models.dart';

/// Distance à vol d'oiseau, majorée de 30 % pour approcher la route.
double roadKm(GeoPoint2 a, GeoPoint2 b) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(a.lat)) * math.cos(rad(b.lat)) *
          math.sin(dLng / 2) * math.sin(dLng / 2);
  final km = 2 * r * math.asin(math.sqrt(h));
  return double.parse((km * 1.3).toStringAsFixed(1));
}

/// Position actuelle, ou null si refusée / indisponible.
Future<GeoPoint2?> currentPosition() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return null;
    }
    final p = await Geolocator.getCurrentPosition()
        .timeout(const Duration(seconds: 12));
    return GeoPoint2(p.latitude, p.longitude);
  } catch (_) {
    return null;
  }
}

const defaultCenter = GeoPoint2(TaxiConfig.defaultLat, TaxiConfig.defaultLng);
