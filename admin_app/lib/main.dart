import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tl_core/tl_core.dart';

Future<void> main() => runTaxiApp(
      title: 'Limdina Express Admin',
      prefsKey: 'tl_admin',
      home: AdminGate(),
    );

/// Code Admin demandé à chaque ouverture.
class AdminGate extends StatefulWidget {
  AdminGate({super.key});
  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  final _pin = TextEditingController();
  bool _ok = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ok) return AdminHome();
    final app = context.watch<TaxiApp>();
    return Scaffold(
      backgroundColor: TC.black,
      body: SafeArea(
        child: ListView(padding: EdgeInsets.fromLTRB(24, 24, 24, 24), children: [
          Align(alignment: AlignmentDirectional.centerEnd, child: LangButton()),
          Icon(Icons.admin_panel_settings, color: TC.yellow, size: 64),
          SizedBox(height: 16),
Text(TaxiConfig.version, style: TextStyle(color: TC.onDarkMuted, fontSize: 12)),
          Text('Limdina Express · Admin',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
          SizedBox(height: 28),
          TextField(
            controller: _pin,
            obscureText: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            decoration: InputDecoration(labelText: tr('كود الـAdmin', 'Code Admin'), errorText: _error),
            onSubmitted: (_) => _check(app),
          ),
          SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: TC.yellow,
                foregroundColor: TC.black,
                minimumSize: Size.fromHeight(54)),
            onPressed: _busy ? null : () => _check(app),
            child: Text(_busy ? tr('لحظة…', 'Un instant…') : tr('ادخل', 'Entrer')),
          ),
        ]),
      ),
    );
  }

  bool _busy = false;

  Future<void> _check(TaxiApp app) async {
    setState(() => _busy = true);
    bool ok = false;
    try {
      ok = await app.repo.adminLogin(_pin.text.trim(), legacyPin: app.settings.adminPin);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _busy = false;
      _ok = ok;
      _error = ok ? null : tr('الكود غالط', 'Code incorrect');
    });
  }
}

class AdminHome extends StatefulWidget {
  AdminHome({super.key});
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final app = context.read<TaxiApp>();
    final titles = [tr('الإحصائيات', 'Statistiques'), tr('الكوموندات', 'Commandes'), tr('الحرفاء', 'Clients'), tr('الليفرورات', 'Livreurs'), tr('الأسوام والإعدادات', 'Tarifs et réglages')];
    return StreamBuilder<List<Ride>>(
      stream: app.repo.watchAllRides(),
      builder: (context, rs) => StreamBuilder<List<Driver>>(
        stream: app.repo.watchDrivers(),
        builder: (context, ds) => StreamBuilder<List<Client>>(
        stream: app.repo.watchClients(),
        builder: (context, cs) {
          final rides = rs.data ?? const <Ride>[];
          final drivers = ds.data ?? const <Driver>[];
          final clients = cs.data ?? const <Client>[];
          final pending = drivers.where((d) => d.status == DriverStatus.pending).length;
          return Scaffold(
            appBar: AppBar(title: Text('Admin · ${titles[_tab]}'), actions: [LangButton()]),
            body: IndexedStack(index: _tab, children: [
              _Stats(rides: rides, drivers: drivers),
              _Rides(rides: rides),
              _Clients(clients: clients, rides: rides),
              _Drivers(drivers: drivers, rides: rides),
              _Settings(),
            ]),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                NavigationDestination(icon: Icon(Icons.insights_outlined), label: tr('الإحصائيات', 'Statistiques')),
                NavigationDestination(icon: Icon(Icons.route_outlined), label: tr('الكوموندات', 'Commandes')),
                NavigationDestination(icon: Icon(Icons.people_outline), label: tr('الحرفاء', 'Clients')),
                NavigationDestination(
                    icon: Badge(
                        isLabelVisible: pending > 0,
                        label: Text('$pending'),
                        child: Icon(Icons.sports_motorsports_outlined)),
                    label: tr('الليفرورات', 'Livreurs')),
                NavigationDestination(icon: Icon(Icons.tune), label: tr('الأسوام', 'Tarifs')),
              ],
            ),
          );
        },
      ),
      ),
    );
  }
}

// ---------------- Statistiques ----------------

class _Stats extends StatelessWidget {
  final List<Ride> rides;
  final List<Driver> drivers;
  _Stats({required this.rides, required this.drivers});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<TaxiApp>().settings;
    final now = DateTime.now();
    bool isToday(DateTime d) => d.year == now.year && d.month == now.month && d.day == now.day;
    final done = rides.where((r) => r.status == RideStatus.completed).toList();
    final doneToday = done.where((r) => isToday(r.createdAt)).toList();
    final todayAll = rides.where((r) => isToday(r.createdAt)).length;
    final cancelledToday =
        rides.where((r) => isToday(r.createdAt) && r.status == RideStatus.cancelled).length;
    final revenueToday = doneToday.fold(0.0, (a, r) => a + r.price);
    final commissionToday = revenueToday * s.commissionPercent / 100;
    final commissionAll = done.fold(0.0, (a, r) => a + r.price) * s.commissionPercent / 100;
    final active = rides.where((r) => r.status.isActive).length;
    final online = drivers.where((d) => d.online && d.status == DriverStatus.approved).length;

