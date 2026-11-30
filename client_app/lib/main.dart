import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';
import 'package:tl_core/tl_core.dart';

Future<void> main() => runTaxiApp(
      title: 'Taxi Limdina',
      prefsKey: 'tl_client',
      anonymous: false,
      home: const ClientRoot(),
    );

class ClientRoot extends StatelessWidget {
  const ClientRoot({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<TaxiApp>();
    if (app.uid.isEmpty) return const ClientLogin();
    if (app.local['uid'] != app.uid) return _ProfileLoader(uid: app.uid);
    return StreamBuilder<Client?>(
      stream: app.repo.watchClient(app.uid),
      builder: (context, cs) {
        if (cs.hasData || cs.connectionState == ConnectionState.active) {
          final me = cs.data;
          if (me == null || me.blocked) return _Blocked(deleted: me == null);
        }
        return _ClientRides(app: app);
      },
    );
  }
}

class _Blocked extends StatelessWidget {
  final bool deleted;
  const _Blocked({required this.deleted});

  @override
  Widget build(BuildContext context) {
    final app = context.read<TaxiApp>();
    return Scaffold(
      backgroundColor: TC.black,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.block, color: TC.yellow, size: 64),
            const SizedBox(height: 16),
            Text(deleted ? 'الكونت هذا تفسخ' : 'الكونت متاعك موقوف',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text('اتّصل بـTaxi Limdina إذا تحب تفهم علاش.',
                textAlign: TextAlign.center, style: TextStyle(color: TC.onDarkMuted)),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: TC.yellow, foregroundColor: TC.black),
              onPressed: () async {
                await app.repo.signOut();
                await app.clearLocal();
                app.setUid('');
              },
              child: const Text('اخرج'),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ClientRides extends StatelessWidget {
  final TaxiApp app;
  const _ClientRides({required this.app});

  @override
  Widget build(BuildContext context) {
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
        // Dernière course terminée pas encore notée (moins de 24 h).
        for (final r in rides) {
          if (r.status != RideStatus.completed) continue;
          final when = r.completedAt ?? r.createdAt;
          if (r.rating == null &&
              r.driverId != null &&
              DateTime.now().difference(when).inHours < 24 &&
              app.local['rated_${r.id}'] == null) {
            return RateScreen(ride: r);
          }
          break;
        }
        String? notice;
        if (rides.isNotEmpty) {
          final last = rides.first;
          if (last.status == RideStatus.cancelled &&
              DateTime.now().difference(last.createdAt).inMinutes < 10 &&
              app.local['seen_${last.id}'] == null) {
            notice = last.cancelReason == 'timeout'
                ? 'ما لقيناش شوفور فاضي توا. عاود اطلب بعد شوية.'
                : (last.cancelReason == 'driver' || last.cancelReason == 'admin'
                    ? 'الكورسة تلغات. تنجم تعاود تطلب.'
                    : null);
            if (notice != null) {
              final id = last.id;
              Future.microtask(() => app.saveLocal({'seen_$id': '1'}));
            }
          }
        }
        return BookingScreen(history: rides, notice: notice);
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
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _signup = false;
  bool _busy = false;
  bool _hide = true;

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  String _message(Object e) {
    final code = e is FirebaseAuthException ? e.code : '';
    return switch (code) {
      'invalid-email' => 'الإيمايل موش صحيح.',
      'user-not-found' || 'wrong-password' || 'invalid-credential' =>
        'الإيمايل ولا كلمة السر غالطين.',
      'email-already-in-use' => 'الإيمايل هذا عندو كونت. ادخل بيه، ولا اختار "نسيت كلمة السر".',
      'weak-password' => 'كلمة السر ضعيفة: على الأقل 6 حروف.',
      'too-many-requests' => 'برشا محاولات. استنّى شوية وعاود.',
      'network-request-failed' => 'ما فماش إنترنت. ثبّت وعاود.',
      'operation-not-allowed' => 'الدخول بالإيمايل مازال ما تفعّلش في Firebase.',
      _ => 'صار مشكل. عاود بعد شوية.',
    };
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final app = context.read<TaxiApp>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final email = _email.text.trim();
      final String id;
      if (_signup) {
        id = await app.repo.signUpEmail(
            email: email,
            password: _pass.text,
            name: _name.text.trim(),
            phone: _phone.text.trim());
        await app.saveLocal({
          'uid': id,
          'name': _name.text.trim(),
          'phone': _phone.text.trim(),
          'email': email,
        });
      } else {
        id = await app.repo.signInEmail(email, _pass.text);
      }
      app.setUid(id);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(_message(e))));
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final app = context.read<TaxiApp>();
    final messenger = ScaffoldMessenger.of(context);
    final email = _email.text.trim();
    if (!email.contains('@')) {
      messenger.showSnackBar(const SnackBar(content: Text('اكتب الإيمايل متاعك الفوق، ومن بعد انزل هوني.')));
      return;
    }
    try {
      await app.repo.resetPassword(email);
      messenger.showSnackBar(SnackBar(
          content: Text('بعثنالك إيمايل لـ $email باش تبدّل كلمة السر. ثبّت زادة في Spam.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(_message(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: TC.black,
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 32, 24, 24), children: [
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
            const SizedBox(height: 24),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                foregroundColor: Colors.white,
                selectedForegroundColor: TC.black,
                selectedBackgroundColor: TC.yellow,
                side: const BorderSide(color: TC.black2),
              ),
              segments: const [
                ButtonSegment(value: false, label: Text('عندي كونت')),
                ButtonSegment(value: true, label: Text('كونت جديد')),
              ],
              selected: {_signup},
              onSelectionChanged: (v) => setState(() => _signup = v.first),
            ),
            const SizedBox(height: 20),
            if (_signup) ...[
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
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'الإيمايل'),
              validator: (v) => (v == null || !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()))
                  ? 'إيمايل موش صحيح'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _pass,
              obscureText: _hide,
              textDirection: TextDirection.ltr,
              autofillHints: [_signup ? AutofillHints.newPassword : AutofillHints.password],
              decoration: InputDecoration(
                labelText: 'كلمة السر',
                helperText: _signup ? 'على الأقل 6 حروف' : null,
                helperStyle: const TextStyle(color: TC.onDarkMuted),
                suffixIcon: IconButton(
                  tooltip: _hide ? 'وري' : 'خبّي',
                  icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
              validator: (v) => (v == null || v.length < 6) ? 'على الأقل 6 حروف' : null,
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: TC.yellow,
                  foregroundColor: TC.black,
                  minimumSize: const Size.fromHeight(54)),
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'لحظة…' : (_signup ? 'اعمل الكونت' : 'ادخل')),
            ),
            if (!_signup)
              TextButton(
                onPressed: _busy ? null : _forgot,
                child: const Text('نسيت كلمة السر', style: TextStyle(color: TC.yellow)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Récupère nom et téléphone du compte (nouveau téléphone ou nouvelle connexion).
class _ProfileLoader extends StatefulWidget {
  final String uid;
  const _ProfileLoader({required this.uid});
  @override
  State<_ProfileLoader> createState() => _ProfileLoaderState();
}

class _ProfileLoaderState extends State<_ProfileLoader> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<TaxiApp>();
    Map<String, String> p = const {};
    try {
      p = await app.repo.clientProfile(widget.uid);
    } catch (_) {}
    await app.saveLocal({...p, 'uid': widget.uid});
  }

  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: TC.black,
        body: Center(child: CircularProgressIndicator(color: TC.yellow)),
      );
}

// ---------------- Réservation ----------------

class BookingScreen extends StatefulWidget {
  final List<Ride> history;
  final String? notice;
  const BookingScreen({super.key, required this.history, this.notice});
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
    final n = widget.notice;
    if (n != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(n), duration: const Duration(seconds: 6)));
        }
      });
    }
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
              if (await confirm(context, 'تحب تخرج من الكونت؟')) {
                await app.repo.signOut();
                await app.clearLocal();
                app.setUid('');
              }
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

