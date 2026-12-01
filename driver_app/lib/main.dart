import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tl_core/tl_core.dart';

Future<void> main() => runTaxiApp(
      title: 'Limdina Express Livreur',
      prefsKey: 'tl_driver',
      home: const DriverRoot(),
    );

class DriverRoot extends StatelessWidget {
  const DriverRoot({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<TaxiApp>();
    return StreamBuilder<Driver?>(
      stream: app.repo.watchDriver(app.uid),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Scaffold(
            backgroundColor: TC.black,
            body: Center(child: CircularProgressIndicator(color: TC.yellow)),
          );
        }
        final d = snap.data;
        if (d == null) return const DriverSignup();
        return switch (d.status) {
          DriverStatus.pending => const _WaitScreen(
              icon: Icons.hourglass_top,
              title: 'التسجيل متاعك وصل ✓',
              text: 'الـAdmin باش يثبّت فيه ويقبلك. كي يقبلك تتحلّك الخدمة وحدها هوني.'),
          DriverStatus.blocked => const _WaitScreen(
              icon: Icons.block,
              title: 'الكونت متاعك موقوف',
              text: 'اتّصل بالـAdmin متاع Limdina Express.'),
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
  const _WaitScreen({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: TC.black,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: TC.yellow, size: 64),
              const SizedBox(height: 18),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: TC.onDarkMuted, fontSize: 15)),
              const SizedBox(height: 24),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DriverSignup(editing: true))),
                child: const Text('بدّل المعلومات متاعي', style: TextStyle(color: TC.yellow)),
              ),
            ]),
          ),
        ),
      );
}

// ---------------- Inscription ----------------