    // Classement des chauffeurs (courses terminées).
    final byDriver = <String, (String, int, double)>{};
    for (final r in done) {
      final k = r.driverId ?? '';
      final cur = byDriver[k] ?? (r.driverName ?? '—', 0, 0.0);
      byDriver[k] = (cur.$1, cur.$2 + 1, cur.$3 + r.price);
    }
    final ranking = byDriver.values.toList()..sort((a, b) => b.$2.compareTo(a.$2));

    return ListView(padding: EdgeInsets.all(16), children: [
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.7,
        children: [
          _Kpi(tr('كوموندات اليوم', 'Commandes du jour'), '$todayAll', Icons.today_outlined),
          _Kpi(tr('وفات اليوم', 'Livrées aujourd’hui'), '${doneToday.length}', Icons.check_circle_outline),
          _Kpi(tr('مداخيل اليوم', 'Recettes du jour'), money(revenueToday), Icons.payments_outlined),
          _Kpi(tr('كوميسيون اليوم', 'Commission du jour'), money(commissionToday), Icons.account_balance_wallet_outlined),
          _Kpi(tr('كوموندات توا', 'Commandes en cours'), '$active', Icons.two_wheeler),
          _Kpi(tr('ليفرورات en ligne', 'Livreurs en ligne'), '$online', Icons.wifi_tethering),
          _Kpi(tr('تلغات اليوم', 'Annulées aujourd’hui'), '$cancelledToday', Icons.cancel_outlined),
          _Kpi(tr('كوميسيون الكل', 'Commission totale'), money(commissionAll), Icons.savings_outlined),
        ],
      ),
      SizedBox(height: 16),
      Text(tr('أحسن الليفرورات', 'Meilleurs livreurs'), style: TextStyle(fontWeight: FontWeight.w800)),
      SizedBox(height: 8),
      if (ranking.isEmpty)
        Text(tr('مازال ما فما حتى كوموند وفات.', 'Aucune commande livrée pour l’instant.'), style: TextStyle(color: TC.muted))
      else
        for (final e in ranking.take(10))
          Panel(
            child: Row(children: [
              Icon(Icons.sports_motorsports_outlined),
              SizedBox(width: 10),
              Expanded(child: Text(e.$1)),
              Text(tr('${e.$2} كوموند · ${money(e.$3)}', '${e.$2} commande(s) · ${money(e.$3)}'),
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
    ]);
  }
}

class _Kpi extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  _Kpi(this.label, this.value, this.icon);

  @override
  Widget build(BuildContext context) => Panel(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              Icon(icon, size: 18, color: TC.muted),
              SizedBox(width: 6),
              Expanded(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: TC.muted)),
              ),
            ]),
            FittedBox(
                child: Text(value,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
          ],
        ),
      );
}

// ---------------- Courses ----------------

class _Rides extends StatefulWidget {
  final List<Ride> rides;
  _Rides({required this.rides});
  @override
  State<_Rides> createState() => _RidesState();
}

class _RidesState extends State<_Rides> {
  RideStatus? _filter;

