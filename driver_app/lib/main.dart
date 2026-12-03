import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tl_core/tl_core.dart';
import 'online_service.dart';

Future<void> main() => runTaxiApp(
      title: 'Limdina Express Livreur',
      prefsKey: 'tl_driver',
      home: DriverRoot(),
    );

class DriverRoot extends StatelessWidget {
  DriverRoot({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<TaxiApp>();
    return StreamBuilder<Driver?>(
      stream: app.repo.watchDriver(app.uid),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return Scaffold(
            backgroundColor: TC.black,
            body: Center(child: CircularProgressIndicator(color: TC.yellow)),
          );
        }
        final d = snap.data;
        if (d == null) return DriverSignup();
        return switch (d.status) {
          DriverStatus.pending => _WaitScreen(
              icon: Icons.hourglass_top,
              title: tr('التسجيل متاعك وصل ✓', 'Inscription envoyée ✓'),
              text: tr('الـAdmin باش يثبّت فيه ويقبلك. كي يقبلك تتحلّك الخدمة وحدها هوني.', 'L’Admin va vérifier et te valider. Une fois validé, ton espace s’ouvre ici automatiquement.')),
          DriverStatus.blocked => _WaitScreen(
              icon: Icons.block,
              title: tr('الكونت متاعك موقوف', 'Ton compte est bloqué'),
              text: tr('اتّصل بالـAdmin متاع Limdina Express.', 'Contacte l’Admin de Limdina Express.')),
          DriverStatus.approved => DriverHome(driver: d),
        };
      },
    );
  }
}

class _WaitScreen extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  _WaitScreen({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: TC.black,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(28),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              LangButton(color: TC.yellow),
              Icon(icon, color: TC.yellow, size: 64),
              SizedBox(height: 18),
              Text(title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              SizedBox(height: 10),
              Text(text,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: TC.onDarkMuted, fontSize: 15)),
              SizedBox(height: 24),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => DriverSignup(editing: true))),
                child: Text(tr('بدّل المعلومات متاعي', 'Modifier mes informations'), style: TextStyle(color: TC.yellow)),
              ),
            ]),
          ),
        ),
      );
}

// ---------------- Inscription ----------------

class DriverSignup extends StatefulWidget {
  final bool editing;
  DriverSignup({super.key, this.editing = false});
  @override
  State<DriverSignup> createState() => _DriverSignupState();
}

