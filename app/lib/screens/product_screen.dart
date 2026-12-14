import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../prefs.dart';
import '../push.dart';
import '../theme.dart';
import '../widgets.dart';
import 'compare_screen.dart';

class ProductScreen extends StatefulWidget {
  final int productId;
  const ProductScreen({super.key, required this.productId});

  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  final _api = Api.instance;
  ProductDetail? _d;
  LiveInfo? _live;
  List<PricePoint> _history = [];
  int _days = 90;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await _api.product(widget.productId);
      final h = await _api.history(widget.productId, _days);
      if (mounted) {
        setState(() {
          _d = d;
          _history = h;
        });
      }
      _api.live(widget.productId).then((l) {
        if (mounted) setState(() => _live = l);
      }).catchError((_) {});
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _setRange(int days) async {
    setState(() => _days = days);
    final h = await _api.history(widget.productId, days);
    if (mounted) setState(() => _history = h);
  }

  Future<void> _toggleWatch() async {
    final p = _d!.product;
    if (p.watched) {
      setState(() => _busy = true);
      await _api.unwatch(p.id);
      setState(() {
        p.watched = false;
        _busy = false;
      });
      return;
    }
    final result = await showModalBottomSheet<(double, String?)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (_) => _WatchSheet(product: p, minPrice: _d!.verdict.minPrice),
    );
    if (result == null) return;
    setState(() => _busy = true);
    try {
      await _api.watch(p.id, targetPrice: result.$1, size: result.$2);
      setState(() => p.watched = true);
      Push.instance.enable();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Do të të lajmërojmë kur bie nën ${eur(result.$1)}.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Scaffold(appBar: AppBar(), body: ErrorRetry(error: _error!, onRetry: _load));
    final d = _d;
    if (d == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final p = d.product;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: K.bg,
            leading: Padding(
              padding: const EdgeInsets.all(6),
              child: IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: K.ink),
                tooltip: 'Kthehu',
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: K.ink),
                  tooltip: 'Shpërndaje',
                  icon: const Icon(Icons.ios_share, size: 18),
                  onPressed: () => Share.share(
                    '${p.store.name} · ${p.name} — ${eur(p.price)}'
                    '${d.verdict.kind == DealKind.fake ? ' (kujdes: zbritje e rreme sipas Kursim)' : ''}\n${p.url}',
                  ),
                ),
              ),
            ],
            expandedHeight: 460,
            flexibleSpace: FlexibleSpaceBar(
              background: _Gallery(images: d.images.isEmpty ? [if (p.imageUrl != null) p.imageUrl!] : d.images),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
            sliver: SliverList.list(children: [
              StoreLabel('${p.store.name} · ${_ago(d.lastSeen)}'),
              const SizedBox(height: 2),
              Text(p.name, style: display(22)),
              const SizedBox(height: 6),
              Row(children: [
                PriceRow(price: p.price, original: p.originalPrice, size: 24),
                const SizedBox(width: 8),
                if (p.shownDiscountPct != null)
                  Text('−${p.shownDiscountPct!.round()}% sipas dyqanit',
                      style: const TextStyle(fontSize: 13, color: K.muted, fontWeight: FontWeight.w600)),
              ]),
              const SizedBox(height: 10),
              _Sizes(live: _live, fallback: p.sizesInStock, mySize: Prefs.instance.mySize),
              const SizedBox(height: 14),
              _VerdictCard(verdict: d.verdict, price: p.price),
              if (d.bestAlternative != null) ...[
                const SizedBox(height: 12),
                _CheaperStrip(
                  alt: d.bestAlternative!,
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => CompareScreen(productId: p.id))),
                ),
              ] else ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => CompareScreen(productId: p.id))),
                  icon: const Icon(Icons.compare_arrows),
                  label: const Text('Krahaso në dyqanet e tjera'),
                ),
              ],
              const SizedBox(height: 12),
              _HistoryCard(
                history: _history,
                verdict: d.verdict,
                days: _days,
                onRange: _setRange,
              ),
            ]),
          ),
        ],
      ),
      bottomSheet: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: K.line))),
        child: Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _busy ? null : _toggleWatch,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: p.watched ? K.greenSoft : K.blue,
                foregroundColor: p.watched ? K.green : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: Icon(p.watched ? Icons.notifications_active : Icons.notifications_none),
              label: Text(p.watched ? 'Duke monitoruar' : 'Monitoro çmimin',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(
            onPressed: () => launchUrl(Uri.parse(p.url), mode: LaunchMode.externalApplication),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 52),
              foregroundColor: K.ink,
              side: const BorderSide(color: K.ink),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text('Hap në ${p.store.name}', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }

  String _ago(DateTime t) {
    final diff = DateTime.now().toUtc().difference(t.toUtc());
    if (diff.inMinutes < 60) return 'përditësuar ${diff.inMinutes} min më parë';
    if (diff.inHours < 24) return 'përditësuar ${diff.inHours} orë më parë';
    return 'përditësuar ${diff.inDays} ditë më parë';
  }
}