  Future<void> _deleteMany(BuildContext context, List<Ride> list) async {
    final repo = context.read<TaxiApp>().repo;
    final messenger = ScaffoldMessenger.of(context);
    final active = list.where((r) => r.status.isActive).length;
    final ids = list.where((r) => !r.status.isActive).map((r) => r.id).toList();
    if (ids.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(tr('ما فما حتى كوموند توفات ولا تلغات باش تتفسخ.', 'Aucune commande livrée ou annulée à supprimer.'))));
      return;
    }
    final ok = await confirm(
      context,
      tr('تفسخ ${ids.length} كوموند؟', 'Supprimer ${ids.length} commande(s) ?'),
      body: tr('تتفسخ بالكل وما تنجمش ترجّعها، وتخرج من الإحصائيات والحسابات.', 'Elles seront supprimées définitivement, et retirées des statistiques et des comptes.') +
          '${active > 0 ? tr('\nالكوموندات اللي خدّامة توا ($active) ما تتفسخش.', '\nLes commandes en cours ($active) ne seront pas supprimées.') : ''}',
      yes: tr('فسّخ', 'Supprimer'),
    );
    if (!ok) return;
    try {
      await repo.deleteRides(ids);
      messenger.showSnackBar(SnackBar(content: Text(tr('تفسخو ${ids.length} كوموند', 'Supprimées : ${ids.length} commande(s)'))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(tr('ما تعدّاش. عاود.', 'Échec. Réessaie.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<TaxiApp>();
    final list = widget.rides.where((r) => _filter == null || r.status == _filter).toList();
    return Column(children: [
      SizedBox(
        height: 56,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(tr('الكل (${widget.rides.length})', 'Toutes (${widget.rides.length})')),
                selected: _filter == null,
                onSelected: (_) => setState(() => _filter = null),
              ),
            ),
            for (final s in RideStatus.values)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(s.short),
                  selected: _filter == s,
                  onSelected: (_) => setState(() => _filter = s),
                ),
              ),
          ],
        ),
      ),
      if (list.isNotEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(children: [
            Text(tr('${list.length} كوموند', '${list.length} commande(s)'), style: TextStyle(color: TC.muted)),
            Spacer(),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: TC.red),
              onPressed: () => _deleteMany(context, list),
              icon: Icon(Icons.delete_sweep_outlined),
              label: Text(_filter == null ? tr('فسّخ الكل', 'Tout supprimer') : tr('فسّخ "${_filter!.short}"', 'Supprimer « ${_filter!.short}"')),
            ),
          ]),
        ),
      Expanded(
        child: list.isEmpty
            ? EmptyState(icon: Icons.route_outlined, text: tr('ما فما حتى كوموند.', 'Aucune commande.'))
            : ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
                for (final r in list)
                  Panel(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(
                          child: Text('#${r.shortId} · ${r.clientName}',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                        RideStatusChip(r.status),
                      ]),
                      SizedBox(height: 4),
                      Text(
                          r.kind == OrderKind.ride
                              ? '${r.serviceLabel} · ${r.passengers} ${r.passengers > 1 ? tr('عباد', 'personnes') : tr('واحد', 'personne')}'
                              : '${r.kind.label}: ${r.item}',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      Text(tr('لـ: ${r.destLabel.isEmpty ? '—' : r.destLabel} · ${r.distanceKm} كم · ${r.kind == OrderKind.ride ? tr('كورسة', 'course') : tr('توصيل', 'livraison')} ${money(r.price)}', 'Vers : ${r.destLabel.isEmpty ? '—' : r.destLabel} · ${r.distanceKm} km · ${r.kind == OrderKind.ride ? tr('كورسة', 'course') : tr('توصيل', 'livraison')} ${money(r.price)}') +
                          '${r.itemsCost != null ? tr(' · سلعة ${money(r.itemsCost!)}', ' · articles ${money(r.itemsCost!)}') : ''}',
                          style: TextStyle(fontSize: 13)),
                      if (r.payByCard)
                        Text(
                            r.paid
                                ? tr('💳 مخلّص بالكارطة ${money(r.paidAmount ?? r.cardAmount)}', '💳 Payé par carte ${money(r.paidAmount ?? r.cardAmount)}') +
                                    (r.refundDue > 0 ? tr(' · رجّع للحريف ${money(r.refundDue)}', ' · à rembourser ${money(r.refundDue)}') : '')
                                : tr('💳 يستنّى الخلاص بالكارطة', '💳 En attente du paiement par carte'),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                                color: r.refundDue > 0 ? TC.red : TC.green)),
                      PhoneLine(phone: r.clientPhone, label: tr('تليفون الحريف', 'Téléphone du client')),
                      if (r.rating != null)
                        Text(tr('التقييم: ${'★' * r.rating!}${r.ratingComment == null ? '' : ' · ${r.ratingComment}'}', 'Note : ${'★' * r.rating!}${r.ratingComment == null ? '' : ' · ${r.ratingComment}'}'),
                            style: TextStyle(fontSize: 13, color: TC.yellowDark)),
                      if (r.cancelReason != null)
                        Text(switch (r.cancelReason) {
                              'timeout' => tr('تلغات: حتى ليفرور ما قبلها', 'Annulée : aucun livreur ne l’a acceptée'),
                              'client' => tr('لغاها الحريف', 'Annulée par le client'),
                              'driver' => tr('لغاها الليفرور', 'Annulée par le livreur'),
                              _ => tr('لغاها الـAdmin', 'Annulée par l’Admin'),
                            },
                            style: TextStyle(fontSize: 12, color: TC.red)),
                      Text(tr('الليفرور: ${r.driverName ?? tr('مازال', 'pas encore')}', 'Livreur : ${r.driverName ?? tr('مازال', 'pas encore')}'),
                          style: TextStyle(fontSize: 13, color: TC.muted)),
                      if (r.driverPhone != null)
                        PhoneLine(phone: r.driverPhone!, label: tr('تليفون الليفرور', 'Téléphone du livreur')),
                      Text(
                          '${r.createdAt.day}/${r.createdAt.month} ${r.createdAt.hour.toString().padLeft(2, '0')}:${r.createdAt.minute.toString().padLeft(2, '0')}',
                          style: TextStyle(fontSize: 12, color: TC.muted)),
                      Row(children: [
                        CallButton(phone: r.clientPhone, tooltip: tr('كلّم الحريف', 'Appeler le client')),
                        SizedBox(width: 6),
                        if (r.driverPhone != null)
                          CallButton(phone: r.driverPhone!, tooltip: tr('كلّم الليفرور', 'Appeler le livreur')),
                        Spacer(),
                        if (r.status.isActive)
                          TextButton(
                            style: TextButton.styleFrom(foregroundColor: TC.red),
                            onPressed: () async {
                              if (await confirm(context, tr('تلغي الكوموند هاذي؟', 'Annuler cette commande ?'), yes: tr('ألغي', 'Annuler'))) {
                                await app.repo.cancelRide(r.id, 'admin');
                              }
                            },
                            child: Text(tr('ألغي', 'Annuler')),
                          ),
                        if (!r.status.isActive)
                          IconButton(
                            tooltip: tr('فسّخ الكوموند', 'Supprimer la commande'),
                            icon: Icon(Icons.delete_outline, color: TC.red),
                            onPressed: () async {
                              if (await confirm(context, tr('تفسخ الكوموند #${r.shortId}؟', 'Supprimer la commande #${r.shortId}?'),
                                  body: tr('ما تنجمش ترجّعها، وتخرج من الحسابات.', 'Suppression définitive, retirée des comptes.'), yes: tr('فسّخ', 'Supprimer'))) {
                                await app.repo.deleteRide(r.id);
                              }
                            },
                          ),
                      ]),
                    ]),
                  ),
              ]),
      ),
    ]);
  }
}

