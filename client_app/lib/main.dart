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
      home: ClientRoot(),
    );

class ClientRoot extends StatelessWidget {
  ClientRoot({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<TaxiApp>();
    if (app.uid.isEmpty) return ClientLogin();
    if (!app.repo.emailVerified) return _VerifyEmail();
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

/// Écran affiché tant que le client n'a pas cliqué sur le lien reçu par e-mail.
class _VerifyEmail extends StatefulWidget {
  _VerifyEmail();
  @override
  State<_VerifyEmail> createState() => _VerifyEmailState();
}

class _VerifyEmailState extends State<_VerifyEmail> {
  bool _busy = false;

  Future<void> _check() async {
    final app = context.read<TaxiApp>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final ok = await app.repo.reloadEmailVerified();
      if (ok) {
        app.setUid(app.uid); // reconstruit l'écran
      } else {
        messenger.showSnackBar(SnackBar(
            content: Text(tr('مازلت ما أكّدتش. حلّ الإيمايل اللي بعثناهولك وانزل على الرابط.',
                'Pas encore confirmé. Ouvre l’e-mail reçu et appuie sur le lien.'))));
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(tr('صار مشكل. ثبّت في الإنترنت وعاود.', 'Problème. Vérifie internet et réessaie.'))));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _resend() async {
    final app = context.read<TaxiApp>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await app.repo.sendEmailVerification();
      messenger.showSnackBar(SnackBar(
          content: Text(tr('بعثناه من جديد. ثبّت زادة في Spam.', 'Renvoyé. Regarde aussi dans les spams.'))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(
          content: Text(tr('استنّى شوية قبل ما تعاود تبعث.', 'Attends un peu avant de renvoyer.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<TaxiApp>();
    final email = FirebaseAuth.instance.currentUser?.email ?? '';
    return Scaffold(
      backgroundColor: TC.black,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(alignment: AlignmentDirectional.centerEnd, child: LangButton()),
            Icon(Icons.mark_email_unread_outlined, color: TC.yellow, size: 64),
            SizedBox(height: 16),
            Text(tr('أكّد الإيمايل متاعك', 'Confirme ton e-mail'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            SizedBox(height: 8),
            Text(
                tr('بعثنا رابط لـ $email. حلّ الإيمايل (ثبّت زادة في Spam) وانزل على الرابط، ومن بعد ارجع هوني وانزل "أكّدت".',
                    'On a envoyé un lien à $email. Ouvre l’e-mail (regarde aussi les spams), appuie sur le lien, puis reviens ici et appuie sur « C’est confirmé ».'),
                textAlign: TextAlign.center,
                style: TextStyle(color: TC.onDarkMuted)),
            SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _check,
              child: Text(tr('أكّدت', 'C’est confirmé')),
            ),
            SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
              onPressed: _resend,
              child: Text(tr('ابعثلي الرابط من جديد', 'Renvoyer le lien')),
            ),
            TextButton(
              onPressed: () async {
                await app.repo.signOut();
                await app.clearLocal();
                app.setUid('');
              },
              child: Text(tr('اخرج وبدّل الإيمايل', 'Se déconnecter / changer d’e-mail'), style: TextStyle(color: TC.onDarkMuted)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Blocked extends StatelessWidget {
  final bool deleted;
  _Blocked({required this.deleted});

  @override
  Widget build(BuildContext context) {
    final app = context.read<TaxiApp>();
    return Scaffold(
      backgroundColor: TC.black,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.block, color: TC.yellow, size: 64),
            SizedBox(height: 16),
            Text(deleted ? tr('الكونت هذا تفسخ', 'Ce compte a été supprimé') : tr('الكونت متاعك موقوف', 'Ton compte est bloqué'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            SizedBox(height: 8),
            Text(tr('اتّصل بـLimdina Express إذا تحب تفهم علاش.', 'Contacte Limdina Express pour en savoir plus.'),
                textAlign: TextAlign.center, style: TextStyle(color: TC.onDarkMuted)),
            SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: TC.yellow, foregroundColor: TC.black),
              onPressed: () async {
                await app.repo.signOut();
                await app.clearLocal();
                app.setUid('');
              },
              child: Text(tr('اخرج', 'Se déconnecter')),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ClientRides extends StatelessWidget {
  final TaxiApp app;
  _ClientRides({required this.app});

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
                ? tr('ما لقيناش ليفرور فاضي توا. عاود اطلب بعد شوية.', 'Aucun livreur disponible pour l’instant. Réessaie dans un moment.')
                : (last.cancelReason == 'driver' || last.cancelReason == 'admin'
                    ? tr('الكوموند تلغات. تنجم تعاود تطلب.', 'Commande annulée. Tu peux refaire une demande.')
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
  ClientLogin({super.key});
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
      'invalid-email' => tr('الإيمايل موش صحيح.', 'E-mail invalide.'),
      'user-not-found' || 'wrong-password' || 'invalid-credential' =>
        tr('الإيمايل ولا كلمة السر غالطين.', 'E-mail ou mot de passe incorrect.'),
      'email-already-in-use' => tr('الإيمايل هذا عندو كونت. ادخل بيه، ولا اختار "نسيت كلمة السر".', 'Cet e-mail a déjà un compte. Connecte-toi, ou choisis « Mot de passe oublié ».'),
      'weak-password' => tr('كلمة السر ضعيفة: على الأقل 6 حروف.', 'Mot de passe trop faible : 6 caractères minimum.'),
      'too-many-requests' => tr('برشا محاولات. استنّى شوية وعاود.', 'Trop de tentatives. Attends un peu et réessaie.'),
      'network-request-failed' => tr('ما فماش إنترنت. ثبّت وعاود.', 'Pas d’internet. Vérifie et réessaie.'),
      'operation-not-allowed' => tr('الدخول بالإيمايل مازال ما تفعّلش في Firebase.', 'La connexion par e-mail n’est pas encore activée dans Firebase.'),
      _ => tr('صار مشكل. عاود بعد شوية.', 'Un problème est survenu. Réessaie dans un moment.'),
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
      messenger.showSnackBar(SnackBar(content: Text(tr('اكتب الإيمايل متاعك الفوق، ومن بعد انزل هوني.', 'Écris ton e-mail en haut, puis appuie ici.'))));
      return;
    }
    try {
      await app.repo.resetPassword(email);
      messenger.showSnackBar(SnackBar(
          content: Text(tr('بعثنالك إيمايل لـ $email باش تبدّل كلمة السر. ثبّت زادة في Spam.', 'On t’a envoyé un e-mail à $email pour changer ton mot de passe. Regarde aussi dans les spams.'))));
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
          child: ListView(padding: EdgeInsets.fromLTRB(24, 32, 24, 24), children: [
            Align(alignment: AlignmentDirectional.centerEnd, child: LangButton()),
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: TC.yellow, borderRadius: BorderRadius.circular(20)),
              child: Icon(Icons.two_wheeler, size: 44, color: TC.black),
            ),
            SizedBox(height: 18),
            Text(TaxiConfig.version, style: TextStyle(color: TC.onDarkMuted, fontSize: 12)),
            Text('Limdina Express', style: t.headlineSmall?.copyWith(color: Colors.white)),
            Text(tr('نوصّلولك حوايجك بالموتو، بسرعة وبسوم واضح', 'On livre tes affaires à moto, vite et à prix clair'),
                style: TextStyle(color: TC.onDarkMuted, fontSize: 15)),
            SizedBox(height: 24),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                foregroundColor: Colors.white,
                selectedForegroundColor: TC.black,
                selectedBackgroundColor: TC.yellow,
                side: BorderSide(color: TC.black2),
              ),
              segments: [
                ButtonSegment(value: false, label: Text(tr('عندي كونت', 'J’ai un compte'))),
                ButtonSegment(value: true, label: Text(tr('كونت جديد', 'Nouveau compte'))),
              ],
              selected: {_signup},
              onSelectionChanged: (v) => setState(() => _signup = v.first),
            ),
            SizedBox(height: 20),
            if (_signup) ...[
              TextFormField(
                controller: _name,
                decoration: InputDecoration(labelText: tr('الإسم', 'Nom')),
                validator: (v) => (v == null || v.trim().isEmpty) ? tr('لازم', 'Obligatoire') : null,
              ),
              SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: tr('رقم التليفون', 'Numéro de téléphone')),
                validator: (v) => (v == null || v.replaceAll(RegExp(r'\D'), '').length < 8)
                    ? tr('رقم موش صحيح', 'Nombre invalide')
                    : null,
              ),
              SizedBox(height: 12),
            ],
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              autofillHints: [AutofillHints.email],
              decoration: InputDecoration(labelText: tr('الإيمايل', 'E-mail')),
              validator: (v) => (v == null || !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()))
                  ? tr('إيمايل موش صحيح', 'E-mail invalide')
                  : null,
            ),
            SizedBox(height: 12),
            TextFormField(
              controller: _pass,
              obscureText: _hide,
              textDirection: TextDirection.ltr,
              autofillHints: [_signup ? AutofillHints.newPassword : AutofillHints.password],
              decoration: InputDecoration(
                labelText: tr('كلمة السر', 'Mot de passe'),
                helperText: _signup ? tr('على الأقل 6 حروف', '6 caractères minimum') : null,
                helperStyle: TextStyle(color: TC.onDarkMuted),
                suffixIcon: IconButton(
                  tooltip: _hide ? tr('وري', 'Afficher') : tr('خبّي', 'Masquer'),
                  icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
              validator: (v) => (v == null || v.length < 6) ? tr('على الأقل 6 حروف', '6 caractères minimum') : null,
            ),
            SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: TC.yellow,
                  foregroundColor: TC.black,
                  minimumSize: Size.fromHeight(54)),
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? tr('لحظة…', 'Un instant…') : (_signup ? tr('اعمل الكونت', 'Créer le compte') : tr('ادخل', 'Entrer'))),
            ),
            if (!_signup)
              TextButton(
                onPressed: _busy ? null : _forgot,
                child: Text(tr('نسيت كلمة السر', 'Mot de passe oublié'), style: TextStyle(color: TC.yellow)),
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
  _ProfileLoader({required this.uid});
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
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: TC.black,
        body: Center(child: CircularProgressIndicator(color: TC.yellow)),
      );
}

// ---------------- Réservation ----------------

class BookingScreen extends StatefulWidget {
  final List<Ride> history;
  final String? notice;
  BookingScreen({super.key, required this.history, this.notice});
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
              SnackBar(content: Text(n), duration: Duration(seconds: 6)));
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('ما لقيناش البلاصة متاعك. فعّل الـGPS، ولا حطّها بيدك على الكارطة.', 'Position introuvable. Active le GPS, ou place-la toi-même sur la carte.'))));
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
    _debounce = Timer(Duration(milliseconds: 800), () => _search(q));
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('ما لقيناش البلاصة هاذي. جرّب إسم آخر، ولا نزّل عليها في الكارطة.', 'Lieu introuvable. Essaie un autre nom, ou touche-le sur la carte.'))));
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
          SnackBar(content: Text(tr('الطلب ما تعدّاش. ثبّت في الإنترنت وعاود.', 'La demande n’est pas passée. Vérifie ta connexion et réessaie.'))));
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
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? TC.yellow : TC.line, width: active ? 2 : 1),
        ),
        child: Row(children: [
          Icon(icon, color: color),
          SizedBox(width: 8),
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
        ? tr('منين نشريو؟ (حانوت، صيدلية…)', 'Où acheter ? (épicerie, pharmacie…)')
        : (ride ? tr('وين انت؟', 'Où es-tu ?') : tr('منين ناخذوها؟', 'Où récupérer ?'));
    final toHint = errand ? tr('وين نجيبوها؟', 'Où livrer les achats ?') : (ride ? tr('لوين ماشي؟', 'Où vas-tu ?') : tr('لوين نوصّلوها؟', 'Où livrer ?'));
    final targetLabel = _target == _Target.from
        ? (errand ? tr('الحانوت', 'le magasin') : (ride ? tr('بلاصتك', 'ta position') : tr('بلاصة الأخذ', 'le point de retrait')))
        : (ride ? tr('الوجهة', 'la destination') : tr('بلاصة التوصيل', 'le point de livraison'));
    return Scaffold(
      appBar: AppBar(
        title: Text('Limdina Express'),
        actions: [
          LangButton(),
          IconButton(
            tooltip: tr('كوموندياتي', 'Mes commandes'),
            icon: Icon(Icons.history),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => HistoryScreen(rides: widget.history))),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'logout') {
                if (await confirm(context, tr('تحب تخرج من الكونت؟', 'Se déconnecter du compte ?'))) {
                  await app.repo.signOut();
                  await app.clearLocal();
                  app.setUid('');
                }
              } else if (v == 'delete') {
                await _deleteAccount(context, app);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'logout', child: Text(tr('خروج', 'Se déconnecter'))),
              PopupMenuItem(
                  value: 'delete',
                  child: Text(tr('فسّخ الكونت متاعي', 'Supprimer mon compte'), style: TextStyle(color: TC.red))),
            ],
          ),
        ],
      ),
      body: Column(children: [
        Container(
          color: TC.black,
          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: enabled.isEmpty
              ? Text(tr('الخدمات مسكّرة توا. عاود بعد شوية.', 'Services fermés pour l’instant. Réessaie plus tard.'),
                  style: TextStyle(color: Colors.white))
              : SegmentedButton<OrderKind>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              foregroundColor: Colors.white,
              selectedForegroundColor: TC.black,
              selectedBackgroundColor: TC.yellow,
              side: BorderSide(color: TC.black2),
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
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                      prefixIcon: Icon(Icons.search),
                      hintText: tr('لوّج على $targetLabel، ولا نزّل على الكارطة', 'Chercher $targetLabel, ou touche la carte'),
                      suffixIcon: _searching
                          ? Padding(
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
                      constraints: BoxConstraints(maxHeight: 220),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.only(top: 6),
                        itemCount: _results.length,
                        separatorBuilder: (_, __) => Divider(height: 1),
                        itemBuilder: (_, i) {
                          final r = _results[i];
                          final d = _me == null ? null : roadKm(_me!, r.point);
                          return ListTile(
                            dense: true,
                            leading: Icon(Icons.place_outlined, color: TC.red),
                            title: Text(r.name,
                                style: TextStyle(fontWeight: FontWeight.w700)),
                            subtitle:
                                Text(r.detail, maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: d == null ? null : Text(tr('$d كم', '$d km')),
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
                tooltip: tr('البلاصة متاعي', 'Ma position'),
                onPressed: _locating ? null : _locate,
                child: _locating
                    ? SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(Icons.my_location),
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
            SizedBox(height: 8),
            _pointRow(
                t: _Target.to,
                icon: Icons.flag,
                color: TC.red,
                hint: toHint,
                note: _toNote,
                set: _to != null),
            SizedBox(height: 10),
            if (ride && st.rideOn && st.motoRideOn)
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, icon: Icon(Icons.local_taxi), label: Text(tr('كرهبة', 'Voiture'))),
                    ButtonSegment(value: true, icon: Icon(Icons.two_wheeler), label: Text(tr('موتو', 'Moto'))),
                  ],
                  selected: {_moto},
                  onSelectionChanged: (v) => setState(() => _moto = v.first),
                ),
              ),
            if (ready)
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Text(tr('تقريبا $km كم · ${ride ? tr('الكورسة', 'la course') : tr('التوصيل', 'la livraison')}', 'Environ $km km · ${ride ? tr('الكورسة', 'la course') : tr('التوصيل', 'la livraison')}'),
                      style: TextStyle(color: TC.muted)),
                  Spacer(),
                  Text(money(price),
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                ]),
              ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: TC.yellow,
                  foregroundColor: TC.black,
                  minimumSize: Size.fromHeight(54)),
              onPressed: ready ? () => _continue(app, km, price, motoRide) : null,
              icon: Icon(ride ? (motoRide ? Icons.two_wheeler : Icons.local_taxi) : Icons.delivery_dining),
              label: Text(ready
                  ? tr('كمّل · ${money(price)}', 'Continuer · ${money(price)}')
                  : tr('حدّد ${_from == null ? fromHint.replaceAll(tr('؟', '?'), '') : toHint.replaceAll(tr('؟', '?'), '')}', 'Choisis ${_from == null ? fromHint.replaceAll(tr('؟', '?'), '') : toHint.replaceAll(tr('؟', '?'), '')}')),
            ),
            SizedBox(height: 4),
            Text(
                errand
                    ? tr('تخلّص الليفرور كاش: السلعة + التوصيل', 'Paie le livreur en cash : articles + livraison')
                    : (ride ? tr('الخلاص كاش للتاكسي', 'Paiement en cash au taxi') : tr('الخلاص كاش للليفرور', 'Paiement en cash au livreur')),
                style: TextStyle(color: TC.muted, fontSize: 12)),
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
  _Details(this.item, this.recipientName, this.recipientPhone, this.budget,
      [this.passengers = 1]);
}