class _VerdictCard extends StatelessWidget {
  final Verdict verdict;
  final double price;
  const _VerdictCard({required this.verdict, required this.price});

  @override
  Widget build(BuildContext context) {
    final (String title, Color bg, Color fg, IconData icon) = switch (verdict.kind) {
      DealKind.fake => ('Zbritje e rreme', K.orangeSoft, K.orange, Icons.warning_amber_rounded),
      DealKind.real => ('Zbritje reale', K.greenSoft, K.green, Icons.verified_outlined),
      DealKind.lowest => ('Çmimi më i ulët', K.blueSoft, K.blue, Icons.trending_down),
      DealKind.fresh => ('Ende pa histori', K.chip, K.muted, Icons.hourglass_empty),
      DealKind.none => ('Çmim i zakonshëm', K.chip, K.ink, Icons.info_outline),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: fg),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: fg, fontSize: 15)),
            const SizedBox(height: 2),
            Text(verdict.reason, style: TextStyle(fontSize: 13, height: 1.4, color: fg.withValues(alpha: 0.9))),
          ]),
        ),
      ]),
    );
  }
}

class _CheaperStrip extends StatelessWidget {
  final Alternative alt;
  final VoidCallback onTap;
  const _CheaperStrip({required this.alt, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              const CircleAvatar(
                  radius: 18, backgroundColor: K.greenSoft, child: Icon(Icons.compare_arrows, color: K.green, size: 18)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Më lirë te ${alt.product.store.name}: ${eur(alt.product.price)}',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  Text('I ngjashëm ${alt.score}% · kurson ${eur(-alt.difference)}',
                      style: const TextStyle(fontSize: 12, color: K.muted)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: K.muted),
            ]),
          ),
        ),
      );
}

class _HistoryCard extends StatelessWidget {
  final List<PricePoint> history;
  final Verdict verdict;
  final int days;
  final ValueChanged<int> onRange;

  const _HistoryCard({required this.history, required this.verdict, required this.days, required this.onRange});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFECECE7))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('Historiku i çmimit', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const Spacer(),
          Segmented<int>(options: const [(30, '30D'), (90, '90D'), (365, '1V')], value: days, onChanged: onRange),
        ]),
        const SizedBox(height: 14),
        SizedBox(height: 140, child: history.length < 2 ? _empty() : _chart()),
        const SizedBox(height: 10),
        Row(children: [
          _stat('Më i ulëti', verdict.minPrice, K.green),
          _stat('Mesatarja', verdict.medianPrice, K.ink),
          _stat('Më i larti', verdict.maxPrice, K.ink),
        ]),
      ]),
    );
  }

  Widget _empty() => const Center(
      child: Text('Historiku fillon sot. Kthehu pas disa ditësh.', style: TextStyle(color: K.muted)));

  Widget _chart() {
    final first = history.first.date;
    final spots = [
      for (final p in history) FlSpot(p.date.difference(first).inDays.toDouble(), p.price),
    ];
    final prices = history.map((p) => p.price);
    final lo = prices.reduce((a, b) => a < b ? a : b);
    final hi = prices.reduce((a, b) => a > b ? a : b);
    final pad = ((hi - lo) * 0.2).clamp(1.0, double.infinity);
    return LineChart(LineChartData(
      minY: lo - pad,
      maxY: hi + pad,
      gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 40,
            interval: ((hi + pad) - (lo - pad)) / 2,
            getTitlesWidget: (v, _) =>
                Text('€${v.toStringAsFixed(0)}', style: const TextStyle(fontSize: 10, color: K.muted)),
          ),
        ),
      ),
      extraLinesData: ExtraLinesData(horizontalLines: [
        if (verdict.medianPrice != null)
          HorizontalLine(y: verdict.medianPrice!, color: const Color(0xFF9A9EA6), strokeWidth: 1, dashArray: [3, 4]),
      ]),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isStepLineChart: true,
          color: K.ink,
          barWidth: 2.2,
          dotData: FlDotData(
            show: true,
            checkToShowDot: (s, _) => s == spots.last,
            getDotPainter: (_, __, ___, ____) =>
                FlDotCirclePainter(radius: 4.5, color: K.blue, strokeWidth: 2, strokeColor: Colors.white),
          ),
          belowBarData: BarAreaData(show: true, color: K.blue.withValues(alpha: 0.05)),
        ),
      ],
    ));
  }

  Widget _stat(String label, double? v, Color color) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: K.muted)),
          Text(v == null ? '–' : eur(v), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color)),
        ]),
      );
}

