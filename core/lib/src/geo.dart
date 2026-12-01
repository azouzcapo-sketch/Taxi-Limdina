import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:geolocator/geolocator.dart';
import 'config.dart';
import 'i18n.dart';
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

/// Un lieu trouvé par la recherche.
class Place {
  final String name;
  final String detail;
  final GeoPoint2 point;
  const Place(this.name, this.detail, this.point);
}

const _ua = 'LimdinaExpress/2.0 (livraison a moto, Tunisie)';

Future<Object?> _getJson(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final req = await client.getUrl(uri);
    req.headers.set(HttpHeaders.userAgentHeader, _ua);
    req.headers.set(HttpHeaders.acceptLanguageHeader, L.fr ? 'fr,ar' : 'ar,fr');
    final res = await req.close().timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final body = await res.transform(utf8.decoder).join();
    return jsonDecode(body);
  } catch (_) {
    return null;
  } finally {
    client.close();
  }
}

/// Recherche d'adresses et de lieux (OpenStreetMap / Nominatim, gratuit).
/// Les résultats proches de [near] passent en premier.
Future<List<Place>> searchPlaces(String query, {GeoPoint2? near}) async {
  final q = query.trim();
  if (q.length < 2) return const [];
  final params = {
    'q': q,
    'format': 'jsonv2',
    'limit': '8',
    'countrycodes': 'tn',
    'addressdetails': '0',
  };
  if (near != null) {
    // Zone d'environ 40 km autour du client, sans exclure le reste.
    params['viewbox'] =
        '${near.lng - 0.4},${near.lat + 0.4},${near.lng + 0.4},${near.lat - 0.4}';
  }
  final data = await _getJson(Uri.https('nominatim.openstreetmap.org', '/search', params));
  if (data is! List) return const [];
  final out = <Place>[];
  for (final e in data) {
    if (e is! Map) continue;
    final lat = double.tryParse('${e['lat']}');
    final lng = double.tryParse('${e['lon']}');
    if (lat == null || lng == null) continue;
    final full = '${e['display_name'] ?? ''}';
    final parts = full.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final name = '${e['name'] ?? ''}'.isNotEmpty ? '${e['name']}' : (parts.isEmpty ? q : parts.first);
    final detail = parts.skip(1).take(3).join(tr('، ', ', '));
    out.add(Place(name, detail, GeoPoint2(lat, lng)));
  }
  if (near != null) {
    out.sort((a, b) => roadKm(near, a.point).compareTo(roadKm(near, b.point)));
  }
  return out;
}

/// Nom court d'un point de la carte (quartier, rue…), ou null.
Future<String?> placeName(GeoPoint2 p) async {
  final data = await _getJson(Uri.https('nominatim.openstreetmap.org', '/reverse', {
    'lat': '${p.lat}',
    'lon': '${p.lng}',
    'format': 'jsonv2',
    'zoom': '17',
  }));
  if (data is! Map) return null;
  final name = '${data['name'] ?? ''}';
  final parts = '${data['display_name'] ?? ''}'
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (name.isNotEmpty) return parts.length > 1 ? tr('$name، ${parts[1]}', '$name, ${parts[1]}') : name;
  return parts.isEmpty ? null : parts.take(2).join(tr('، ', ', '));
}