/// Ce qu'il faut transporter ou acheter, avant d'envoyer la demande.
class _DetailsSheet extends StatefulWidget {
  final OrderKind kind;
  final double price;
  final int maxPassengers;
  _DetailsSheet({required this.kind, required this.price, this.maxPassengers = 4});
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
              Text(ride ? tr('قدّاش من واحد؟', 'Combien de personnes ?') : (errand ? tr('شنوة نشريولك؟', 'Que faut-il acheter ?') : tr('شنوة نوصّلو؟', 'Qu’est-ce qu’on livre ?')),
                  style: Theme.of(context).textTheme.titleLarge),
              SizedBox(height: 12),
              if (ride) ...[
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton.outlined(
                    tooltip: tr('نقّص', 'Moins'),
                    onPressed: _passengers > 1 ? () => setState(() => _passengers--) : null,
                    icon: Icon(Icons.remove),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 18),
                    child: Text('$_passengers',
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  ),
                  IconButton.outlined(
                    tooltip: tr('زيد', 'Plus'),
                    onPressed: _passengers < widget.maxPassengers
                        ? () => setState(() => _passengers++)
                        : null,
                    icon: Icon(Icons.add),
                  ),
                ]),
                SizedBox(height: 12),
              ],
              TextFormField(
                controller: _item,
                maxLines: ride ? 2 : 3,
                decoration: InputDecoration(
                  hintText: ride
                      ? tr('ملاحظة للشوفور (اختياري): مثلا قدّام الباب الكبير', 'Note pour le chauffeur (facultatif) : ex. devant la grande porte')
                      : (errand
                          ? tr('مثلا: 2 خبز، حليب، دواء (ورقة الطبيب عند الليفرور)…', 'Ex. : 2 pains, lait, médicament (ordonnance remise au livreur)…')
                          : tr('مثلا: ظرف أوراق، مفاتيح، كرتونة صغيرة…', 'Ex. : enveloppe, clés, petit carton…')),
                ),
                validator: (v) =>
                    (!ride && (v == null || v.trim().length < 3)) ? tr('اكتب شنوة', 'Écris quoi') : null,
              ),
              SizedBox(height: 12),
              if (ride)
                SizedBox.shrink()
              else if (errand)
                TextFormField(
                  controller: _budget,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: tr('أقصى ما تحب تصرف على السلعة', 'Montant maximum pour les articles'),
                    suffixText: tr('د.ت', 'DT'),
                    helperText: tr('الليفرور يخلّص من جيبو، وانت ترجّعلو كي يوصل', 'Le livreur avance l’argent, tu le rembourses à la livraison'),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                    return (n == null || n <= 0) ? tr('اكتب مبلغ', 'Écris un montant') : null;
                  },
                )
              else ...[
                Text(tr('شكون يستلمها؟ (فرّغها إذا انت)', 'Qui le reçoit ? (laisse vide si c’est toi)'),
                    style: TextStyle(fontWeight: FontWeight.w700)),
                SizedBox(height: 8),
                TextFormField(
                  controller: _rName,
                  decoration: InputDecoration(labelText: tr('إسم اللي يستلم', 'Nom du destinataire')),
                ),
                SizedBox(height: 8),
                TextFormField(
                  controller: _rPhone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(labelText: tr('تليفونو', 'Son téléphone')),
                ),
              ],
              if (!ride) ...[
                SizedBox(height: 10),
                Text(
                  tr('الموتو تنقل حوايج برك. ممنوع: أشخاص، فلوس كاش، سلاح، مواد خطيرة ولا ممنوعة، وحيوانات.', 'La moto transporte seulement des objets. Interdit : personnes, argent liquide, armes, produits dangereux ou illégaux, animaux.'),
                  style: TextStyle(color: TC.red, fontSize: 12),
                ),
              ],
              SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: TC.yellow,
                    foregroundColor: TC.black,
                    minimumSize: Size.fromHeight(54)),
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
                child: Text('${ride ? tr('اطلب تاكسي', 'Commander un taxi') : tr('اطلب ليفرور', 'Commander un livreur')} · ${money(widget.price)}'),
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
  RideScreen({super.key, required this.ride});
  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(Duration(seconds: 15), (_) => _checkTimeout());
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
          Notifier.show(r.kind == OrderKind.ride ? tr('التاكسي جاي ليك 🚕', 'Le taxi arrive 🚕') : tr('ليفرور قبل الكوموند 🏍️', 'Un livreur a accepté 🏍️'),
              '${r.driverName ?? ''} ${r.kind == OrderKind.ride ? tr('قبل الكورسة', 'a accepté la course') : (r.kind == OrderKind.errand ? tr('ماشي يشري', 'va acheter') : tr('ماشي ياخذ الحاجة', 'va récupérer le colis'))}.');
        case RideStatus.arrived when r.kind == OrderKind.ride:
          Notifier.show(tr('التاكسي وصل', 'Le taxi est arrivé'), tr('${r.driverName ?? ''} يستنّى فيك.', '${r.driverName ?? ''} t’attend.'));
        case RideStatus.started:
          Notifier.show(tr('الكوموند في الطريق ليك', 'Ta commande est en route'),
              r.kind == OrderKind.errand && r.itemsCost != null
                  ? tr('السلعة ${money(r.itemsCost!)} + التوصيل ${money(r.price)}', 'Articles ${money(r.itemsCost!)} + livraison ${money(r.price)}')
                  : tr('${r.driverName ?? tr('الليفرور', 'le livreur')} جاي.', '${r.driverName ?? tr('الليفرور', 'le livreur')} arrive.'));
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
      appBar: AppBar(title: Text(tr('كوموند #${r.shortId}', 'Commande #${r.shortId}'))),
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
                Padding(
                  padding: EdgeInsetsDirectional.only(end: 10),
                  child: SizedBox(
                      width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
                ),
              Expanded(child: Text(r.statusText, style: Theme.of(context).textTheme.titleLarge)),
            ]),
            SizedBox(height: 10),
            if (r.driverName != null)
              Panel(
                child: Row(children: [
                  CircleAvatar(
                      backgroundColor: TC.yellow,
                      child: Icon(r.kind == OrderKind.ride && !r.motoRide ? Icons.local_taxi : Icons.two_wheeler,
                          color: TC.black)),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.driverName!, style: TextStyle(fontWeight: FontWeight.w800)),
                      PhoneLine(phone: r.driverPhone ?? ''),
                      Text(r.driverRating == null ? tr('جديد معانا', 'Nouveau') : '★ ${r.driverRating}',
                          style: TextStyle(color: TC.yellowDark, fontWeight: FontWeight.w700)),
                      Text('${r.kind == OrderKind.ride && !r.motoRide ? tr('الكرهبة', 'Voiture') : tr('الموتو', 'Moto')}: ${r.driverPlate ?? ''}',
                          textDirection: TextDirection.rtl,
                          style: TextStyle(color: TC.muted, fontSize: 13)),
                    ]),
                  ),
                  CallButton(phone: r.driverPhone ?? '', tooltip: tr('كلّم', 'Appeler')),
                ]),
              ),
            Text(
                r.kind == OrderKind.ride
                    ? '${r.serviceLabel} · ${r.passengers} ${r.passengers > 1 ? tr('عباد', 'personnes') : tr('واحد', 'personne')}${r.item.isEmpty ? '' : ' · ${r.item}'}'
                    : '${r.kind.label}: ${r.item}',
                style: TextStyle(fontWeight: FontWeight.w600)),
            Text(
                tr('${r.pickupLabel.isEmpty ? tr('على الكارطة', 'sur la carte') : r.pickupLabel} ← ${r.destLabel.isEmpty ? tr('على الكارطة', 'sur la carte') : r.destLabel} · ${r.distanceKm} كم', '${r.pickupLabel.isEmpty ? tr('على الكارطة', 'sur la carte') : r.pickupLabel} ← ${r.destLabel.isEmpty ? tr('على الكارطة', 'sur la carte') : r.destLabel} · ${r.distanceKm} km'),
                style: TextStyle(color: TC.muted, fontSize: 13)),
            SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text(r.kind == OrderKind.ride ? tr('الكورسة', 'la course') : tr('التوصيل', 'la livraison'))),
              Text(money(r.price), style: TextStyle(fontWeight: FontWeight.w700)),
            ]),
            if (r.kind == OrderKind.errand)
              Row(children: [
                Expanded(child: Text(tr('السلعة', 'Articles'))),
                Text(
                    r.itemsCost != null
                        ? money(r.itemsCost!)
                        : tr('حتى ${money(r.budget ?? 0)} (يتحدّد كي يشري)', 'jusqu’à ${money(r.budget ?? 0)} (fixé à l’achat)'),
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ]),
            Row(children: [
              Expanded(
                  child: Text(tr('تخلّص كاش', 'Payer en cash'), style: TextStyle(fontWeight: FontWeight.w800))),
              Text(money(r.totalToPay),
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            ]),
            if (canCancel) ...[
              SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: TC.red),
                onPressed: () async {
                  if (await confirm(context, tr('تلغي الكوموند؟', 'Annuler la commande ?'), yes: tr('إيه، ألغي', 'Oui, annuler'))) {
                    await app.repo.cancelRide(r.id, 'client');
                  }
                },
                child: Text(tr('ألغي', 'Annuler')),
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
  HistoryScreen({super.key, required this.rides});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('كومونداتي', 'Mes commandes'))),
      body: rides.isEmpty
          ? EmptyState(icon: Icons.history, text: tr('مازلت ما عملت حتى كوموند.', 'Aucune commande pour l’instant.'))
          : ListView(padding: EdgeInsets.all(16), children: [
              for (final r in rides)
                Panel(
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r.serviceLabel}: ${r.item.isEmpty ? '#${r.shortId}' : r.item}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                            tr('${r.createdAt.day}/${r.createdAt.month} · ${r.distanceKm} كم · ${money(r.totalToPay)}', '${r.createdAt.day}/${r.createdAt.month} · ${r.distanceKm} km · ${money(r.totalToPay)}'),
                            style: TextStyle(color: TC.muted, fontSize: 13)),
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
  RateScreen({super.key, required this.ride});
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
      appBar: AppBar(title: Text(tr('وصلتك الكوموند 🎉', 'Ta commande est livrée 🎉'))),
      body: ListView(padding: EdgeInsets.all(24), children: [
        Text(tr('خلّص ${money(r.totalToPay)} للليفرور', 'Paie ${money(r.totalToPay)} au livreur'), style: Theme.of(context).textTheme.titleLarge),
        SizedBox(height: 24),
        Text(tr('كيفاش كان التوصيل مع ${r.driverName ?? tr('الليفرور', 'le livreur')}؟', 'Comment s’est passée la livraison avec ${r.driverName ?? tr('الليفرور', 'le livreur')}?'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        SizedBox(height: 12),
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
        SizedBox(height: 12),
        TextField(
          controller: _comment,
          maxLines: 3,
          decoration: InputDecoration(hintText: tr('كلمة للليفرور ولا لينا (اختياري)', 'Un mot pour le livreur ou pour nous (facultatif)')),
        ),
        SizedBox(height: 20),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: TC.yellow,
              foregroundColor: TC.black,
              minimumSize: Size.fromHeight(54)),
          onPressed: (_stars == 0 || _busy) ? null : _send,
          child: Text(_busy ? tr('لحظة…', 'Un instant…') : tr('ابعث', 'Envoyer')),
        ),
        TextButton(
          onPressed: _busy ? null : () => app.saveLocal({'rated_${r.id}': 'skip'}),
          child: Text(tr('موش توا', 'Plus tard')),
        ),
      ]),
    );
  }
}