class _WatchSheet extends StatefulWidget {
  final Product product;
  final double? minPrice;
  const _WatchSheet({required this.product, this.minPrice});

  @override
  State<_WatchSheet> createState() => _WatchSheetState();
}

class _WatchSheetState extends State<_WatchSheet> {
  late double _target;
  String? _size = Prefs.instance.mySize;

  @override
  void initState() {
    super.initState();
    final p = widget.product.price;
    _target = (widget.minPrice != null && widget.minPrice! < p) ? widget.minPrice! : (p * 0.85);
    _target = double.parse(_target.toStringAsFixed(2));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Më lajmëro kur…', style: display(20)),
        const SizedBox(height: 16),
        Text('Çmimi bie nën ${eur(_target)}', style: const TextStyle(fontWeight: FontWeight.w600)),
        Slider(
          value: _target.clamp(p.price * 0.3, p.price),
          min: p.price * 0.3,
          max: p.price,
          onChanged: (v) => setState(() => _target = double.parse(v.toStringAsFixed(2))),
        ),
        ...[
          const SizedBox(height: 8),
          const Text('Masa ime (opsionale)', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final s in const ['XS', 'S', 'M', 'L', 'XL', 'XXL'])
              ChoiceChip(
                label: Text(s),
                selected: _size == s,
                onSelected: (sel) => setState(() => _size = sel ? s : null),
              ),
          ]),
        ],
        const SizedBox(height: 20),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => Navigator.pop(context, (_target, _size)),
          child: const Text('Fillo monitorimin'),
        ),
      ]),
    );
  }
}


class _Gallery extends StatefulWidget {
  final List<String> images;
  const _Gallery({required this.images});

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final imgs = widget.images;
    if (imgs.isEmpty) return const ProductImage(url: null);
    return Stack(fit: StackFit.expand, children: [
      PageView.builder(
        itemCount: imgs.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (_, i) => ProductImage(url: imgs[i]),
      ),
      if (imgs.length > 1)
        Positioned(
          bottom: 14,
          left: 0,
          right: 0,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < imgs.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: i == _page ? 1 : 0.6),
                  borderRadius: BorderRadius.circular(3),
                  boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3)],
                ),
              ),
          ]),
        ),
    ]);
  }
}

class _Sizes extends StatelessWidget {
  final LiveInfo? live;
  final List<String> fallback;
  final String? mySize;
  const _Sizes({required this.live, required this.fallback, this.mySize});

  @override
  Widget build(BuildContext context) {
    final l = live;
    if (l == null) {
      if (fallback.isEmpty) return const SizedBox.shrink();
      return Text('Në stok: ${fallback.join(' · ')}', style: const TextStyle(color: K.muted, fontSize: 13));
    }
    if (!l.supported || l.sizes.isEmpty) {
      if (fallback.isEmpty) return const SizedBox.shrink();
      return Text('Në stok: ${fallback.join(' · ')}', style: const TextStyle(color: K.muted, fontSize: 13));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Masat tani në dyqan', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final s in l.sizes)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: s.inStock ? (s.name == mySize ? K.greenSoft : Colors.white) : K.chip,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: s.name == mySize ? K.green : const Color(0xFFE4E4DF)),
            ),
            child: Text(
              s.soon && !s.inStock ? '${s.name} · së shpejti' : s.name,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: s.inStock ? K.ink : K.muted,
                decoration: s.inStock || s.soon ? null : TextDecoration.lineThrough,
              ),
            ),
          ),
      ]),
    ]);
  }
}