class _DriverSignupState extends State<DriverSignup> {
  final _form = GlobalKey<FormState>();
  late final TaxiApp app = context.read<TaxiApp>();
  late final _name = TextEditingController(text: app.local['name']);
  late final _phone = TextEditingController(text: app.local['phone']);
  late final _plate = TextEditingController(text: app.local['plate']);
  late final _moto = TextEditingController(text: app.local['moto']);
  late final _license = TextEditingController(text: app.local['taxiLicense']);
  late Vehicle _vehicle = app.local['vehicle'] == 'car' ? Vehicle.car : Vehicle.moto;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _plate, _moto, _license]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final values = {
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'plate': _plate.text.trim(),
      'moto': _moto.text.trim(),
      'vehicle': _vehicle.name,
      'taxiLicense': _vehicle == Vehicle.car ? _license.text.trim() : '',
    };
    try {
      await app.repo.registerDriver(
          name: values['name']!,
          phone: values['phone']!,
          plate: values['plate']!,
          moto: values['moto']!,
          vehicle: _vehicle,
          taxiLicense: values['taxiLicense']!);
      await app.saveLocal(values);
      if (mounted && widget.editing) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('ما تسجّلش. ثبّت في الإنترنت وعاود.', 'Non enregistré. Vérifie ta connexion et réessaie.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: TC.black,
      appBar: widget.editing ? AppBar(title: Text(tr('المعلومات متاعي', 'Mes informations'))) : null,
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(padding: EdgeInsets.fromLTRB(24, 32, 24, 24), children: [
            if (!widget.editing) Align(alignment: AlignmentDirectional.centerEnd, child: LangButton()),
            if (!widget.editing) ...[
              Container(
                width: 72,
                height: 72,
                decoration:
                    BoxDecoration(color: TC.yellow, borderRadius: BorderRadius.circular(20)),
                child: Icon(Icons.sports_motorsports, size: 42, color: TC.black),
              ),
              SizedBox(height: 18),
Text(TaxiConfig.version, style: TextStyle(color: TC.onDarkMuted, fontSize: 12)),
              Text('Limdina Express · Livreur',
                  style: t.headlineSmall?.copyWith(color: Colors.white)),
              Text(tr('سجّل باش تخدم معانا', 'Inscris-toi pour travailler avec nous'), style: TextStyle(color: TC.onDarkMuted)),
              SizedBox(height: 28),
            ],
            Text(tr('شنوة تسوق؟', 'Que conduis-tu ?'),
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            SizedBox(height: 8),
            SegmentedButton<Vehicle>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                foregroundColor: Colors.white,
                selectedForegroundColor: TC.black,
                selectedBackgroundColor: TC.yellow,
                side: BorderSide(color: TC.black2),
              ),
              segments: [
                ButtonSegment(
                    value: Vehicle.moto,
                    icon: Icon(Icons.two_wheeler),
                    label: Text(tr('موتو (توصيل)', 'Moto (livraison)'))),
                ButtonSegment(
                    value: Vehicle.car,
                    icon: Icon(Icons.local_taxi),
                    label: Text(tr('تاكسي (كرهبة)', 'Taxi (voiture)'))),
              ],
              selected: {_vehicle},
              // Le véhicule est validé par l'admin : il ne change plus après l'inscription.
              onSelectionChanged:
                  widget.editing ? null : (v) => setState(() => _vehicle = v.first),
            ),
            SizedBox(height: 6),
            Text(
                _vehicle == Vehicle.car
                    ? tr('التاكسي ياخذ الكورسات والتوصيل الكل. لازم رخصة تاكسي.', 'Le taxi prend les courses et toutes les livraisons. Licence taxi obligatoire.')
                    : tr('الموتو تاخذ التوصيل (colis وشري وجيب)، والتاكسي موتو كان الـAdmin يحلّو.', 'La moto prend les livraisons (colis et courses) ; le taxi moto seulement si l’Admin l’active.'),
                style: TextStyle(color: TC.onDarkMuted, fontSize: 12)),
            SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: tr('الإسم واللقب', 'Nom et prénom')),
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
            TextFormField(
              controller: _plate,
              decoration: InputDecoration(
                  labelText: _vehicle == Vehicle.car
                      ? tr('نومرو الكرهبة (matricule)', 'Immatriculation de la voiture')
                      : tr('نومرو الموتو (matricule)', 'Immatriculation de la moto')),
              validator: (v) => (v == null || v.trim().isEmpty) ? tr('لازم', 'Obligatoire') : null,
            ),
            SizedBox(height: 12),
            TextFormField(
              controller: _moto,
              decoration: InputDecoration(
                  labelText: _vehicle == Vehicle.car ? tr('نوع الكرهبة واللون', 'Modèle et couleur de la voiture') : tr('نوع الموتو واللون', 'Modèle et couleur de la moto')),
            ),
            if (_vehicle == Vehicle.car) ...[
              SizedBox(height: 12),
              TextFormField(
                controller: _license,
                readOnly: widget.editing,
                decoration: InputDecoration(labelText: tr('نومرو رخصة التاكسي', 'Numéro de licence taxi')),
                validator: (v) => (v == null || v.trim().length < 3) ? tr('لازم رخصة تاكسي', 'Licence taxi obligatoire') : null,
              ),
            ],
            SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: TC.yellow,
                  foregroundColor: TC.black,
                  minimumSize: Size.fromHeight(54)),
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? tr('لحظة…', 'Un instant…') : (widget.editing ? tr('سجّل', 'Enregistrer') : tr('ابعث التسجيل', 'Envoyer l’inscription'))),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------- Accueil chauffeur ----------------

class DriverHome extends StatefulWidget {
  final Driver driver;
  DriverHome({super.key, required this.driver});
  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  Timer? _timer;
  GeoPoint2? _pos;
  String? _activeRideId;
  late final TaxiApp app = context.read<TaxiApp>();