class DriverSignup extends StatefulWidget {
  final bool editing;
  const DriverSignup({super.key, this.editing = false});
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
          const SnackBar(content: Text('ما تسجّلش. ثبّت في الإنترنت وعاود.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: TC.black,
      appBar: widget.editing ? AppBar(title: const Text('المعلومات متاعي')) : null,
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 32, 24, 24), children: [
            if (!widget.editing) ...[
              Container(
                width: 72,
                height: 72,
                decoration:
                    BoxDecoration(color: TC.yellow, borderRadius: BorderRadius.circular(20)),
                child: const Icon(Icons.sports_motorsports, size: 42, color: TC.black),
              ),
              const SizedBox(height: 18),
const Text(TaxiConfig.version, style: TextStyle(color: TC.onDarkMuted, fontSize: 12)),
              Text('Limdina Express · Livreur',
                  style: t.headlineSmall?.copyWith(color: Colors.white)),
              const Text('سجّل باش تخدم معانا', style: TextStyle(color: TC.onDarkMuted)),
              const SizedBox(height: 28),
            ],
            const Text('شنوة تسوق؟',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SegmentedButton<Vehicle>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                foregroundColor: Colors.white,
                selectedForegroundColor: TC.black,
                selectedBackgroundColor: TC.yellow,
                side: const BorderSide(color: TC.black2),
              ),
              segments: const [
                ButtonSegment(
                    value: Vehicle.moto,
                    icon: Icon(Icons.two_wheeler),
                    label: Text('موتو (توصيل)')),
                ButtonSegment(
                    value: Vehicle.car,
                    icon: Icon(Icons.local_taxi),
                    label: Text('تاكسي (كرهبة)')),
              ],
              selected: {_vehicle},
              // Le véhicule est validé par l'admin : il ne change plus après l'inscription.
              onSelectionChanged:
                  widget.editing ? null : (v) => setState(() => _vehicle = v.first),
            ),
            const SizedBox(height: 6),
            Text(
                _vehicle == Vehicle.car
                    ? 'التاكسي ياخذ الكورسات والتوصيل الكل. لازم رخصة تاكسي.'
                    : 'الموتو تاخذ التوصيل (colis وشري وجيب)، والتاكسي موتو كان الـAdmin يحلّو.',
                style: const TextStyle(color: TC.onDarkMuted, fontSize: 12)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'الإسم واللقب'),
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
            TextFormField(
              controller: _plate,
              decoration: InputDecoration(
                  labelText: _vehicle == Vehicle.car
                      ? 'نومرو الكرهبة (matricule)'
                      : 'نومرو الموتو (matricule)'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'لازم' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _moto,
              decoration: InputDecoration(
                  labelText: _vehicle == Vehicle.car ? 'نوع الكرهبة واللون' : 'نوع الموتو واللون'),
            ),
            if (_vehicle == Vehicle.car) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _license,
                readOnly: widget.editing,
                decoration: const InputDecoration(labelText: 'نومرو رخصة التاكسي'),
                validator: (v) => (v == null || v.trim().length < 3) ? 'لازم رخصة تاكسي' : null,
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: TC.yellow,
                  foregroundColor: TC.black,
                  minimumSize: const Size.fromHeight(54)),
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'لحظة…' : (widget.editing ? 'سجّل' : 'ابعث التسجيل')),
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
  const DriverHome({super.key, required this.driver});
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
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _tick());
    // Alerte (son + notification) à chaque nouvelle demande quand en ligne.
    _alerts = app.repo.watchOpenRides().listen((rides) {
      final ids = rides.map((r) => r.id).toSet();
      final seen = _seen;
      _seen = {...?seen, ...ids};
      if (seen == null || !widget.driver.online || _activeRideId != null) return;
      for (final r in rides) {
        if (!widget.driver.canTake(r)) continue;
        if (!seen.contains(r.id)) {
          Notifier.show('كوموند جديدة · ${money(r.price)}',
              '${r.pickupLabel.isEmpty ? 'حريف' : r.pickupLabel} ← ${r.destLabel.isEmpty ? '' : r.destLabel} (${r.distanceKm} كم)');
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
                  style: const TextStyle(fontSize: 12, color: TC.yellow)),
            ]),
            actions: [
              IconButton(
                tooltip: 'المعلومات متاعي',
                icon: const Icon(Icons.person_outline),
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DriverSignup(editing: true))),
              ),
            ],
          ),
          body: Column(children: [
            Container(
              color: TC.black,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(children: [
                Material(
                  color: d.online ? TC.green : TC.black2,
                  borderRadius: BorderRadius.circular(16),
                  child: SwitchListTile(
                    value: d.online,
                    onChanged: _toggle,
                    activeThumbColor: Colors.white,
                    title: Text(d.online ? 'En ligne: تستقبل في الكوموندات' : 'Hors ligne',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    subtitle: Text(
                        d.online ? 'سكّرها كي تحب ترتاح' : 'حلّها باش تبدا تخدم',
                        style: const TextStyle(color: TC.onDarkMuted)),
                  ),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  _Stat('كوموندات اليوم', '${today.length}'),
                  const SizedBox(width: 8),
                  _Stat('لمّيت', money(gross)),
                  const SizedBox(width: 8),
                  _Stat('ربحك', money(net)),
                ]),
              ]),
            ),
            Expanded(
              child: !d.online
                  ? const EmptyState(
                      icon: Icons.power_settings_new,
                      text: 'حلّ "En ligne" الفوق باش تشوف الكوموندات اللي يطلبوها الحرفاء.')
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
                          return const EmptyState(
                              icon: Icons.two_wheeler,
                              text: 'ما فما حتى طلب توا. كي يطلب حريف يظهرلك هوني ديراكت.');
                        }
                        return ListView(padding: const EdgeInsets.all(16), children: [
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
  const _Stat(this.label, this.value);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: TC.black2, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: TC.onDarkMuted, fontSize: 12)),
            FittedBox(
              child: Text(value,
                  style: const TextStyle(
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
  const _RequestCard({required this.ride, required this.driver, required this.myPos});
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
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          Text(money(r.price),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        ]),
        const SizedBox(height: 6),
        Text(
            r.kind == OrderKind.ride
                ? '${r.motoRide ? '🏍️ تاكسي موتو' : '🚕 تاكسي'} · ${r.passengers} ${r.passengers > 1 ? 'عباد' : 'واحد'}${r.item.isEmpty ? '' : ' · ${r.item}'}'
                : '${r.kind.label}: ${r.item}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        if (r.kind == OrderKind.errand)
          Text('تخلّص السلعة من جيبك (حتى ${money(r.budget ?? 0)})، والحريف يرجّعهالك',
              style: const TextStyle(fontSize: 12, color: TC.yellowDark)),
        Text('${r.kind == OrderKind.errand ? 'الحانوت' : 'من'}: ${r.pickupLabel.isEmpty ? 'على الكارطة' : r.pickupLabel}'
            '${away == null ? '' : ' · يبعد عليك $away كم'}'),
        Text('لـ: ${r.destLabel.isEmpty ? 'على الكارطة' : r.destLabel} · ${r.distanceKm} كم'),
        const SizedBox(height: 10),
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
                        messenger.showSnackBar(const SnackBar(
                            content: Text('ليفرور آخر خذا الكوموند هاذي قبلك.')));
                      }
                      if (mounted) setState(() => _busy = false);
                    },
              icon: const Icon(Icons.check),
              label: Text(_busy ? 'لحظة…' : 'نقبل'),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: 'شوف على الكارطة',
            onPressed: () => navigateTo(r.pickup),
            icon: const Icon(Icons.map_outlined),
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
  const DriverRideScreen({super.key, required this.ride, required this.myPos});

  @override
  Widget build(BuildContext context) {
    final app = context.read<TaxiApp>();
    final r = ride;
    final goingToClient = r.status == RideStatus.accepted || r.status == RideStatus.arrived;
    final errand = r.kind == OrderKind.errand;
    final taxi = r.kind == OrderKind.ride;
    final (String next, RideStatus? nextStatus) = switch (r.status) {
      RideStatus.accepted => (
          errand ? 'وصلت للحانوت' : (taxi ? 'وصلت للحريف' : 'وصلت لبلاصة الأخذ'),
          RideStatus.arrived
        ),
      RideStatus.arrived => (
          errand ? 'شريت، ماشي نوصّل' : (taxi ? 'الحريف ركب، نبداو' : 'خذيت الحاجة، ماشي نوصّل'),
          RideStatus.started
        ),
      RideStatus.started => ('وصلت · خلّصني ${money(r.totalToPay)}', RideStatus.completed),
      _ => ('', null),
    };

    /// Achats : demander le montant payé avant de partir livrer.
    Future<void> advance() async {
      if (nextStatus == RideStatus.completed) {
        await app.repo.completeRide(r.id, app.settings.commissionPercent);
        return;
      }
      if (nextStatus == RideStatus.started && errand) {
        final cost = await _askCost(context, r.budget);
        if (cost == null) return;
        await app.repo.setItemsCost(r.id, cost);
      }
      await app.repo.setRideStatus(r.id, nextStatus!);
    }

    return Scaffold(
      appBar: AppBar(title: Text('كوموند #${r.shortId}')),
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
                    errand ? 'امشي للحانوت واشري' : (taxi ? 'امشي للحريف' : 'امشي خوذ الحاجة'),
                  RideStatus.arrived => errand ? 'اشري الحوايج' : (taxi ? 'استنّى الحريف' : 'خوذ الحاجة'),
                  RideStatus.started => taxi ? 'وصّل الحريف' : 'وصّلها للحريف',
                  _ => r.status.label,
                },
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r.serviceLabel}:', style: const TextStyle(color: TC.muted, fontSize: 12)),
                Text(
                    taxi
                        ? '${r.passengers} ${r.passengers > 1 ? 'عباد' : 'واحد'}${r.item.isEmpty ? '' : ' · ${r.item}'}'
                        : r.item,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (errand)
                  Text(
                      r.itemsCost != null
                          ? 'خلّصت: ${money(r.itemsCost!)}'
                          : 'ما تفوّتش ${money(r.budget ?? 0)}',
                      style: const TextStyle(color: TC.yellowDark, fontWeight: FontWeight.w700)),
                if (r.recipientName.isNotEmpty || r.recipientPhone.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('يستلمها: ${r.recipientName}', style: const TextStyle(fontSize: 13)),
                  PhoneLine(phone: r.recipientPhone, label: 'تليفونو'),
                ],
              ]),
            ),
            Panel(
              child: Row(children: [
                const CircleAvatar(backgroundColor: TC.yellowSoft, child: Icon(Icons.person)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.clientName, style: const TextStyle(fontWeight: FontWeight.w800)),
                    PhoneLine(phone: r.clientPhone),
                    Text(
                        goingToClient
                            ? 'من: ${r.pickupLabel.isEmpty ? 'شوف الكارطة' : r.pickupLabel}'
                            : 'لـ: ${r.destLabel.isEmpty ? 'شوف الكارطة' : r.destLabel}',
                        style: const TextStyle(color: TC.muted, fontSize: 13)),
                  ]),
                ),
                CallButton(phone: r.clientPhone, tooltip: 'كلّم الحريف'),
              ]),
            ),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => navigateTo(goingToClient ? r.pickup : r.dest),
                  icon: const Icon(Icons.navigation_outlined),
                  label: Text(goingToClient
                      ? (taxi ? 'الطريق للحريف' : 'الطريق لبلاصة الأخذ')
                      : 'الطريق للوجهة'),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            if (nextStatus != null)
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: nextStatus == RideStatus.completed ? TC.green : TC.black,
                    minimumSize: const Size.fromHeight(54)),
                onPressed: advance,
                child: Text(next),
              ),
            if (r.status != RideStatus.started)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: TC.red),
                onPressed: () async {
                  if (await confirm(context, 'تلغي الكوموند؟',
                      body: 'الحريف باش يتعلم إنك لغيتها.', yes: 'إيه، ألغي')) {
                    await app.repo.cancelRide(r.id, 'driver');
                  }
                },
                child: const Text('ألغي الكوموند'),
              ),
          ]),
          ),
        ),
      ]),
    );
  }
}

/// Montant payé au magasin (achats).
Future<double?> _askCost(BuildContext context, double? budget) async {
  final c = TextEditingController();
  final v = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('قدّاش خلّصت في السلعة؟'),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          suffixText: 'د.ت',
          helperText: budget == null ? null : 'الحريف قال حتى ${money(budget)}',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('بطّل')),
        FilledButton(
          onPressed: () {
            final n = double.tryParse(c.text.trim().replaceAll(',', '.'));
            if (n != null && n >= 0) Navigator.pop(ctx, n);
          },
          child: const Text('سجّل'),
        ),
      ],
    ),
  );
  return v;
}
