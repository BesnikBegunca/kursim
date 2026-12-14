import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../push.dart';
import '../theme.dart';
import '../widgets.dart';
import 'product_screen.dart';

class WatchlistScreen extends StatefulWidget {
  final bool startOnAlerts;
  final VoidCallback onAlertsSeen;
  final int refreshToken; // changes every time the tab is opened

  const WatchlistScreen(
      {super.key, this.startOnAlerts = false, required this.onAlertsSeen, this.refreshToken = 0});

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen> {
  final _api = Api.instance;
  late bool _alertsTab = widget.startOnAlerts;
  List<Watch> _watches = [];
  List<AlertItem> _alerts = [];
  NotifySettings? _settings;
  String _push = 'unknown';
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(WatchlistScreen old) {
    super.didUpdateWidget(old);
    if (widget.startOnAlerts && !old.startOnAlerts) _alertsTab = true;
    if (widget.refreshToken != old.refreshToken) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([_api.watches(), _api.alerts(), _api.registerDevice()]);
      if (!mounted) return;
      setState(() {
        _watches = results[0] as List<Watch>;
        _alerts = results[1] as List<AlertItem>;
        _settings = results[2] as NotifySettings;
      });
      if (_alertsTab) _markRead();
      final st = await Push.instance.status();
      if (mounted) setState(() => _push = st);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showAlerts() {
    setState(() => _alertsTab = true);
    _markRead();
  }

  Future<void> _markRead() async {
    if (_alerts.any((a) => !a.read)) {
      await _api.markAlertsRead();
      widget.onAlertsSeen();
    }
  }

  Future<void> _saveSettings(NotifySettings s) async {
    setState(() => _settings = s);
    await _api.saveSettings(s);
  }

  Future<void> _remove(Watch w) async {
    setState(() => _watches.remove(w));
    await _api.unwatch(w.product.id);
  }

  @override
  Widget build(BuildContext context) {
    final unread = _alerts.where((a) => !a.read).length;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(children: [
              Text('Monitoro', style: display(26)),
              const Spacer(),
              Text('${_watches.length} produkte', style: const TextStyle(fontSize: 13, color: K.muted)),
            ]),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  const ButtonSegment(value: false, label: Text('Produktet')),
                  ButtonSegment(value: true, label: Text(unread > 0 ? 'Njoftimet · $unread' : 'Njoftimet')),
                ],
                selected: {_alertsTab},
                onSelectionChanged: (s) => s.first ? _showAlerts() : setState(() => _alertsTab = false),
              ),
            ),
            const SizedBox(height: 14),
            if (_error != null)
              ErrorRetry(error: _error!, onRetry: _load)
            else if (_loading && _watches.isEmpty && _alerts.isEmpty)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (_alertsTab)
              ..._alertList()
            else
              ..._watchList(),
          ],
        ),
      ),
    );
  }

  List<Widget> _watchList() {
    final reached = _watches.where((w) => w.reached).toList();
    return [
      for (final w in reached.take(1))
        Material(
          color: K.blue,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _open(w.product),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const CircleAvatar(
                  backgroundColor: Color(0x2EFFFFFF),
                  child: Icon(Icons.arrow_downward_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Ra nën objektivin tënd',
                        style: TextStyle(color: Color(0xDDFFFFFF), fontSize: 12)),
                    Text('${w.product.store.name} · ${w.product.name}',
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                    Text('${eur(w.product.price)} · objektivi ${eur(w.targetPrice!)}',
                        style: const TextStyle(color: Colors.white, fontSize: 14)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      if (reached.isNotEmpty) const SizedBox(height: 14),
      const Text('Po i monitoron', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      const SizedBox(height: 8),
      if (_watches.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('Shtyp "Monitoro çmimin" te një produkt dhe do të të lajmërojmë kur bie çmimi.',
              style: TextStyle(color: K.muted)),
        ),
      for (final w in _watches) ...[
        Dismissible(
          key: ValueKey(w.id),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            decoration: BoxDecoration(color: K.orangeSoft, borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.delete_outline, color: K.orange),
          ),
          onDismissed: (_) => _remove(w),
          child: _watchRow(w),
        ),
        const SizedBox(height: 8),
      ],
      if (_settings != null) ...[
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFECECE7))),
          child: Column(children: [
            if (Push.instance.supported && _push != 'granted')
              ListTile(
                leading: const Icon(Icons.notifications_off_outlined, color: K.orange),
                title: const Text('Njoftimet në telefon janë të fikura', style: TextStyle(fontSize: 14)),
                subtitle: Text(
                    _push == 'denied'
                        ? 'Lejoji te Cilësimet e iPhone → Kursim → Njoftimet.'
                        : 'Lejoji që të të lajmërojmë edhe kur aplikacioni është i mbyllur.',
                    style: const TextStyle(fontSize: 12)),
                trailing: _push == 'denied'
                    ? null
                    : TextButton(
                        onPressed: () async {
                          await Push.instance.enable();
                          final st = await Push.instance.status();
                          if (mounted) setState(() => _push = st);
                        },
                        child: const Text('Lejo'),
                      ),
              ),
            SwitchListTile(
              title: const Text('Më njofto për çdo rënie çmimi', style: TextStyle(fontSize: 14)),
              value: _settings!.anyDrop,
              onChanged: (v) => _saveSettings(_settings!.copyWith(anyDrop: v)),
            ),
            SwitchListTile(
              title: const Text('Kur kthehet masa ime në stok', style: TextStyle(fontSize: 14)),
              value: _settings!.sizeBack,
              onChanged: (v) => _saveSettings(_settings!.copyWith(sizeBack: v)),
            ),
            SwitchListTile(
              title: const Text('Vetëm për zbritje reale', style: TextStyle(fontSize: 14)),
              value: _settings!.onlyReal,
              onChanged: (v) => _saveSettings(_settings!.copyWith(onlyReal: v)),
            ),
            SwitchListTile(
              title: const Text('Kur nisin zbritjet e sezonit', style: TextStyle(fontSize: 14)),
              subtitle: const Text('P.sh. "Filluan zbritjet te Zara"', style: TextStyle(fontSize: 12)),
              value: _settings!.sales,
              onChanged: (v) => _saveSettings(_settings!.copyWith(sales: v)),
            ),
          ]),
        ),
      ],
    ];
  }

  Widget _watchRow(Watch w) {
    final p = w.product;
    final gap = w.targetPrice == null ? null : p.price - w.targetPrice!;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFECECE7))),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _open(p),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            ProductImage(url: p.imageUrl, width: 52, height: 52, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                StoreLabel(p.store.name),
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
                Text(
                  [
                    if (w.targetPrice != null) 'Objektivi ${eur(w.targetPrice!)}',
                    if (w.size != null) 'Masa ${w.size}',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12, color: K.muted),
                ),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(eur(p.price), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                    color: w.reached ? K.greenSoft : K.chip, borderRadius: BorderRadius.circular(6)),
                child: Text(
                  w.reached ? 'Arriti' : (gap == null ? 'Çdo rënie' : '${eur(gap)} larg'),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: w.reached ? K.green : K.muted),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  List<Widget> _alertList() {
    if (_alerts.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('Ende pa njoftime.', style: TextStyle(color: K.muted)),
        )
      ];
    }
    return [
      for (final a in _alerts) ...[
        Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFECECE7))),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: a.productId == null
                ? null
                : () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => ProductScreen(productId: a.productId!))),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  margin: const EdgeInsets.only(top: 5),
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: _alertColor(a.kind), shape: BoxShape.circle),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 2),
                    Text(a.body, style: const TextStyle(fontSize: 13, color: K.muted, height: 1.4)),
                    const SizedBox(height: 4),
                    Text(_when(a.createdAt), style: const TextStyle(fontSize: 12, color: K.muted)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    ];
  }

  Color _alertColor(String kind) => switch (kind) {
        'target' || 'drop' => K.green,
        'fake_warning' => const Color(0xFFE8590C),
        'sale_start' => const Color(0xFFE8590C),
        _ => K.blue,
      };

  String _when(DateTime t) {
    final d = DateTime.now().toUtc().difference(t.toUtc());
    if (d.inMinutes < 60) return '${d.inMinutes} min më parë';
    if (d.inHours < 24) return '${d.inHours} orë më parë';
    if (d.inDays == 1) return 'Dje';
    return '${d.inDays} ditë më parë';
  }

  Future<void> _open(Product p) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(productId: p.id)));
    _load();
  }
}