  StreamSubscription<List<Ride>>? _alerts;
  Set<String>? _seen;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(Duration(seconds: 20), (_) => _tick());
    if (widget.driver.online) OnlineService.start();
    // Alerte (son + notification) à chaque nouvelle demande quand en ligne.
    _alerts = app.repo.watchOpenRides().listen((rides) {
      final ids = rides.map((r) => r.id).toSet();
      final seen = _seen;
      _seen = {...?seen, ...ids};
      if (seen == null || !widget.driver.online || _activeRideId != null) return;
      for (final r in rides) {
        if (!widget.driver.canTake(r)) continue;
        if (!seen.contains(r.id)) {
          OnlineService.running.then((on) {
            if (on) return; // le service « en ligne » envoie déjà la notification
            Notifier.show(tr('كوموند جديدة · ${money(r.price)}', 'Nouvelle commande · ${money(r.price)}'),
              tr('${r.pickupLabel.isEmpty ? tr('حريف', 'client') : r.pickupLabel} ← ${r.destLabel.isEmpty ? '' : r.destLabel} (${r.distanceKm} كم)', '${r.pickupLabel.isEmpty ? tr('حريف', 'client') : r.pickupLabel} ← ${r.destLabel.isEmpty ? '' : r.destLabel} (${r.distanceKm} km)'));
          });
          break;
        }
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _alerts?.cancel();
    super.dispose();
  }

  /// Envoie la position quand le chauffeur est en ligne ou en course.
  Future<void> _tick() async {
    if (!widget.driver.online && _activeRideId == null) return;
    final p = await currentPosition();
    if (p == null || !mounted) return;
    setState(() => _pos = p);
    try {
      await app.repo.updateDriverPosition(widget.driver.id, p, rideId: _activeRideId);
    } catch (_) {}
  }

  Future<void> _toggle(bool on) async {
    final p = on ? await currentPosition() : null;
    if (p != null) setState(() => _pos = p);
    await app.repo.setOnline(widget.driver.id, on, p);
    if (on) {
      await OnlineService.start();
    } else {
      await OnlineService.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.driver;
    return StreamBuilder<List<Ride>>(
      stream: app.repo.watchDriverRides(d.id),
      builder: (context, snap) {
        final mine = snap.data ?? const <Ride>[];
        Ride? active;
        for (final r in mine) {
          if (r.status.isActive) {
            active = r;
            break;
          }
        }
        _activeRideId = active?.id;
        if (active != null) return DriverRideScreen(ride: active, myPos: _pos);

        final now = DateTime.now();
        final today = mine.where((r) =>
            r.status == RideStatus.completed &&
            r.createdAt.year == now.year &&
            r.createdAt.month == now.month &&
            r.createdAt.day == now.day);
        final gross = today.fold(0.0, (s, r) => s + r.price);
        final net = app.settings.driverShare(gross);

        return Scaffold(
          appBar: AppBar(
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.name),
              Text('${d.vehicleLabel} · ${d.ratingLabel}',
                  style: TextStyle(fontSize: 12, color: TC.yellow)),
            ]),
            actions: [
              LangButton(),
              IconButton(
                tooltip: tr('المعلومات متاعي', 'Mes informations'),
                icon: Icon(Icons.person_outline),
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => DriverSignup(editing: true))),
              ),
            ],
          ),
          body: Column(children: [
            Container(
              color: TC.black,
              padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(children: [
                Material(
                  color: d.online ? TC.green : TC.black2,
                  borderRadius: BorderRadius.circular(16),
                  child: SwitchListTile(
                    value: d.online,
                    onChanged: _toggle,
                    activeThumbColor: Colors.white,
                    title: Text(d.online ? tr('En ligne: تستقبل في الكوموندات', 'En ligne : tu reçois les commandes') : 'Hors ligne',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    subtitle: Text(
                        d.online ? tr('سكّرها كي تحب ترتاح', 'Désactive quand tu veux faire une pause') : tr('حلّها باش تبدا تخدم', 'Active-le pour commencer'),
                        style: TextStyle(color: TC.onDarkMuted)),
                  ),
                ),
                SizedBox(height: 10),
                Row(children: [
                  _Stat(tr('كوموندات اليوم', 'Commandes du jour'), '${today.length}'),
                  SizedBox(width: 8),
                  _Stat(tr('لمّيت', 'Encaissé'), money(gross)),
                  SizedBox(width: 8),
                  _Stat(tr('ربحك', 'Ton gain'), money(net)),
                ]),
              ]),
            ),
            Expanded(
              child: !d.online
                  ? EmptyState(
                      icon: Icons.power_settings_new,
                      text: tr('حلّ "En ligne" الفوق باش تشوف الكوموندات اللي يطلبوها الحرفاء.', 'Active « En ligne » en haut pour voir les commandes des clients.'))
                  : StreamBuilder<List<Ride>>(
                      stream: app.repo.watchOpenRides(),
                      builder: (context, s2) {
                        var open = (s2.data ?? const <Ride>[])
                            .where((r) => d.canTake(r))
                            .toList();
                        if (_pos != null) {
                          open = [...open]..sort((a, b) =>
                              roadKm(_pos!, a.pickup).compareTo(roadKm(_pos!, b.pickup)));
                        }
                        if (open.isEmpty) {
                          return EmptyState(
                              icon: Icons.two_wheeler,
                              text: tr('ما فما حتى طلب توا. كي يطلب حريف يظهرلك هوني ديراكت.', 'Aucune demande pour l’instant. Les nouvelles apparaîtront ici.'));
                        }
                        return ListView(padding: EdgeInsets.all(16), children: [
                          for (final r in open) _RequestCard(ride: r, driver: d, myPos: _pos),
                        ]);
                      },
                    ),
            ),
          ]),
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  _Stat(this.label, this.value);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(color: TC.black2, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: TC.onDarkMuted, fontSize: 12)),
            FittedBox(
              child: Text(value,
                  style: TextStyle(
                      color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      );
}

class _RequestCard extends StatefulWidget {
  final Ride ride;
  final Driver driver;
  final GeoPoint2? myPos;
  _RequestCard({required this.ride, required this.driver, required this.myPos});
  @override
  State<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<_RequestCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.ride;
    final app = context.read<TaxiApp>();
    final away = widget.myPos == null ? null : roadKm(widget.myPos!, r.pickup);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(r.clientName,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          Text(money(r.price),
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        ]),
        SizedBox(height: 6),
        Text(
            r.kind == OrderKind.ride
                ? '${r.motoRide ? tr('🏍️ تاكسي موتو', '🏍️ Taxi moto') : tr('🚕 تاكسي', '🚕 Taxi')} · ${r.passengers} ${r.passengers > 1 ? tr('عباد', 'personnes') : tr('واحد', 'personne')}${r.item.isEmpty ? '' : ' · ${r.item}'}'
                : '${r.kind.label}: ${r.item}',
            style: TextStyle(fontWeight: FontWeight.w700)),
        if (r.kind == OrderKind.errand)
          Text(tr('تخلّص السلعة من جيبك (حتى ${money(r.budget ?? 0)})، والحريف يرجّعهالك', 'Tu avances les articles (jusqu’à ${money(r.budget ?? 0)}) ; le client te rembourse'),
              style: TextStyle(fontSize: 12, color: TC.yellowDark)),
        Text('${r.kind == OrderKind.errand ? tr('الحانوت', 'le magasin') : tr('من', 'De')}: ${r.pickupLabel.isEmpty ? tr('على الكارطة', 'sur la carte') : r.pickupLabel}'
            '${away == null ? '' : tr(' · يبعد عليك $away كم', ' · à $away km')}'),
        Text(tr('لـ: ${r.destLabel.isEmpty ? tr('على الكارطة', 'sur la carte') : r.destLabel} · ${r.distanceKm} كم', 'Vers : ${r.destLabel.isEmpty ? tr('على الكارطة', 'sur la carte') : r.destLabel} · ${r.distanceKm} km')),
        SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: TC.yellow, foregroundColor: TC.black),
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      final messenger = ScaffoldMessenger.of(context);
                      bool ok = false;
                      try {
                        ok = await app.repo.acceptRide(r.id, widget.driver, widget.myPos);
                      } catch (_) {}
                      if (!ok) {
                        messenger.showSnackBar(SnackBar(
                            content: Text(tr('ليفرور آخر خذا الكوموند هاذي قبلك.', 'Un autre livreur l’a prise avant toi.'))));
                      }
                      if (mounted) setState(() => _busy = false);
                    },
              icon: Icon(Icons.check),
              label: Text(_busy ? tr('لحظة…', 'Un instant…') : tr('نقبل', 'Accepter')),
            ),
          ),
          SizedBox(width: 8),
          IconButton.outlined(
            tooltip: tr('شوف على الكارطة', 'Voir sur la carte'),
            onPressed: () => navigateTo(r.pickup),
            icon: Icon(Icons.map_outlined),
          ),
        ]),
      ]),
    );
  }
}

