import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'product_screen.dart';

/// Same product (or very similar) in other stores, cheapest first.
class CompareScreen extends StatefulWidget {
  final int productId;
  const CompareScreen({super.key, required this.productId});

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  Product? _product;
  List<Alternative> _alts = [];
  int _minScore = 60; // 85 = "very similar"
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (p, alts) = await Api.instance.compare(widget.productId, minScore: _minScore);
      if (mounted) {
        setState(() {
          _product = p;
          _alts = alts;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Krahaso', style: display(22))),
      body: _error != null
          ? ErrorRetry(error: _error!, onRetry: _load)
          : (_product == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(onRefresh: _load, child: _list(_product!))),
    );
  }

  Widget _list(Product p) {
    final cheapest = _alts.where((a) => a.difference < 0).toList();
    final rows = [..._alts, null]; // null = the product itself, inserted by price
    rows.sort((a, b) => (a?.product.price ?? p.price).compareTo(b?.product.price ?? p.price));

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: K.ink, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            ProductImage(url: p.imageUrl, width: 56, height: 56, radius: 12),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Po shikon te ${p.store.name}', style: const TextStyle(fontSize: 12, color: Color(0xFFB9BCC2))),
                Text(p.name, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                Text([eur(p.price), if (p.color != null) p.color!].join(' · '),
                    style: const TextStyle(fontSize: 13, color: Color(0xFFB9BCC2))),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        if (cheapest.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: K.greenSoft, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              const Icon(Icons.check_rounded, color: K.green, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${_bestOf(cheapest).product.store.name} e ka më lirë: '
                  '${eur(_bestOf(cheapest).product.price)} (kurson ${eur(-_bestOf(cheapest).difference)})',
                  style: const TextStyle(color: Color(0xFF0A4A2E), fontSize: 14, fontWeight: FontWeight.w500),
                ),
              ),
            ]),
          )
        else if (!_loading)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: K.chip, borderRadius: BorderRadius.circular(14)),
            child: const Text('Ky është çmimi më i mirë që gjetëm.', style: TextStyle(fontSize: 14)),
          ),
        const SizedBox(height: 14),
        Row(children: [
          Text('${_alts.length} dyqane të tjera', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const Spacer(),
          Segmented<int>(
            options: const [(85, 'Shumë të ngjashme'), (60, 'Të gjitha')],
            value: _minScore,
            onChanged: (v) {
              setState(() => _minScore = v);
              _load();
            },
          ),
        ]),
        const SizedBox(height: 10),
        if (_loading) const LinearProgressIndicator(),
        for (final r in rows) ...[
          _row(r, p, isBest: r != null && cheapest.isNotEmpty && r == _bestOf(cheapest)),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        const Text(
          'Përputhja llogaritet nga emri, kategoria, ngjyra, materiali dhe çmimi. '
          'Asgjë nuk blihet këtu — blen direkt te dyqani.',
          style: TextStyle(fontSize: 12, color: K.muted, height: 1.45),
        ),
      ],
    );
  }

  Alternative _bestOf(List<Alternative> cheaper) =>
      cheaper.reduce((a, b) => b.product.price < a.product.price ? b : a);

  Widget _row(Alternative? a, Product current, {required bool isBest}) {
    final p = a?.product ?? current;
    final here = a == null;
    final diff = a?.difference;
    final diffColor = here ? K.muted : (diff! < 0 ? K.green : K.orange);
    final diffText = here ? 'aktual' : (diff! < 0 ? '−${eur(-diff)}' : '+${eur(diff)}');

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: isBest ? K.green : const Color(0xFFECECE7), width: isBest ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: here
            ? null
            : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(productId: p.id))),
        onLongPress: () => launchUrl(Uri.parse(p.url), mode: LaunchMode.externalApplication),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            ProductImage(url: p.imageUrl, width: 52, height: 52, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  StoreLabel(p.store.name),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: !here && (a?.score ?? 0) >= 85 ? K.blueSoft : K.chip,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(here ? 'Ky produkt' : '${a?.score ?? 0}%',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: !here && (a?.score ?? 0) >= 85 ? K.blue : K.muted)),
                  ),
                ]),
                const SizedBox(height: 2),
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
                if (p.sizesInStock.isNotEmpty)
                  Text('${p.sizesInStock.join(' · ')} në stok', style: const TextStyle(fontSize: 12, color: K.muted)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(eur(p.price), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text(diffText, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: diffColor)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// The "Krahaso" tab: pick a product to compare.
class CompareHub extends StatefulWidget {
  const CompareHub({super.key});

  @override
  State<CompareHub> createState() => _CompareHubState();
}

class _CompareHubState extends State<CompareHub> {
  final _q = TextEditingController();
  List<Product> _results = [];
  bool _loading = false;

  Future<void> _search() async {
    if (_q.text.trim().isEmpty) return;
    setState(() => _loading = true);
    try {
      final r = await Api.instance.products(q: _q.text, deal: 'any', sort: 'price');
      if (mounted) setState(() => _results = r);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text('Krahaso', style: display(26)),
          const SizedBox(height: 4),
          const Text('Gjej produktin dhe shiko ku e ke më lirë.', style: TextStyle(color: K.muted)),
          const SizedBox(height: 14),
          TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: 'p.sh. xhaketë puffer, wide leg jeans',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: K.line)),
              enabledBorder:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: K.line)),
            ),
          ),
          const SizedBox(height: 14),
          if (_loading) const LinearProgressIndicator(),
          for (final p in _results)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ProductImage(url: p.imageUrl, width: 48, height: 48, radius: 10),
              title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${p.store.name} · ${eur(p.price)}'),
              trailing: const Icon(Icons.compare_arrows),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CompareScreen(productId: p.id))),
            ),
        ],
      ),
    );
  }
}
