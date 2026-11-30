import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models.dart';
import 'theme.dart';

LatLng ll(GeoPoint2 p) => LatLng(p.lat, p.lng);

class MapPin {
  final GeoPoint2 point;
  final IconData icon;
  final Color color;
  final String? label;
  const MapPin(this.point, this.icon, this.color, {this.label});
}

/// Carte OpenStreetMap (gratuite, sans clé).
class TaxiMap extends StatelessWidget {
  final GeoPoint2 center;
  final double zoom;
  final List<MapPin> pins;
  final void Function(GeoPoint2 p)? onTap;
  final MapController? controller;
  const TaxiMap({
    super.key,
    required this.center,
    this.zoom = 15,
    this.pins = const [],
    this.onTap,
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: ll(center),
        initialZoom: zoom,
        onTap: onTap == null
            ? null
            : (_, latLng) => onTap!(GeoPoint2(latLng.latitude, latLng.longitude)),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'tn.limdinaexpress',
        ),
        MarkerLayer(markers: [
          for (final p in pins)
            Marker(
              point: ll(p.point),
              width: 46,
              height: 46,
              alignment: Alignment.topCenter,
              child: Container(
                decoration: BoxDecoration(
                  color: p.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26)],
                ),
                child: Icon(p.icon, color: Colors.white, size: 22),
              ),
            ),
        ]),
        const Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: EdgeInsets.all(4),
            child: Text('© OpenStreetMap',
                style: TextStyle(fontSize: 10, color: Colors.black54)),
          ),
        ),
      ],
    );
  }
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE9E9E4)),
        ),
        child: child,
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: TC.line),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: TC.muted, fontSize: 15)),
          ]),
        ),
      );
}

class RideStatusChip extends StatelessWidget {
  final RideStatus status;
  const RideStatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      RideStatus.requested => (TC.yellowSoft, TC.yellowDark),
      RideStatus.accepted || RideStatus.arrived || RideStatus.started =>
        (TC.blueSoft, TC.blue),
      RideStatus.completed => (TC.greenSoft, TC.green),
      RideStatus.cancelled => (TC.redSoft, TC.red),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(status.short,
          style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

Future<void> callPhone(String phone) =>
    launchUrl(Uri.parse('tel:${phone.replaceAll(' ', '')}'));

/// Ouvre la navigation (Google Maps ou autre) vers un point.
Future<void> navigateTo(GeoPoint2 p) => launchUrl(
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${p.lat},${p.lng}&travelmode=driving'),
      mode: LaunchMode.externalApplication,
    );

class CallButton extends StatelessWidget {
  final String phone;
  final String tooltip;
  const CallButton({super.key, required this.phone, this.tooltip = 'كلّم'});

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        tooltip: tooltip,
        onPressed: phone.isEmpty ? null : () => callPhone(phone),
        icon: const Icon(Icons.call),
      );
}

Future<bool> confirm(BuildContext context, String title, {String? body, String yes = 'إيه'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لا')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
      ],
    ),
  );
  return r == true;
}

/// Numéro de téléphone lisible, avec bouton d'appel.
class PhoneLine extends StatelessWidget {
  final String phone;
  final String label;
  const PhoneLine({super.key, required this.phone, this.label = 'التليفون'});

  @override
  Widget build(BuildContext context) {
    if (phone.isEmpty) return const SizedBox.shrink();
    return InkWell(
      onTap: () => callPhone(phone),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.call, size: 16, color: TC.green),
          const SizedBox(width: 6),
          Text('$label: ', style: const TextStyle(fontSize: 13, color: TC.muted)),
          Text(phone,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: TC.green)),
        ]),
      ),
    );
  }
}
