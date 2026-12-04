import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'i18n.dart';
import 'models.dart';
import 'theme.dart';

LatLng ll(GeoPoint2 p) => LatLng(p.lat, p.lng);

class MapPin {
  final GeoPoint2 point;
  final IconData icon;
  final Color color;
  final String? label;
  final VoidCallback? onTap;
  /// Repère mis en avant (plus grand, bord noir).
  final bool selected;
  MapPin(this.point, this.icon, this.color, {this.label, this.onTap, this.selected = false});
}

Widget _maybeTip(String? label, Widget child) =>
    label == null || label.isEmpty ? child : Tooltip(message: label, child: child);

/// Carte OpenStreetMap (gratuite, sans clé).
class TaxiMap extends StatelessWidget {
  final GeoPoint2 center;
  final double zoom;
  final List<MapPin> pins;
  final void Function(GeoPoint2 p)? onTap;
  final MapController? controller;
  /// Carte grise et sobre (style Uber) ; les repères restent en couleur.
  final bool muted;
  /// Trait noir entre deux points (trajet).
  final List<GeoPoint2> line;
  /// Traits fins supplémentaires (ex. livreurs proches → client).
  final List<List<GeoPoint2>> extraLines;
  /// Place libre en bas (ex. feuille de commande) pour l'attribution.
  final double bottomInset;
  TaxiMap({
    super.key,
    required this.center,
    this.zoom = 15,
    this.pins = const [],
    this.onTap,
    this.controller,
    this.muted = false,
    this.line = const [],
    this.extraLines = const [],
    this.bottomInset = 0,
  });

  static const _grey = ColorFilter.matrix(<double>[
    0.28, 0.55, 0.09, 0, 18, //
    0.28, 0.55, 0.09, 0, 18,
    0.28, 0.55, 0.09, 0, 22,
    0, 0, 0, 1, 0,
  ]);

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
          tileBuilder: muted
              ? (context, tile, _) => ColorFiltered(colorFilter: _grey, child: tile)
              : null,
        ),
        if (extraLines.isNotEmpty)
          PolylineLayer(polylines: [
            for (final l in extraLines)
              if (l.length >= 2)
                Polyline(
                  points: [for (final p in l) ll(p)],
                  strokeWidth: 2.5,
                  color: TC.green.withValues(alpha: 0.8),
                ),
          ]),
        if (line.length >= 2)
          PolylineLayer(polylines: [
            Polyline(
              points: [for (final p in line) ll(p)],
              strokeWidth: 4,
              color: TC.black,
            ),
          ]),
        MarkerLayer(markers: [
          for (final p in pins)
            Marker(
              point: ll(p.point),
              width: p.selected ? 56 : 46,
              height: p.selected ? 56 : 46,
              alignment: Alignment.topCenter,
              child: GestureDetector(
                onTap: p.onTap,
                child: _maybeTip(
                  p.label,
                  Container(
                    decoration: BoxDecoration(
                      color: p.color,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: p.selected ? TC.black : Colors.white, width: p.selected ? 4 : 3),
                      boxShadow: [BoxShadow(blurRadius: 6, color: Colors.black26)],
                    ),
                    child: Icon(p.icon, color: Colors.white, size: p.selected ? 26 : 22),
                  ),
                ),
              ),
            ),
        ]),
        Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 4 + bottomInset),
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
  Panel({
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
          border: Border.all(color: Color(0xFFE9E9E4)),
        ),
        child: child,
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  EmptyState({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: TC.line),
            SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: TC.muted, fontSize: 15)),
          ]),
        ),
      );
}

class RideStatusChip extends StatelessWidget {
  final RideStatus status;
  RideStatusChip(this.status, {super.key});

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
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 3),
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
  final String? tooltip;
  CallButton({super.key, required this.phone, this.tooltip});

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        tooltip: tooltip ?? tr('كلّم', 'Appeler'),
        onPressed: phone.isEmpty ? null : () => callPhone(phone),
        icon: Icon(Icons.call),
      );
}

Future<bool> confirm(BuildContext context, String title, {String? body, String? yes}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('لا', 'Non'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes ?? tr('إيه', 'Oui'))),
      ],
    ),
  );
  return r == true;
}

/// Numéro de téléphone lisible, avec bouton d'appel.
class PhoneLine extends StatelessWidget {
  final String phone;
  final String? label;
  PhoneLine({super.key, required this.phone, this.label});

  @override
  Widget build(BuildContext context) {
    if (phone.isEmpty) return SizedBox.shrink();
    return InkWell(
      onTap: () => callPhone(phone),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.call, size: 16, color: TC.green),
          SizedBox(width: 6),
          Text('${label ?? tr('التليفون', 'Téléphone')}: ', style: TextStyle(fontSize: 13, color: TC.muted)),
          Text(phone,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: TC.green)),
        ]),
      ),
    );
  }
}

/// Bouton عربي / Français (dans les barres et les écrans de connexion).
class LangButton extends StatelessWidget {
  final Color? color;
  LangButton({super.key, this.color});

  @override
  Widget build(BuildContext context) => TextButton(
        style: TextButton.styleFrom(foregroundColor: color ?? Colors.white),
        onPressed: () => context.read<TaxiApp>().setLang(L.fr ? 'ar' : 'fr'),
        child: Text(L.fr ? 'عربي' : 'Français',
            style: TextStyle(fontWeight: FontWeight.w700)),
      );
}