class RideScreen extends StatefulWidget {
  final Ride ride;
  const RideScreen({super.key, required this.ride});
  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _checkTimeout());
    _checkTimeout();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Personne n'a accepté à temps : on annule la demande.
  void _checkTimeout() {
    final r = widget.ride;
    if (r.status == RideStatus.requested &&
        DateTime.now().difference(r.createdAt) > TaxiConfig.requestTimeout) {
      _timer?.cancel();
      context.read<TaxiApp>().repo.cancelRide(r.id, 'timeout');
    }
  }

  @override
  void didUpdateWidget(RideScreen old) {
    super.didUpdateWidget(old);
    final r = widget.ride;
    if (old.ride.id == r.id && old.ride.status != r.status) {
      switch (r.status) {
        case RideStatus.accepted:
          Notifier.show('الشوفور جاي ليك 🏍️', '${r.driverName ?? ''} قبل الكورسة متاعك.');
        case RideStatus.arrived:
          Notifier.show('الشوفور وصل', '${r.driverName ?? ''} يستنّى فيك.');
        default:
          break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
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
                      PhoneLine(phone: r.driverPhone ?? ''),
                      Text(r.driverRating == null ? 'شوفور جديد' : '★ ${r.driverRating}',
                          style: const TextStyle(color: TC.yellowDark, fontWeight: FontWeight.w700)),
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
                    await app.repo.cancelRide(r.id, 'client');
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

// ---------------- Note de la course ----------------

class RateScreen extends StatefulWidget {
  final Ride ride;
  const RateScreen({super.key, required this.ride});
  @override
  State<RateScreen> createState() => _RateScreenState();
}

class _RateScreenState extends State<RateScreen> {
  int _stars = 0;
  final _comment = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final app = context.read<TaxiApp>();
    setState(() => _busy = true);
    try {
      await app.repo.rateRide(widget.ride, _stars, _comment.text.trim());
    } catch (_) {}
    await app.saveLocal({'rated_${widget.ride.id}': '$_stars'});
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.ride;
    final app = context.read<TaxiApp>();
    return Scaffold(
      appBar: AppBar(title: const Text('وصلت بالسلامة 🎉')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        Text('خلّص ${money(r.price)} للشوفور', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 24),
        Text('كيفاش كانت الكورسة مع ${r.driverName ?? 'الشوفور'}؟',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                iconSize: 44,
                tooltip: '$i',
                onPressed: () => setState(() => _stars = i),
                icon: Icon(i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: TC.yellow),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _comment,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'كلمة للشوفور ولا لينا (اختياري)'),
        ),
        const SizedBox(height: 20),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: TC.yellow,
              foregroundColor: TC.black,
              minimumSize: const Size.fromHeight(54)),
          onPressed: (_stars == 0 || _busy) ? null : _send,
          child: Text(_busy ? 'لحظة…' : 'ابعث'),
        ),
        TextButton(
          onPressed: _busy ? null : () => app.saveLocal({'rated_${r.id}': 'skip'}),
          child: const Text('موش توا'),
        ),
      ]),
    );
  }
}
