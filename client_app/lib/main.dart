import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';
import 'package:tl_core/tl_core.dart';

Future<void> main() => runTaxiApp(
      title: 'Taxi Limdina',
      prefsKey: 'tl_client',
      home: const ClientRoot(),
    );

class ClientRoot extends StatelessWidget {
  const ClientRoot({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<TaxiApp>();
    if (app.local['name'] == null) return const ClientLogin();
    return StreamBuilder<List<Ride>>(
      stream: app.repo.watchClientRides(app.uid),
      builder: (context, snap) {
        final rides = snap.data ?? const <Ride>[];
        Ride? active;
        for (final r in rides) {
          if (r.status.isActive) {
            active = r;
            break;
          }
        }
        if (active != null) return RideScreen(ride: active);
        return BookingScreen(history: rides);
      },
    );
  }
}

// ---------------- Connexion ----------------

class ClientLogin extends StatefulWidget {
  const ClientLogin({super.key});
  @override
  State<ClientLogin> createState() => _ClientLoginState();
}

class _ClientLoginState extends State<ClientLogin> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: TC.black,
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 40, 24, 24), children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: TC.yellow, borderRadius: BorderRadius.circular(20)),
              child: const Icon(Icons.two_wheeler, size: 44, color: TC.black),
            ),
            const SizedBox(height: 18),
const Text(TaxiConfig.version, style: TextStyle(color: TC.onDarkMuted, fontSize: 12)),
            Text('Taxi Limdina', style: t.headlineSmall?.copyWith(color: Colors.white)),
            const Text('موتو توصلك وين ما تحب، بسرعة وبسوم واضح',
                style: TextStyle(color: TC.onDarkMuted, fontSize: 15)),
            const SizedBox(height: 32),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'الإسم'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'لازم' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'رقم التليفون'),
              validator: (v) => (v == null || v.replaceAll(RegExp(r'\D'), '').length < 8)
                  ? 'رقم موش صحيح'
                  : null,
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: TC.yellow,
                  foregroundColor: TC.black,
                  minimumSize: const Size.fromHeight(54)),
              onPressed: () {
                if (!_form.currentState!.validate()) return;
                context.read<TaxiApp>().saveLocal(
                    {'name': _name.text.trim(), 'phone': _phone.text.trim()});
              },
              child: const Text('ابدا'),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------- Réservation ----------------