// ---------------- Clients ----------------

class _Clients extends StatefulWidget {
  final List<Client> clients;
  final List<Ride> rides;
  _Clients({required this.clients, required this.rides});
  @override
  State<_Clients> createState() => _ClientsState();
}

class _ClientsState extends State<_Clients> {
  String _q = '';

  Future<void> _act(BuildContext context, Client c, String v) async {
    final repo = context.read<TaxiApp>().repo;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (v == 'block') {
        await repo.setClientBlocked(c.id, !c.blocked);
      } else if (v == 'delete') {
        final ok = await confirm(context, tr('تفسخ الكونت متاع ${c.name}؟', 'Supprimer le compte de ${c.name}?'),
            body: tr('ما عادش ينجم يستعمل الـapplication. الكوموندات القدم يقعدو في الإحصائيات.\n', 'Il ne pourra plus utiliser l’application. Ses anciennes commandes restent dans les statistiques.\n') +
                tr('باش تفسخ الإيمايل متاعو بالكل: Firebase ← Authentication ← Utilisateurs.', 'Pour supprimer aussi son e-mail : Firebase ← Authentication ← Utilisateurs.'),
            yes: tr('فسّخ', 'Supprimer'));
        if (!ok) return;
        await repo.deleteClient(c.id);
        messenger.showSnackBar(SnackBar(content: Text(tr('تفسخ ${c.name}', 'Supprimer ${c.name}'))));
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(tr('ما تعدّاش. عاود.', 'Échec. Réessaie.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = widget.clients
        .where((c) =>
            q.isEmpty ||
            c.name.toLowerCase().contains(q) ||
            c.phone.replaceAll(' ', '').contains(q.replaceAll(' ', '')) ||
            c.email.toLowerCase().contains(q))
        .toList();
    final ridesBy = <String, int>{};
    for (final r in widget.rides) {
      ridesBy[r.clientId] = (ridesBy[r.clientId] ?? 0) + 1;
    }
    return Column(children: [
      Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: tr('لوّج بالإسم، التليفون ولا الإيمايل', 'Chercher par nom, téléphone ou e-mail'),
          ),
        ),
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(tr('${widget.clients.length} حريف مسجّل', '${widget.clients.length} client(s) inscrit(s)'),
              style: TextStyle(color: TC.muted, fontSize: 13)),
        ),
      ),
      Expanded(
        child: list.isEmpty
            ? EmptyState(icon: Icons.people_outline, text: tr('ما فما حتى حريف.', 'Aucun client.'))
            : ListView(padding: EdgeInsets.all(16), children: [
                for (final c in list)
                  Panel(
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Flexible(
                              child: Text(c.name.isEmpty ? '—' : c.name,
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            ),
                            if (c.blocked) ...[
                              SizedBox(width: 8),
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                    color: TC.redSoft, borderRadius: BorderRadius.circular(20)),
                                child: Text(tr('موقوف', 'Bloqué'),
                                    style: TextStyle(
                                        color: TC.red, fontSize: 12, fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ]),
                          PhoneLine(phone: c.phone),
                          if (c.email.isNotEmpty)
                            Text(c.email,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(fontSize: 13, color: TC.muted)),
                          Text(
                              tr('${ridesBy[c.id] ?? 0} كوموند · تسجّل ${c.createdAt.day}/${c.createdAt.month}/${c.createdAt.year}', '${ridesBy[c.id] ?? 0} commande(s) · inscrit le ${c.createdAt.day}/${c.createdAt.month}/${c.createdAt.year}'),
                              style: TextStyle(fontSize: 12, color: TC.muted)),
                        ]),
                      ),
                      Column(children: [
                        CallButton(phone: c.phone, tooltip: tr('كلّم الحريف', 'Appeler le client')),
                        PopupMenuButton<String>(
                          tooltip: tr('أكثر', 'Plus'),
                          onSelected: (v) => _act(context, c, v),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                                value: 'block', child: Text(c.blocked ? tr('رجّعو يخدم', 'Débloquer') : tr('وقّفو', 'Bloquer'))),
                            PopupMenuItem(
                                value: 'delete',
                                child: Text(tr('فسّخ الكونت', 'Supprimer le compte'), style: TextStyle(color: TC.red))),
                          ],
                        ),
                      ]),
                    ]),
                  ),
              ]),
      ),
    ]);
  }
}

