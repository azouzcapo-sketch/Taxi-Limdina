import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';
import 'package:tl_core/tl_core.dart';

Future<void> main() => runTaxiApp(
      title: 'Limdina Express',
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
          if (me == null || me.blocked) return _Blocked(deleted: me == null || me.deleted);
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
            const Text('اتّصل بـLimdina Express إذا تحب تفهم علاش.',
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
                ? 'ما لقيناش ليفرور فاضي توا. عاود اطلب بعد شوية.'
                : (last.cancelReason == 'driver' || last.cancelReason == 'admin'
                    ? 'الكوموند تلغات. تنجم تعاود تطلب.'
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
            Text('Limdina Express', style: t.headlineSmall?.copyWith(color: Colors.white)),
            const Text('نوصّلولك حوايجك بالموتو، بسرعة وبسوم واضح',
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
      await app.repo.ensureClientProfile(widget.uid);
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

/// Point que l'on règle avec la carte ou la recherche.
enum _Target { from, to }

class _BookingScreenState extends State<BookingScreen> {
  final _map = MapController();
  final _fromNote = TextEditingController();
  final _toNote = TextEditingController();
  final _query = TextEditingController();
  OrderKind _kind = OrderKind.parcel;
  bool _moto = false; // taxi moto (si l'admin l'a ouvert)
  _Target _target = _Target.to;
  GeoPoint2? _me;
  GeoPoint2? _from;
  GeoPoint2? _to;
  bool _locating = true;
  List<Place> _results = const [];
  bool _searching = false;
  Timer? _debounce;
  int _searchSeq = 0;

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
    _fromNote.dispose();
    _toNote.dispose();
    _query.dispose();
    super.dispose();
  }

  void _moveTo(GeoPoint2 p, [double zoom = 15]) {
    try {
      _map.move(ll(p), zoom);
    } catch (_) {}
  }

  /// La position du client sert de départ (colis) ou d'arrivée (achats).
  Future<void> _locate() async {
    setState(() => _locating = true);
    final p = await currentPosition();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _me = p ?? _me ?? defaultCenter;
      if (_kind != OrderKind.errand) {
        _from ??= _me;
      } else {
        _to ??= _me;
      }
    });
    _moveTo(_me!);
    if (p == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('ما لقيناش البلاصة متاعك. فعّل الـGPS، ولا حطّها بيدك على الكارطة.')));
      return;
    }
    final name = await placeName(p);
    if (!mounted || name == null) return;
    final c = _kind != OrderKind.errand ? _fromNote : _toNote;
    if (c.text.isEmpty) c.text = name;
  }

  void _setKind(OrderKind k) {
    if (k == _kind) return;
    setState(() {
      _kind = k;
      _results = const [];
      _query.clear();
      _fromNote.clear();
      _toNote.clear();
      if (k != OrderKind.errand) {
        _from = _me;
        _to = null;
        _target = _Target.to;
      } else {
        _to = _me;
        _from = null;
        _target = _Target.from;
      }
    });
    _locateName();
  }

  Future<void> _locateName() async {
    final p = _me;
    if (p == null) return;
    final name = await placeName(p);
    if (!mounted || name == null) return;
    final c = _kind != OrderKind.errand ? _fromNote : _toNote;
    if (c.text.isEmpty) c.text = name;
  }

  void _onTyped(String q) {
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
    final r = await searchPlaces(q, near: _me);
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

  void _setPoint(GeoPoint2 p, String? name) {
    setState(() {
      if (_target == _Target.from) {
        _from = p;
        if (name != null) _fromNote.text = name;
        if (_to == null) _target = _Target.to;
      } else {
        _to = p;
        if (name != null) _toNote.text = name;
        if (_from == null) _target = _Target.from;
      }
      _results = const [];
      _query.clear();
    });
  }

  void _pickResult(Place p) {
    FocusScope.of(context).unfocus();
    _setPoint(p.point, p.name);
    _moveTo(p.point);
  }

  Future<void> _onTap(GeoPoint2 p) async {
    final target = _target;
    _setPoint(p, null);
    final name = await placeName(p);
    if (!mounted || name == null) return;
    (target == _Target.from ? _fromNote : _toNote).text = name;
  }

  Future<void> _continue(TaxiApp app, double km, double price, bool motoRide) async {
    final details = await showModalBottomSheet<_Details>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DetailsSheet(kind: _kind, price: price, maxPassengers: motoRide ? 1 : 4),
    );
    if (details == null || !mounted) return;
    try {
      await app.repo.requestRide(Ride(
        id: '',
        clientId: app.uid,
        clientName: app.local['name'] ?? '',
        clientPhone: app.local['phone'] ?? '',
        pickup: _from!,
        pickupLabel: _fromNote.text.trim(),
        dest: _to!,
        destLabel: _toNote.text.trim(),
        distanceKm: km,
        price: price,
        status: RideStatus.requested,
        createdAt: DateTime.now(),
        kind: _kind,
        item: details.item,
        recipientName: details.recipientName,
        recipientPhone: details.recipientPhone,
        budget: details.budget,
        passengers: details.passengers,
        motoRide: motoRide,
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الطلب ما تعدّاش. ثبّت في الإنترنت وعاود.')));
    }
  }

  Widget _pointRow({
    required _Target t,
    required IconData icon,
    required Color color,
    required String hint,
    required TextEditingController note,
    required bool set,
  }) {
    final active = _target == t;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _target = t),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? TC.yellow : TC.line, width: active ? 2 : 1),
        ),
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: note,
              onTap: () => setState(() => _target = t),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                filled: false,
                hintText: hint,
              ),
            ),
          ),
          Icon(set ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 18, color: set ? TC.green : TC.line),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<TaxiApp>();
    final ready = _from != null && _to != null;
    final km = ready ? roadKm(_from!, _to!) : 0.0;
    final enabled = [for (final k in OrderKind.values) if (app.settings.isOn(k)) k];
    if (enabled.isNotEmpty && !enabled.contains(_kind)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _setKind(enabled.first);
      });
    }
    final st = app.settings;
    // Taxi : voiture, moto, ou les deux selon ce que l'admin a ouvert.
    final motoRide = _kind == OrderKind.ride &&
        st.motoRideOn &&
        (_moto || !st.rideOn);
    final price = st.priceFor(km, _kind, motoRide);
    final errand = _kind == OrderKind.errand;
    final ride = _kind == OrderKind.ride;
    final fromHint = errand
        ? 'منين نشريو؟ (حانوت، صيدلية…)'
        : (ride ? 'وين انت؟' : 'منين ناخذوها؟');
    final toHint = errand ? 'وين نجيبوها؟' : (ride ? 'لوين ماشي؟' : 'لوين نوصّلوها؟');
    final targetLabel = _target == _Target.from
        ? (errand ? 'الحانوت' : (ride ? 'بلاصتك' : 'بلاصة الأخذ'))
        : (ride ? 'الوجهة' : 'بلاصة التوصيل');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Limdina Express'),
        actions: [
          IconButton(
            tooltip: 'كوموندياتي',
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
        Container(
          color: TC.black,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: enabled.isEmpty
              ? const Text('الخدمات مسكّرة توا. عاود بعد شوية.',
                  style: TextStyle(color: Colors.white))
              : SegmentedButton<OrderKind>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              foregroundColor: Colors.white,
              selectedForegroundColor: TC.black,
              selectedBackgroundColor: TC.yellow,
              side: const BorderSide(color: TC.black2),
            ),
            segments: [
              for (final k in enabled)
                ButtonSegment(
                    value: k,
                    icon: Icon(switch (k) {
                      OrderKind.parcel => Icons.inventory_2_outlined,
                      OrderKind.errand => Icons.shopping_bag_outlined,
                      OrderKind.ride => Icons.local_taxi_outlined,
                    }),
                    label: Text(k.label)),
            ],
            selected: {enabled.contains(_kind) ? _kind : (enabled.isEmpty ? _kind : enabled.first)},
            onSelectionChanged: (v) => _setKind(v.first),
          ),
        ),
        Expanded(
          child: Stack(children: [
            TaxiMap(
              controller: _map,
              center: _me ?? defaultCenter,
              onTap: _onTap,
              pins: [
                if (_from != null)
                  MapPin(_from!,
                      errand ? Icons.storefront : (ride ? Icons.person_pin_circle : Icons.inventory_2),
                      TC.black),
                if (_to != null) MapPin(_to!, Icons.flag, TC.red),
              ],
            ),
            Positioned(
              top: 10,
              left: 10,
              right: 10,
              child: Panel(
                margin: EdgeInsets.zero,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                    controller: _query,
                    textInputAction: TextInputAction.search,
                    onChanged: _onTyped,
                    onSubmitted: (q) {
                      _debounce?.cancel();
                      if (q.trim().length >= 2) _search(q);
                    },
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'لوّج على $targetLabel، ولا نزّل على الكارطة',
                      suffixIcon: _searching
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2)),
                            )
                          : null,
                    ),
                  ),
                  if (_results.isNotEmpty)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(top: 6),
                        itemCount: _results.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final r = _results[i];
                          final d = _me == null ? null : roadKm(_me!, r.point);
                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.place_outlined, color: TC.red),
                            title: Text(r.name,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle:
                                Text(r.detail, maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: d == null ? null : Text('$d كم'),
                            onTap: () => _pickResult(r),
                          );
                        },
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
          padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _pointRow(
                t: _Target.from,
                icon: errand ? Icons.storefront : (ride ? Icons.person_pin_circle : Icons.inventory_2),
                color: TC.black,
                hint: fromHint,
                note: _fromNote,
                set: _from != null),
            const SizedBox(height: 8),
            _pointRow(
                t: _Target.to,
                icon: Icons.flag,
                color: TC.red,
                hint: toHint,
                note: _toNote,
                set: _to != null),
            const SizedBox(height: 10),
            if (ride && st.rideOn && st.motoRideOn)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, icon: Icon(Icons.local_taxi), label: Text('كرهبة')),
                    ButtonSegment(value: true, icon: Icon(Icons.two_wheeler), label: Text('موتو')),
                  ],
                  selected: {_moto},
                  onSelectionChanged: (v) => setState(() => _moto = v.first),
                ),
              ),
            if (ready)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Text('تقريبا $km كم · ${ride ? 'الكورسة' : 'التوصيل'}',
                      style: const TextStyle(color: TC.muted)),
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
              onPressed: ready ? () => _continue(app, km, price, motoRide) : null,
              icon: Icon(ride ? (motoRide ? Icons.two_wheeler : Icons.local_taxi) : Icons.delivery_dining),
              label: Text(ready
                  ? 'كمّل · ${money(price)}'
                  : 'حدّد ${_from == null ? fromHint.replaceAll('؟', '') : toHint.replaceAll('؟', '')}'),
            ),
            const SizedBox(height: 4),
            Text(
                errand
                    ? 'تخلّص الليفرور كاش: السلعة + التوصيل'
                    : (ride ? 'الخلاص كاش للتاكسي' : 'الخلاص كاش للليفرور'),
                style: const TextStyle(color: TC.muted, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }
}