class BookingScreen extends StatefulWidget {
  final List<Ride> history;
  const BookingScreen({super.key, required this.history});
  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  final _map = MapController();
  final _pickupNote = TextEditingController();
  final _destNote = TextEditingController();
  GeoPoint2? _pickup;
  GeoPoint2? _dest;
  bool _locating = true;
  bool _choosingPickup = false;
  bool _sending = false;
  List<Place> _results = const [];
  bool _searching = false;
  Timer? _debounce;
  int _searchSeq = 0;
  bool _destTyped = false;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _pickupNote.dispose();
    _destNote.dispose();
    super.dispose();
  }

  void _moveTo(GeoPoint2 p, [double zoom = 15]) {
    try {
      _map.move(ll(p), zoom);
    } catch (_) {}
  }

  /// Recherche pendant la frappe (après une petite pause).
  void _onDestTyped(String q) {
    _destTyped = true;
    _debounce?.cancel();
    if (q.trim().length < 3) {
      setState(() => _results = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 800), () => _search(q));
  }

  Future<void> _search(String q) async {
    final seq = ++_searchSeq;
    setState(() => _searching = true);
    final r = await searchPlaces(q, near: _pickup);
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _searching = false;
      _results = r;
    });
    if (r.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('ما لقيناش البلاصة هاذي. جرّب إسم آخر، ولا نزّل عليها في الكارطة.')));
    }
  }

  void _pickResult(Place p) {
    FocusScope.of(context).unfocus();
    setState(() {
      _dest = p.point;
      _destNote.text = p.name;
      _destTyped = true;
      _results = const [];
    });
    _moveTo(p.point, 15);
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final p = await currentPosition();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _pickup = p ?? _pickup ?? defaultCenter;
    });
    try {
      _map.move(ll(_pickup!), 15);
    } catch (_) {}
    if (_pickupNote.text.isEmpty && p != null) {
      final name = await placeName(p);
      if (mounted && name != null && _pickupNote.text.isEmpty) _pickupNote.text = name;
    }
    if (p == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('ما لقيناش البلاصة متاعك. فعّل الـGPS، ولا نزّل على "بدّل" وحطّها بيدك.')));
    }
  }

  Future<void> _onTap(GeoPoint2 p) async {
    final forPickup = _choosingPickup;
    setState(() {
      _results = const [];
      if (forPickup) {
        _pickup = p;
        _choosingPickup = false;
      } else {
        _dest = p;
        _destTyped = false;
      }
    });
    // Nom de l'endroit touché, pour que le chauffeur sache où aller.
    final name = await placeName(p);
    if (!mounted || name == null) return;
    if (forPickup) {
      _pickupNote.text = name;
    } else if (!_destTyped) {
      _destNote.text = name;
    }
  }

  Future<void> _request(TaxiApp app, double km, double price) async {
    setState(() => _sending = true);
    try {
      await app.repo.requestRide(Ride(
        id: '',
        clientId: app.uid,
        clientName: app.local['name'] ?? '',
        clientPhone: app.local['phone'] ?? '',
        pickup: _pickup!,
        pickupLabel: _pickupNote.text.trim(),
        dest: _dest!,
        destLabel: _destNote.text.trim(),
        distanceKm: km,
        price: price,
        status: RideStatus.requested,
        createdAt: DateTime.now(),
      ));
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الطلب ما تعدّاش. ثبّت في الإنترنت وعاود.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<TaxiApp>();
    final km = (_pickup != null && _dest != null) ? roadKm(_pickup!, _dest!) : 0.0;
    final price = app.settings.priceFor(km);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Taxi Limdina'),
        actions: [
          IconButton(
            tooltip: 'كورساتي',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => HistoryScreen(rides: widget.history))),
          ),
          IconButton(
            tooltip: 'خروج',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              if (await confirm(context, 'تحب تخرج؟')) await app.clearLocal();
            },
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: Stack(children: [
            TaxiMap(
              controller: _map,
              center: _pickup ?? defaultCenter,
              onTap: _onTap,
              pins: [
                if (_pickup != null) MapPin(_pickup!, Icons.person_pin_circle, TC.black),
                if (_dest != null) MapPin(_dest!, Icons.flag, TC.red),
              ],
            ),
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Panel(
                margin: EdgeInsets.zero,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(children: [
                  Icon(_choosingPickup ? Icons.person_pin_circle : Icons.touch_app,
                      color: TC.yellowDark),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _choosingPickup
                          ? 'نزّل على الكارطة وين انت توا'
                          : (_dest == null
                              ? 'اكتب لوين ماشي تحت، ولا نزّل على الكارطة'
                              : 'تنجم تكتب إسم بلاصة أخرى ولا تنزّل على الكارطة'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ]),
              ),
            ),
            Positioned(
              bottom: 12,
              left: 12,
              child: FloatingActionButton.small(
                heroTag: 'loc',
                backgroundColor: Colors.white,
                foregroundColor: TC.black,
                tooltip: 'البلاصة متاعي',
                onPressed: _locating ? null : _locate,
                child: _locating
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.my_location),
              ),
            ),
          ]),
        ),
        Container(
          color: Colors.white,
          padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).padding.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const Icon(Icons.person_pin_circle, color: TC.black),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _pickupNote,
                  decoration: const InputDecoration(
                      isDense: true, hintText: 'من وين؟ (مثلا: قدّام الجامع)'),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _choosingPickup = true),
                child: const Text('بدّل'),
              ),
            ]),
            const SizedBox(height: 8),
            if (_results.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 230),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: TC.line),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: _results.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final r = _results[i];
                    final km = _pickup == null ? null : roadKm(_pickup!, r.point);
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.place_outlined, color: TC.red),
                      title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(r.detail, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: km == null ? null : Text('$km كم'),
                      onTap: () => _pickResult(r),
                    );
                  },
                ),
              ),
            Row(children: [
              const Icon(Icons.flag, color: TC.red),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _destNote,
                  textInputAction: TextInputAction.search,
                  onChanged: _onDestTyped,
                  onSubmitted: (q) {
                    _debounce?.cancel();
                    if (q.trim().length >= 2) _search(q);
                  },
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'لوين؟ اكتب إسم البلاصة ولا نزّل على الكارطة',
                    suffixIcon: _searching
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2)),
                          )
                        : IconButton(
                            tooltip: 'لوّج',
                            icon: const Icon(Icons.search),
                            onPressed: () => _search(_destNote.text),
                          ),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            if (_dest != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Text('تقريبا $km كم', style: const TextStyle(color: TC.muted)),
                  const Spacer(),
                  Text(money(price),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                ]),
              ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: TC.yellow,
                  foregroundColor: TC.black,
                  minimumSize: const Size.fromHeight(54)),
              onPressed: (_pickup == null || _dest == null || _sending)
                  ? null
                  : () => _request(app, km, price),
              icon: const Icon(Icons.two_wheeler),
              label: Text(_sending
                  ? 'لحظة…'
                  : (_dest == null ? 'اختار وين ماشي على الكارطة' : 'اطلب موتو · ${money(price)}')),
            ),
            const SizedBox(height: 4),
            const Text('الخلاص كاش للشوفور', style: TextStyle(color: TC.muted, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }
}