// ---------------- Chauffeurs ----------------

enum _Period { today, week, month, all }

extension on _Period {
  String get label => switch (this) {
        _Period.today => tr('اليوم', 'Aujourd’hui'),
        _Period.week => tr('هالجمعة', 'Cette semaine'),
        _Period.month => tr('هالشهر', 'Ce mois'),
        _Period.all => tr('الكل', 'Tout'),
      };
  bool contains(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (this) {
      _Period.today => !d.isBefore(today),
      _Period.week => !d.isBefore(today.subtract(Duration(days: today.weekday - 1))),
      _Period.month => !d.isBefore(DateTime(now.year, now.month)),
      _Period.all => true,
    };
  }
}

/// Comptes d'un chauffeur sur une période.
class _Money {
  int rides = 0;
  double collected = 0; // ce que les clients ont payé
  double driver = 0; // la part du chauffeur
  double commission = 0; // ta part
  void add(Ride r, double currentPercent) {
    final pct = r.commissionPercent ?? currentPercent;
    rides++;
    collected += r.price;
    commission += r.price * pct / 100;
    driver += r.price * (1 - pct / 100);
  }
}

class _Drivers extends StatefulWidget {
  final List<Driver> drivers;
  final List<Ride> rides;
  _Drivers({required this.drivers, required this.rides});
  @override
  State<_Drivers> createState() => _DriversState();
}

class _DriversState extends State<_Drivers> {
  _Period _period = _Period.today;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<TaxiApp>();
    final pct = app.settings.commissionPercent;
    if (widget.drivers.isEmpty) {
      return EmptyState(
          icon: Icons.sports_motorsports_outlined,
          text: tr('مازال حتى ليفرور ما تسجّل. خلّيهم يسطّبو Limdina Express Livreur.', 'Aucun livreur inscrit. Fais-leur installer Limdina Express Livreur.'));
    }
    final per = <String, _Money>{};
    final total = _Money();
    for (final r in widget.rides) {
      if (r.status != RideStatus.completed || r.driverId == null) continue;
      if (!_period.contains(r.createdAt)) continue;
      per.putIfAbsent(r.driverId!, () => _Money()).add(r, pct);
      total.add(r, pct);
    }
    final drivers = [...widget.drivers]
      ..sort((a, b) {
        final s = a.status.index.compareTo(b.status.index);
        if (s != 0) return s;
        return (per[b.id]?.collected ?? 0).compareTo(per[a.id]?.collected ?? 0);
      });