class _Details {
  final String item;
  final String recipientName;
  final String recipientPhone;
  final double? budget;
  final int passengers;
  const _Details(this.item, this.recipientName, this.recipientPhone, this.budget,
      [this.passengers = 1]);
}

/// Ce qu'il faut transporter ou acheter, avant d'envoyer la demande.
class _DetailsSheet extends StatefulWidget {
  final OrderKind kind;
  final double price;
  final int maxPassengers;
  const _DetailsSheet({required this.kind, required this.price, this.maxPassengers = 4});
  @override
  State<_DetailsSheet> createState() => _DetailsSheetState();
}

class _DetailsSheetState extends State<_DetailsSheet> {
  final _form = GlobalKey<FormState>();
  int _passengers = 1;
  final _item = TextEditingController();
  final _rName = TextEditingController();
  final _rPhone = TextEditingController();
  final _budget = TextEditingController();

  @override
  void dispose() {
    for (final c in [_item, _rName, _rPhone, _budget]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final errand = widget.kind == OrderKind.errand;
    final ride = widget.kind == OrderKind.ride;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(ride ? 'قدّاش من واحد؟' : (errand ? 'شنوة نشريولك؟' : 'شنوة نوصّلو؟'),
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              if (ride) ...[
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton.outlined(
                    tooltip: 'نقّص',
                    onPressed: _passengers > 1 ? () => setState(() => _passengers--) : null,
                    icon: const Icon(Icons.remove),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Text('$_passengers',
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  ),
                  IconButton.outlined(
                    tooltip: 'زيد',
                    onPressed: _passengers < widget.maxPassengers
                        ? () => setState(() => _passengers++)
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ]),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _item,
                maxLines: ride ? 2 : 3,
                decoration: InputDecoration(
                  hintText: ride
                      ? 'ملاحظة للشوفور (اختياري): مثلا قدّام الباب الكبير'
                      : (errand
                          ? 'مثلا: 2 خبز، حليب، دواء (ورقة الطبيب عند الليفرور)…'
                          : 'مثلا: ظرف أوراق، مفاتيح، كرتونة صغيرة…'),
                ),
                validator: (v) =>
                    (!ride && (v == null || v.trim().length < 3)) ? 'اكتب شنوة' : null,
              ),
              const SizedBox(height: 12),
              if (ride)
                const SizedBox.shrink()
              else if (errand)
                TextFormField(
                  controller: _budget,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'أقصى ما تحب تصرف على السلعة',
                    suffixText: 'د.ت',
                    helperText: 'الليفرور يخلّص من جيبو، وانت ترجّعلو كي يوصل',
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                    return (n == null || n <= 0) ? 'اكتب مبلغ' : null;
                  },
                )
              else ...[
                const Text('شكون يستلمها؟ (فرّغها إذا انت)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _rName,
                  decoration: const InputDecoration(labelText: 'إسم اللي يستلم'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _rPhone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'تليفونو'),
                ),
              ],
              if (!ride) ...[
                const SizedBox(height: 10),
                const Text(
                  'الموتو تنقل حوايج برك. ممنوع: أشخاص، فلوس كاش، سلاح، مواد خطيرة ولا ممنوعة، وحيوانات.',
                  style: TextStyle(color: TC.red, fontSize: 12),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: TC.yellow,
                    foregroundColor: TC.black,
                    minimumSize: const Size.fromHeight(54)),
                onPressed: () {
                  if (!_form.currentState!.validate()) return;
                  Navigator.pop(
                    context,
                    _Details(
                      _item.text.trim(),
                      _rName.text.trim(),
                      _rPhone.text.trim(),
                      errand ? double.tryParse(_budget.text.trim().replaceAll(',', '.')) : null,
                      _passengers,
                    ),
                  );
                },
                child: Text('${ride ? 'اطلب تاكسي' : 'اطلب ليفرور'} · ${money(widget.price)}'),
              ),
            ],
          ),
        ),
      ),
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
          Notifier.show(r.kind == OrderKind.ride ? 'التاكسي جاي ليك 🚕' : 'ليفرور قبل الكوموند 🏍️',
              '${r.driverName ?? ''} ${r.kind == OrderKind.ride ? 'قبل الكورسة' : (r.kind == OrderKind.errand ? 'ماشي يشري' : 'ماشي ياخذ الحاجة')}.');
        case RideStatus.arrived when r.kind == OrderKind.ride:
          Notifier.show('التاكسي وصل', '${r.driverName ?? ''} يستنّى فيك.');
        case RideStatus.started:
          Notifier.show('الكوموند في الطريق ليك',
              r.kind == OrderKind.errand && r.itemsCost != null
                  ? 'السلعة ${money(r.itemsCost!)} + التوصيل ${money(r.price)}'
                  : '${r.driverName ?? 'الليفرور'} جاي.');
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
      appBar: AppBar(title: Text('كوموند #${r.shortId}')),
      body: Column(children: [
        Expanded(
          child: TaxiMap(
            key: ValueKey(r.driverPos == null),
            center: r.driverPos ?? r.pickup,
            zoom: 14,
            pins: [
              MapPin(
                  r.pickup,
                  switch (r.kind) {
                    OrderKind.errand => Icons.storefront,
                    OrderKind.ride => Icons.person_pin_circle,
                    OrderKind.parcel => Icons.inventory_2,
                  },
                  TC.black),
              MapPin(r.dest, Icons.flag, TC.red),
              if (r.driverPos != null)
                MapPin(r.driverPos!,
                    r.kind == OrderKind.ride && !r.motoRide ? Icons.local_taxi : Icons.two_wheeler,
                    TC.yellowDark),
            ],
          ),
        ),
        Container(
          color: Colors.white,
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6),
          child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              if (r.status == RideStatus.requested)
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: 10),
                  child: SizedBox(
                      width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
                ),
              Expanded(child: Text(r.statusText, style: Theme.of(context).textTheme.titleLarge)),
            ]),
            const SizedBox(height: 10),
            if (r.driverName != null)
              Panel(
                child: Row(children: [
                  CircleAvatar(
                      backgroundColor: TC.yellow,
                      child: Icon(r.kind == OrderKind.ride && !r.motoRide ? Icons.local_taxi : Icons.two_wheeler,
                          color: TC.black)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.driverName!, style: const TextStyle(fontWeight: FontWeight.w800)),
                      PhoneLine(phone: r.driverPhone ?? ''),
                      Text(r.driverRating == null ? 'جديد معانا' : '★ ${r.driverRating}',
                          style: const TextStyle(color: TC.yellowDark, fontWeight: FontWeight.w700)),
                      Text('${r.kind == OrderKind.ride && !r.motoRide ? 'الكرهبة' : 'الموتو'}: ${r.driverPlate ?? ''}',
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(color: TC.muted, fontSize: 13)),
                    ]),
                  ),
                  CallButton(phone: r.driverPhone ?? '', tooltip: 'كلّم'),
                ]),
              ),
            Text(
                r.kind == OrderKind.ride
                    ? '${r.serviceLabel} · ${r.passengers} ${r.passengers > 1 ? 'عباد' : 'واحد'}${r.item.isEmpty ? '' : ' · ${r.item}'}'
                    : '${r.kind.label}: ${r.item}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(
                '${r.pickupLabel.isEmpty ? 'على الكارطة' : r.pickupLabel} ← ${r.destLabel.isEmpty ? 'على الكارطة' : r.destLabel} · ${r.distanceKm} كم',
                style: const TextStyle(color: TC.muted, fontSize: 13)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text(r.kind == OrderKind.ride ? 'الكورسة' : 'التوصيل')),
              Text(money(r.price), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            if (r.kind == OrderKind.errand)
              Row(children: [
                const Expanded(child: Text('السلعة')),
                Text(
                    r.itemsCost != null
                        ? money(r.itemsCost!)
                        : 'حتى ${money(r.budget ?? 0)} (يتحدّد كي يشري)',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            Row(children: [
              const Expanded(
                  child: Text('تخلّص كاش', style: TextStyle(fontWeight: FontWeight.w800))),
              Text(money(r.totalToPay),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            ]),
            if (canCancel) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: TC.red),
                onPressed: () async {
                  if (await confirm(context, 'تلغي الكوموند؟', yes: 'إيه، ألغي')) {
                    await app.repo.cancelRide(r.id, 'client');
                  }
                },
                child: const Text('ألغي'),
              ),
            ],
          ]),
          ),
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
      appBar: AppBar(title: const Text('كومونداتي')),
      body: rides.isEmpty
          ? const EmptyState(icon: Icons.history, text: 'مازلت ما عملت حتى كوموند.')
          : ListView(padding: const EdgeInsets.all(16), children: [
              for (final r in rides)
                Panel(
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r.serviceLabel}: ${r.item.isEmpty ? '#${r.shortId}' : r.item}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                            '${r.createdAt.day}/${r.createdAt.month} · ${r.distanceKm} كم · ${money(r.totalToPay)}',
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
      appBar: AppBar(title: const Text('وصلتك الكوموند 🎉')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        Text('خلّص ${money(r.totalToPay)} للليفرور', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 24),
        Text('كيفاش كان التوصيل مع ${r.driverName ?? 'الليفرور'}؟',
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
          decoration: const InputDecoration(hintText: 'كلمة للليفرور ولا لينا (اختياري)'),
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