// ---------------- Course en cours (chauffeur) ----------------

class DriverRideScreen extends StatelessWidget {
  final Ride ride;
  final GeoPoint2? myPos;
  DriverRideScreen({super.key, required this.ride, required this.myPos});

  @override
  Widget build(BuildContext context) {
    final app = context.read<TaxiApp>();
    final r = ride;
    final goingToClient = r.status == RideStatus.accepted || r.status == RideStatus.arrived;
    final errand = r.kind == OrderKind.errand;
    final taxi = r.kind == OrderKind.ride;
    final (String next, RideStatus? nextStatus) = switch (r.status) {
      RideStatus.accepted => (
          errand ? tr('وصلت للحانوت', 'Arrivé au magasin') : (taxi ? tr('وصلت للحريف', 'Arrivé chez le client') : tr('وصلت لبلاصة الأخذ', 'Arrivé au point de retrait')),
          RideStatus.arrived
        ),
      RideStatus.arrived => (
          errand ? tr('شريت، ماشي نوصّل', 'Acheté, je livre') : (taxi ? tr('الحريف ركب، نبداو', 'Le client est monté, on part') : tr('خذيت الحاجة، ماشي نوصّل', 'Colis récupéré, je livre')),
          RideStatus.started
        ),
      RideStatus.started => (r.payByCard ? tr('وصلت · مخلّص بالكارطة', 'Livré · déjà payé par carte') : tr('وصلت · خلّصني ${money(r.totalToPay)}', 'Livré · encaisse ${money(r.totalToPay)}'), RideStatus.completed),
      _ => ('', null),
    };

    /// Achats : demander le montant payé avant de partir livrer.
    Future<void> advance() async {
      if (nextStatus == RideStatus.completed) {
        await app.repo.completeRide(r.id, app.settings.commissionPercent);
        return;
      }
      if (nextStatus == RideStatus.started && errand) {
        final cost = await _askCost(context, r.budget, cardLimit: r.payByCard);
        if (cost == null) return;
        await app.repo.setItemsCost(r.id, cost);
      }
      await app.repo.setRideStatus(r.id, nextStatus!);
    }

    return Scaffold(
      appBar: AppBar(title: Text(tr('كوموند #${r.shortId}', 'Commande #${r.shortId}'))),
      body: Column(children: [
        Expanded(
          child: TaxiMap(
            center: myPos ?? r.pickup,
            zoom: 14,
            pins: [
              MapPin(r.pickup,
                  errand ? Icons.storefront : (taxi ? Icons.person_pin_circle : Icons.inventory_2),
                  TC.black),
              MapPin(r.dest, Icons.flag, TC.red),
              if (myPos != null) MapPin(myPos!, Icons.two_wheeler, TC.yellowDark),
            ],
          ),
        ),
        Container(
          color: Colors.white,
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.62),
          child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
                switch (r.status) {
                  RideStatus.accepted =>
                    errand ? tr('امشي للحانوت واشري', 'Va au magasin et achète') : (taxi ? tr('امشي للحريف', 'Va chercher le client') : tr('امشي خوذ الحاجة', 'Va récupérer le colis')),
                  RideStatus.arrived => errand ? tr('اشري الحوايج', 'Achète les articles') : (taxi ? tr('استنّى الحريف', 'Attends le client') : tr('خوذ الحاجة', 'Récupère le colis')),
                  RideStatus.started => taxi ? tr('وصّل الحريف', 'Dépose le client') : tr('وصّلها للحريف', 'Livre-le au client'),
                  _ => r.status.label,
                },
                style: Theme.of(context).textTheme.titleLarge),
            SizedBox(height: 6),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r.serviceLabel}:', style: TextStyle(color: TC.muted, fontSize: 12)),
                Text(
                    taxi
                        ? '${r.passengers} ${r.passengers > 1 ? tr('عباد', 'personnes') : tr('واحد', 'personne')}${r.item.isEmpty ? '' : ' · ${r.item}'}'
                        : r.item,
                    style: TextStyle(fontWeight: FontWeight.w700)),
                if (errand)
                  Text(
                      r.itemsCost != null
                          ? tr('خلّصت: ${money(r.itemsCost!)}', 'Payé : ${money(r.itemsCost!)}')
                          : tr('ما تفوّتش ${money(r.budget ?? 0)}', 'Ne dépasse pas ${money(r.budget ?? 0)}'),
                      style: TextStyle(color: TC.yellowDark, fontWeight: FontWeight.w700)),
                if (r.recipientName.isNotEmpty || r.recipientPhone.isNotEmpty) ...[
                  SizedBox(height: 6),
                  Text(tr('يستلمها: ${r.recipientName}', 'Reçu par : ${r.recipientName}'), style: TextStyle(fontSize: 13)),
                  PhoneLine(phone: r.recipientPhone, label: tr('تليفونو', 'Son téléphone')),
                ],
              ]),
            ),
            Panel(
              child: Row(children: [
                CircleAvatar(backgroundColor: TC.yellowSoft, child: Icon(Icons.person)),
                SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.clientName, style: TextStyle(fontWeight: FontWeight.w800)),
                    PhoneLine(phone: r.clientPhone),
                    Text(
                        goingToClient
                            ? tr('من: ${r.pickupLabel.isEmpty ? tr('شوف الكارطة', 'voir la carte') : r.pickupLabel}', 'De : ${r.pickupLabel.isEmpty ? tr('شوف الكارطة', 'voir la carte') : r.pickupLabel}')
                            : tr('لـ: ${r.destLabel.isEmpty ? tr('شوف الكارطة', 'voir la carte') : r.destLabel}', 'Vers : ${r.destLabel.isEmpty ? tr('شوف الكارطة', 'voir la carte') : r.destLabel}'),
                        style: TextStyle(color: TC.muted, fontSize: 13)),
                  ]),
                ),
                CallButton(phone: r.clientPhone, tooltip: tr('كلّم الحريف', 'Appeler le client')),
              ]),
            ),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => navigateTo(goingToClient ? r.pickup : r.dest),
                  icon: Icon(Icons.navigation_outlined),
                  label: Text(goingToClient
                      ? (taxi ? tr('الطريق للحريف', 'Itinéraire vers le client') : tr('الطريق لبلاصة الأخذ', 'Itinéraire vers le retrait'))
                      : tr('الطريق للوجهة', 'Itinéraire vers la destination')),
                ),
              ),
            ]),
            SizedBox(height: 10),
            if (nextStatus != null)
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: nextStatus == RideStatus.completed ? TC.green : TC.black,
                    minimumSize: Size.fromHeight(54)),
                onPressed: advance,
                child: Text(next),
              ),
            if (r.status != RideStatus.started)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: TC.red),
                onPressed: () async {
                  if (await confirm(context, tr('تلغي الكوموند؟', 'Annuler la commande ?'),
                      body: tr('الحريف باش يتعلم إنك لغيتها.', 'Le client sera prévenu de l’annulation.'), yes: tr('إيه، ألغي', 'Oui, annuler'))) {
                    await app.repo.cancelRide(r.id, 'driver');
                  }
                },
                child: Text(tr('ألغي الكوموند', 'Annuler la commande')),
              ),
          ]),
          ),
        ),
      ]),
    );
  }
}

/// Montant payé au magasin (achats).
/// [cardLimit] : achats payés d'avance par carte, le montant ne peut pas
/// dépasser le plafond payé par le client.
Future<double?> _askCost(BuildContext context, double? budget, {bool cardLimit = false}) async {
  final c = TextEditingController();
  final v = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('قدّاش خلّصت في السلعة؟', 'Combien as-tu payé les articles ?')),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          suffixText: tr('د.ت', 'DT'),
          helperText: budget == null
              ? null
              : (cardLimit
                  ? tr('مخلّص بالكارطة: ما تفوتش ${money(budget)}', 'Payé par carte : ne dépasse pas ${money(budget)}')
                  : tr('الحريف قال حتى ${money(budget)}', 'Le client a dit jusqu’à ${money(budget)}')),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('بطّل', 'Annuler'))),
        FilledButton(
          onPressed: () {
            final n = double.tryParse(c.text.trim().replaceAll(',', '.'));
            if (n == null || n < 0) return;
            if (cardLimit && budget != null && n > budget) return;
            Navigator.pop(ctx, n);
          },
          child: Text(tr('سجّل', 'Enregistrer')),
        ),
      ],
    ),
  );
  return v;
}