    return ListView(padding: EdgeInsets.all(16), children: [
      Wrap(spacing: 8, children: [
        for (final p in _Period.values)
          ChoiceChip(
            label: Text(p.label),
            selected: _period == p,
            onSelected: (_) => setState(() => _period = p),
          ),
      ]),
      SizedBox(height: 10),
      Container(
        padding: EdgeInsets.all(14),
        margin: EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(color: TC.black, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('الليفرورات الكل · ${_period.label} · ${total.rides} كوموند', 'Tous les livreurs · ${_period.label} · ${total.rides} commande(s)'),
              style: TextStyle(color: TC.onDarkMuted, fontSize: 13)),
          SizedBox(height: 8),
          _MoneyRow(m: total, dark: true),
        ]),
      ),
      for (final d in drivers)
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(d.name,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              _DriverChip(d),
            ]),
            Text('${d.vehicleLabel}: ${d.plate} · ${d.moto}', style: TextStyle(fontSize: 13)),
            if (d.vehicle == Vehicle.car)
              Text(tr('رخصة التاكسي: ${d.taxiLicense.isEmpty ? '—' : d.taxiLicense}', 'Licence taxi : ${d.taxiLicense.isEmpty ? '—' : d.taxiLicense}'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            Text(d.ratingLabel,
                style: TextStyle(fontSize: 13, color: TC.yellowDark, fontWeight: FontWeight.w700)),
            PhoneLine(phone: d.phone),
            if (d.status == DriverStatus.approved) ...[
              Divider(height: 18),
              Text(tr('${_period.label}: ${per[d.id]?.rides ?? 0} كوموند', '${_period.label}: ${per[d.id]?.rides ?? 0} commande(s)'),
                  style: TextStyle(fontSize: 13, color: TC.muted)),
              SizedBox(height: 6),
              _MoneyRow(m: per[d.id] ?? _Money()),
              if ((per[d.id]?.commission ?? 0) > 0)
                Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    tr('الكاش عند الليفرور: لازم يرجّعلك ${money(per[d.id]!.commission)}', 'Le livreur a le cash : il doit te rendre ${money(per[d.id]!.commission)}'),
                    style: TextStyle(
                        fontSize: 13, color: TC.yellowDark, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
            SizedBox(height: 8),
            Row(children: [
              CallButton(phone: d.phone, tooltip: tr('كلّم الليفرور', 'Appeler le livreur')),
              Spacer(),
              if (d.status != DriverStatus.approved)
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: TC.green),
                  onPressed: () => app.repo.setDriverStatus(d.id, DriverStatus.approved),
                  child: Text(tr('اقبلو', 'Valider')),
                ),
              if (d.status != DriverStatus.blocked) ...[
                SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: TC.red),
                  onPressed: () async {
                    if (await confirm(context, tr('توقّف ${d.name}؟', 'Bloquer ${d.name}?'),
                        body: tr('ما عادش ينجم ياخذ كوموندات.', 'Il ne pourra plus prendre de commandes.'), yes: tr('وقّفو', 'Bloquer'))) {
                      await app.repo.setDriverStatus(d.id, DriverStatus.blocked);
                    }
                  },
                  child: Text(tr('وقّفو', 'Bloquer')),
                ),
              ],
              IconButton(
                tooltip: tr('فسّخ الليفرور', 'Supprimer le livreur'),
                icon: Icon(Icons.delete_outline, color: TC.red),
                onPressed: () async {
                  if (await confirm(context, tr('تفسخ ${d.name}؟', 'Supprimer ${d.name}?'),
                      body: tr('يتفسخ من القائمة. كان يحب يرجع لازم يعاود يتسجّل وتقبلو. كومونداتو القدم يقعدو في الحسابات.', 'Retiré de la liste. Pour revenir, il doit se réinscrire et être validé. Ses anciennes commandes restent dans les comptes.'),
                      yes: tr('فسّخ', 'Supprimer'))) {
                    await app.repo.deleteDriver(d.id);
                  }
                },
              ),
            ]),
          ]),
        ),
    ]);
  }
}

class _MoneyRow extends StatelessWidget {
  final _Money m;
  final bool dark;
  _MoneyRow({required this.m, this.dark = false});

  @override
  Widget build(BuildContext context) {
    Widget cell(String label, double v, Color c) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: TextStyle(fontSize: 12, color: dark ? TC.onDarkMuted : TC.muted)),
            FittedBox(
              child: Text(money(v),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c)),
            ),
          ]),
        );
    return Row(children: [
      cell(tr('دخّل', 'Encaissé'), m.collected, dark ? Colors.white : TC.text),
      cell(tr('حقّو', 'Sa part'), m.driver, dark ? Colors.white : TC.blue),
      cell(tr('ربحك', 'Ton gain'), m.commission, dark ? TC.yellow : TC.green),
    ]);
  }
}

class _DriverChip extends StatelessWidget {
  final Driver d;
  _DriverChip(this.d);