// ---------------- Course en cours ----------------

class RideScreen extends StatelessWidget {
  final Ride ride;
  const RideScreen({super.key, required this.ride});

  @override
  Widget build(BuildContext context) {
    final app = context.read<TaxiApp>();
    final r = ride;
    final canCancel = r.status == RideStatus.requested || r.status == RideStatus.accepted;
    return Scaffold(
      appBar: AppBar(title: Text('كورسة #${r.shortId}')),
      body: Column(children: [
        Expanded(
          child: TaxiMap(
            key: ValueKey(r.driverPos == null),
            center: r.driverPos ?? r.pickup,
            zoom: 14,
            pins: [
              MapPin(r.pickup, Icons.person_pin_circle, TC.black),
              MapPin(r.dest, Icons.flag, TC.red),
              if (r.driverPos != null) MapPin(r.driverPos!, Icons.two_wheeler, TC.yellowDark),
            ],
          ),
        ),
        Container(
          color: Colors.white,
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              if (r.status == RideStatus.requested)
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: 10),
                  child: SizedBox(
                      width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
                ),
              Expanded(child: Text(r.status.label, style: Theme.of(context).textTheme.titleLarge)),
            ]),
            const SizedBox(height: 10),
            if (r.driverName != null)
              Panel(
                child: Row(children: [
                  const CircleAvatar(
                      backgroundColor: TC.yellow, child: Icon(Icons.two_wheeler, color: TC.black)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.driverName!, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('موتو: ${r.driverPlate ?? ''}',
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(color: TC.muted, fontSize: 13)),
                    ]),
                  ),
                  CallButton(phone: r.driverPhone ?? '', tooltip: 'كلّم الشوفور'),
                ]),
              ),
            Row(children: [
              Expanded(
                child: Text(
                    '${r.destLabel.isEmpty ? 'الوجهة على الكارطة' : r.destLabel} · ${r.distanceKm} كم',
                    style: const TextStyle(color: TC.muted)),
              ),
              Text(money(r.price), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            ]),
            if (canCancel) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: TC.red),
                onPressed: () async {
                  if (await confirm(context, 'تلغي الكورسة؟', yes: 'إيه، ألغي')) {
                    await app.repo.setRideStatus(r.id, RideStatus.cancelled);
                  }
                },
                child: const Text('ألغي'),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

class HistoryScreen extends StatelessWidget {
  final List<Ride> rides;
  const HistoryScreen({super.key, required this.rides});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('كورساتي')),
      body: rides.isEmpty
          ? const EmptyState(icon: Icons.history, text: 'مازلت ما عملت حتى كورسة.')
          : ListView(padding: const EdgeInsets.all(16), children: [
              for (final r in rides)
                Panel(
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.destLabel.isEmpty ? 'كورسة #${r.shortId}' : r.destLabel,
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                            '${r.createdAt.day}/${r.createdAt.month} · ${r.distanceKm} كم · ${money(r.price)}',
                            style: const TextStyle(color: TC.muted, fontSize: 13)),
                      ]),
                    ),
                    RideStatusChip(r.status),
                  ]),
                ),
            ]),
    );
  }
}