/// Suppression du compte par le client lui-même.
Future<void> _deleteAccount(BuildContext context, TaxiApp app) async {
  final pass = TextEditingController();
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('تفسخ الكونت متاعك؟', 'Supprimer ton compte ?')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(tr('الإسم والتليفون والإيمايل متاعك يتفسخو بالكل، وما تنجمش ترجّع الكونت.',
            'Ton nom, ton téléphone et ton e-mail seront supprimés définitivement. Le compte ne pourra pas être récupéré.')),
        SizedBox(height: 12),
        TextField(
          controller: pass,
          obscureText: true,
          decoration: InputDecoration(labelText: tr('كلمة السر باش تأكّد', 'Mot de passe pour confirmer')),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('لا', 'Annuler'))),
        TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('فسّخ', 'Supprimer'), style: TextStyle(color: TC.red))),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await app.repo.deleteMyAccount(pass.text);
    await app.clearLocal();
    app.setUid('');
    messenger.showSnackBar(SnackBar(content: Text(tr('الكونت متاعك تفسخ.', 'Ton compte a été supprimé.'))));
  } on FirebaseAuthException catch (e) {
    final wrong = e.code == 'wrong-password' || e.code == 'invalid-credential';
    messenger.showSnackBar(SnackBar(
        content: Text(wrong
            ? tr('كلمة السر غالطة.', 'Mot de passe incorrect.')
            : tr('صار مشكل. عاود بعد شوية.', 'Un problème est survenu. Réessaie plus tard.'))));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(tr('صار مشكل. عاود بعد شوية.', 'Un problème est survenu. Réessaie plus tard.'))));
  }
}