  @override
  Widget build(BuildContext context) {
    final (String t, Color bg, Color fg) = switch (d.status) {
      DriverStatus.pending => (tr('يستنّى الموافقة', 'En attente de validation'), TC.yellowSoft, TC.yellowDark),
      DriverStatus.blocked => (tr('موقوف', 'Bloqué'), TC.redSoft, TC.red),
      DriverStatus.approved => d.online
          ? ('En ligne', TC.greenSoft, TC.green)
          : ('Hors ligne', TC.blueSoft, TC.blue),
    };
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(t, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

// ---------------- Tarifs et réglages ----------------

class _Settings extends StatefulWidget {
  _Settings();
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  final _form = GlobalKey<FormState>();
  late final TaxiSettings s = context.read<TaxiApp>().settings;
  late final _base = TextEditingController(text: s.baseFare.toStringAsFixed(3));
  late final _km = TextEditingController(text: s.perKm.toStringAsFixed(3));
  late final _min = TextEditingController(text: s.minFare.toStringAsFixed(3));
  late final _com = TextEditingController(text: s.commissionPercent.toStringAsFixed(0));
  late final _rBase = TextEditingController(text: s.rideBase.toStringAsFixed(3));
  late final _rKm = TextEditingController(text: s.ridePerKm.toStringAsFixed(3));
  late final _rMin = TextEditingController(text: s.rideMin.toStringAsFixed(3));
  late final _pin = TextEditingController();
  late bool _parcelOn = s.parcelOn;
  late bool _errandOn = s.errandOn;
  late bool _rideOn = s.rideOn;
  late bool _motoRideOn = s.motoRideOn;
  late bool _cardPaymentOn = s.cardPaymentOn;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    context.read<TaxiApp>().repo.currentAdminPin().then((p) {
      if (mounted) _pin.text = p;
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [_base, _km, _min, _com, _rBase, _rKm, _rMin, _pin]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _n(String v) => double.tryParse(v.trim().replaceAll(',', '.'));
  String? _valid(String? v) {
    final n = _n(v ?? '');
    return (n == null || n < 0) ? tr('رقم موش صحيح', 'Nombre invalide') : null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<TaxiApp>().repo.saveSettings(TaxiSettings(
            adminPin: _pin.text.trim(),
            baseFare: _n(_base.text)!,
            perKm: _n(_km.text)!,
            minFare: _n(_min.text)!,
            rideBase: _n(_rBase.text)!,
            ridePerKm: _n(_rKm.text)!,
            rideMin: _n(_rMin.text)!,
            commissionPercent: _n(_com.text)!,
            parcelOn: _parcelOn,
            errandOn: _errandOn,
            rideOn: _rideOn,
            motoRideOn: _motoRideOn,
            cardPaymentOn: _cardPaymentOn,
          ));
      messenger.showSnackBar(SnackBar(content: Text(tr('تسجّل ✓', 'Enregistré ✓'))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(tr('ما تسجّلش. ثبّت في الإنترنت وعاود.', 'Non enregistré. Vérifie ta connexion et réessaie.'))));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final live = context.watch<TaxiApp>().settings;
    InputDecoration dec(String l, {String? suffix, String? help}) =>
        InputDecoration(labelText: l, suffixText: suffix, helperText: help);
    const kb = TextInputType.numberWithOptions(decimal: true);
    return Form(
      key: _form,
      child: ListView(padding: EdgeInsets.all(16), children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                tr('توصيل 5 كم = ${money(live.priceFor(5))} · الليفرور ياخذ ${money(live.driverShare(live.priceFor(5)))}', 'Livraison 5 km = ${money(live.priceFor(5))} · le livreur reçoit ${money(live.driverShare(live.priceFor(5)))}'),
                style: TextStyle(fontWeight: FontWeight.w700)),
            Text(
                tr('تاكسي 5 كم = ${money(live.priceFor(5, OrderKind.ride))} · الشوفور ياخذ ${money(live.driverShare(live.priceFor(5, OrderKind.ride)))}', 'Taxi 5 km = ${money(live.priceFor(5, OrderKind.ride))} · le chauffeur reçoit ${money(live.driverShare(live.priceFor(5, OrderKind.ride)))}'),
                style: TextStyle(fontWeight: FontWeight.w700)),
          ]),
        ),
        Text(tr('الخدمات اللي يشوفها الحريف', 'Services visibles par les clients'), style: TextStyle(fontWeight: FontWeight.w800)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('📦 بعث حاجة', '📦 Envoyer un colis')),
          value: _parcelOn,
          onChanged: (v) => setState(() => _parcelOn = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('🛒 شري وجيب', '🛒 Courses à domicile')),
          subtitle: Text(
              _cardPaymentOn
                  ? tr('يتخلّص بالكارطة برك', 'Payé uniquement par carte')
                  : tr('مسكّر للحرفاء لين تحلّ الخلاص بالكارطة', 'Fermé aux clients tant que le paiement par carte est désactivé'),
              style: TextStyle(fontSize: 12, color: TC.muted)),
          value: _errandOn,
          onChanged: (v) => setState(() => _errandOn = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('🚕 تاكسي (كرهبة، رخصة تاكسي)', '🚕 Taxi (voiture, licence taxi)')),
          value: _rideOn,
          onChanged: (v) => setState(() => _rideOn = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('🏍️ تاكسي موتو', '🏍️ Taxi moto')),
          subtitle: Text(
              tr('⚠️ نقل العباد بالموتو ممنوع في تونس من غير ترخيص من وزارة النقل. ', '⚠️ Le transport de personnes à moto est interdit en Tunisie sans autorisation du ministère du Transport. ') +
              tr('حلّو كان عندك ترخيص: المسؤولية عليك، وGoogle Play تنجم ترفض الـapplication.', 'Active-le seulement si tu as une autorisation : tu en es responsable, et Google Play peut refuser l’application.'),
              style: TextStyle(color: TC.red, fontSize: 12)),
          value: _motoRideOn,
          onChanged: (v) async {
            if (v &&
                !await confirm(context, tr('تحلّ التاكسي موتو؟', 'Activer le taxi moto ?'),
                    body: tr('نقل الأشخاص بالموتو غير مرخّص في تونس. الحرفاء والشوافر وانت تنجمو تتعرّضو لتتبّعات. متأكّد؟', 'Le transport de personnes à moto n’est pas autorisé en Tunisie. Clients, chauffeurs et toi pouvez être poursuivis. Tu es sûr ?'),
                    yes: tr('إيه، عندي ترخيص', 'Oui, j’ai une autorisation'))) {
              return;
            }
            setState(() => _motoRideOn = v);
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('💳 الخلاص بالكارطة (Konnect)', '💳 Paiement par carte (Konnect)')),
          subtitle: Text(
              tr('حلّو كان بعد ما تتحطّ الـCloud Functions ومفاتيح Konnect. من غيرهم الحريف ما ينجمش يخلّص.', 'À activer seulement après avoir déployé les Cloud Functions et les clés Konnect. Sinon le client ne pourra pas payer.'),
              style: TextStyle(fontSize: 12, color: TC.red)),
          value: _cardPaymentOn,
          onChanged: (v) async {
            if (v &&
                !await confirm(context, tr('تحلّ الخلاص بالكارطة؟', 'Activer le paiement par carte ?'),
                    body: tr('ثبّت اللي الـCloud Functions تحطّو ومفاتيح Konnect محطوطين (functions/README.md).', 'Vérifie que les Cloud Functions et les clés Konnect sont en place (functions/README.md).'),
                    yes: tr('إيه، كل شي حاضر', 'Oui, tout est prêt'))) {
              return;
            }
            setState(() => _cardPaymentOn = v);
          },
        ),
        Divider(height: 24),
        Text(tr('أسوام التوصيل (موتو)', 'Tarifs livraison (moto)'), style: TextStyle(fontWeight: FontWeight.w800)),
        SizedBox(height: 10),
        TextFormField(
            controller: _base, keyboardType: kb, validator: _valid,
            decoration: dec(tr('سوم البداية', 'Prix de base'), suffix: tr('د.ت', 'DT'))),
        SizedBox(height: 12),
        TextFormField(
            controller: _km, keyboardType: kb, validator: _valid,
            decoration: dec(tr('سوم الكيلومتر', 'Prix du kilomètre'), suffix: tr('د.ت', 'DT'))),
        SizedBox(height: 12),
        TextFormField(
            controller: _min, keyboardType: kb, validator: _valid,
            decoration: dec(tr('أقل سوم للكوموند', 'Prix minimum par commande'), suffix: tr('د.ت', 'DT'))),
        Divider(height: 32),
        Text(tr('أسوام التاكسي', 'Tarifs taxi'), style: TextStyle(fontWeight: FontWeight.w800)),
        SizedBox(height: 10),
        TextFormField(
            controller: _rBase, keyboardType: kb, validator: _valid,
            decoration: dec(tr('سوم البداية', 'Prix de base'), suffix: tr('د.ت', 'DT'))),
        SizedBox(height: 12),
        TextFormField(
            controller: _rKm, keyboardType: kb, validator: _valid,
            decoration: dec(tr('سوم الكيلومتر', 'Prix du kilomètre'), suffix: tr('د.ت', 'DT'))),
        SizedBox(height: 12),
        TextFormField(
            controller: _rMin, keyboardType: kb, validator: _valid,
            decoration: dec(tr('أقل سوم للكورسة', 'Prix minimum par course'), suffix: tr('د.ت', 'DT'))),
        Divider(height: 32),
        TextFormField(
            controller: _com, keyboardType: kb,
            validator: (v) {
              final n = _n(v ?? '');
              return (n == null || n < 0 || n > 100) ? tr('بين 0 و 100', 'Entre 0 et 100') : null;
            },
            decoration: dec(tr('الكوميسيون متاعك', 'Ta commission'), suffix: '%', help: tr('من كل كوموند تخلّصت', 'Sur chaque commande payée'))),
        SizedBox(height: 12),
        TextFormField(
            controller: _pin,
            keyboardType: TextInputType.number,
            validator: (v) => (v == null || v.trim().length < 4) ? tr('على الأقل 4 أرقام', 'Au moins 4 chiffres') : null,
            decoration: dec(tr('كود الـAdmin', 'Code Admin'), help: tr('بدّلو على 0000 وما تعطيه لحد', 'Change-le (0000 au départ) et ne le donne à personne'))),
        SizedBox(height: 20),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: Size.fromHeight(54)),
          onPressed: _busy ? null : _save,
          child: Text(_busy ? tr('لحظة…', 'Un instant…') : tr('سجّل', 'Enregistrer')),
        ),
      ]),
    );
  }
}
