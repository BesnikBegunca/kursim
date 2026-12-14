import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../prefs.dart';
import '../theme.dart';
import '../widgets.dart';
import 'product_screen.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onOpenAlerts;
  final int unreadAlerts;

  const HomeScreen({super.key, required this.onOpenAlerts, required this.unreadAlerts});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

const _sorts = <(String, String)>[
  ('best', 'Më të mirat'),
  ('discount', 'Zbritja më e madhe'),
  ('price', 'Çmimi më i ulët'),
  ('newest', 'Më të rejat'),
];

class _HomeScreenState extends State<HomeScreen> {
  final _api = Api.instance;
  final _prefs = Prefs.instance;
  final _search = TextEditingController();
  final _scroll = ScrollController();

  List<Store> _stores = [];
  List<ProductCategory> _categories = [];
  DealSummary? _summary;
  final List<Product> _items = [];
  String? _store;
  String? _category;
  String _sort = 'best';
  String _deal = 'any'; // any | discounted | real
  bool _loading = false;
  bool _done = false;
  int _generation = 0; // ignores results of outdated requests
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) _loadMore();
    });
    _prefs.addListener(_onPrefs);
    _refresh();
  }

  void _onPrefs() => _refresh();

  @override
  void dispose() {
    _prefs.removeListener(_onPrefs);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    _generation++;
    setState(() {
      _items.clear();
      _done = false;
      _loading = false;
      _error = null;
    });
    try {
      final results = await Future.wait([_api.stores(), _api.summary(), _api.categories()]);
      if (!mounted) return;
      setState(() {
        _stores = results[0] as List<Store>;
        _summary = results[1] as DealSummary;
        _categories = results[2] as List<ProductCategory>;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
      return;
    }
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    final gen = _generation;
    setState(() => _loading = true);
    try {
      final page = await _api.products(
        q: _search.text,
        store: _store,
        stores: _prefs.favoriteStores,
        category: _category,
        deal: _deal,
        sort: _sort,
        offset: _items.length,
      );
      if (!mounted || gen != _generation) return;
      setState(() {
        _items.addAll(page);
        _done = page.length < 30;
      });
    } catch (e) {
      if (mounted && gen == _generation) setState(() => _error = e);
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  Future<void> _open(Product p) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProductScreen(productId: p.id)));
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _items.isEmpty) {
      return SafeArea(child: ErrorRetry(error: _error!, onRetry: _refresh));
    }
    final favs = _prefs.favoriteStores;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              sliver: SliverList.list(children: [
                _header(),
                const SizedBox(height: 14),
                _searchField(),
                const SizedBox(height: 14),
              ]),
            ),
            SliverToBoxAdapter(child: _storeChips(favs)),
            if (_categories.isNotEmpty) ...[
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
              SliverToBoxAdapter(child: _categoryChips()),
            ],
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              sliver: SliverList.list(children: [
                if (_summary != null) _summaryCard(_summary!),
                if (_summary != null && _summary!.newSales > 0 && _deal != 'new_sale') ...[
                  const SizedBox(height: 10),
                  _newSalesBanner(_summary!.newSales),
                ],
                const SizedBox(height: 8),
                _sectionHeader(),
              ]),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.66,
                ),
                itemCount: _items.length,
                itemBuilder: (_, i) => ProductTile(product: _items[i], onTap: () => _open(_items[i])),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 32),
                child: Center(
                  child: _loading
                      ? const CircularProgressIndicator()
                      : (_items.isEmpty ? _empty(favs) : const SizedBox.shrink()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(List<String> favs) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: Text(
          favs.isNotEmpty && _store == null
              ? 'Asnjë produkt në dyqanet e tua të preferuara për këtë filtër. Ndrysho dyqanet te Profili.'
              : (_deal == 'any'
                  ? 'Asnjë produkt për këtë kërkim.'
                  : (_deal == 'new_sale'
                      ? 'Asnjë produkt nuk u ul në 48 orët e fundit. Zbritjet e sezonit nisin zakonisht pas Krishtlindjeve.'
                      : 'Asnjë zbritje për këtë kërkim tani. Provo "Të gjitha".')),
          textAlign: TextAlign.center,
          style: const TextStyle(color: K.muted),
        ),
      );

  Widget _header() => Row(
        children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: 'kursim', style: display(26)),
            TextSpan(text: '.', style: display(26, color: K.blue)),
          ])),
          const Spacer(),
          Badge(
            isLabelVisible: widget.unreadAlerts > 0,
            label: Text('${widget.unreadAlerts}'),
            backgroundColor: const Color(0xFFE8590C),
            child: IconButton.outlined(
              tooltip: 'Njoftimet',
              onPressed: widget.onOpenAlerts,
              style: IconButton.styleFrom(backgroundColor: Colors.white, side: const BorderSide(color: K.line)),
              icon: const Icon(Icons.notifications_none_rounded),
            ),
          ),
        ],
      );

  Widget _searchField() => TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _refresh(),
        decoration: InputDecoration(
          hintText: 'Kërko në ${_stores.isEmpty ? 'të gjitha' : _stores.length} dyqane…',
          prefixIcon: const Icon(Icons.search, color: K.muted),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Pastro',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _search.clear();
                    _refresh();
                  }),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: K.line)),
          enabledBorder:
              OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: K.line)),
        ),
        onChanged: (_) => setState(() {}),
      );

  Widget _chipRow({
    required List<(String?, String)> items,
    required String? selected,
    required ValueChanged<String?> onPick,
    bool small = false,
  }) {
    return SizedBox(
      height: small ? 36 : 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (value, label) = items[i];
          final isSel = value == selected;
          return ChoiceChip(
            label: Text(label),
            selected: isSel,
            showCheckmark: false,
            visualDensity: small ? VisualDensity.compact : null,
            onSelected: (_) => onPick(value),
            selectedColor: small ? K.blueSoft : K.ink,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: isSel ? (small ? K.blue : Colors.white) : K.ink,
              fontWeight: FontWeight.w500,
              fontSize: small ? 12 : 14,
            ),
            shape: StadiumBorder(side: BorderSide(color: isSel ? (small ? K.blueSoft : K.ink) : K.line)),
          );
        },
      ),
    );
  }

  Widget _storeChips(List<String> favs) {
    final visible = favs.isEmpty ? _stores : _stores.where((s) => favs.contains(s.slug)).toList();
    return _chipRow(
      items: [(null, favs.isEmpty ? 'Të gjitha' : 'Dyqanet e mia'), ...visible.map((s) => (s.slug, s.name))],
      selected: _store,
      onPick: (v) {
        setState(() => _store = v);
        _refresh();
      },
    );
  }

  Widget _categoryChips() => _chipRow(
        small: true,
        items: [(null, 'Të gjitha kategoritë'), ..._categories.map((c) => (c.slug, c.label))],
        selected: _category,
        onPick: (v) {
          setState(() => _category = v);
          _refresh();
        },
      );

  Widget _summaryCard(DealSummary s) {
    final share = s.products == 0 ? 0.0 : s.withDiscount / s.products;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: K.ink, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${_fmt(s.products)} produkte nga ${s.stores} dyqane',
                    style: const TextStyle(color: Color(0xFFB9BCC2), fontSize: 13)),
                const SizedBox(height: 2),
                Text('${_fmt(s.withDiscount)} në zbritje', style: display(22, color: Colors.white)),
                const SizedBox(height: 4),
                Text('${_fmt(s.real)} zbritje reale · ${_fmt(s.fake)} të rreme',
                    style: const TextStyle(color: Color(0xFFB9BCC2), fontSize: 12)),
              ],
            ),
          ),
          SizedBox(
            width: 52,
            height: 52,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: share.clamp(0.0, 1.0),
                  strokeWidth: 6,
                  color: const Color(0xFF4ADE80),
                  backgroundColor: const Color(0xFF3A3D44),
                ),
              ),
              Text('${(share * 100).round()}%',
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _newSalesBanner(int n) => Material(
        color: K.orangeSoft,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() => _deal = 'new_sale');
            _refresh();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              const Icon(Icons.local_fire_department_outlined, color: K.orange),
              const SizedBox(width: 10),
              Expanded(
                child: Text('${_fmt(n)} produkte sapo u ulën (48 orët e fundit)',
                    style: const TextStyle(fontWeight: FontWeight.w600, color: K.orange)),
              ),
              const Icon(Icons.chevron_right, color: K.orange),
            ]),
          ),
        ),
      );

  String _fmt(int n) {
    final str = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buf.write('.');
      buf.write(str[i]);
    }
    return buf.toString();
  }

  Widget _sectionHeader() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: PopupMenuButton<String>(
                tooltip: 'Rendit',
                initialValue: _sort,
                onSelected: (v) {
                  setState(() => _sort = v);
                  _refresh();
                },
                itemBuilder: (_) => [for (final (v, l) in _sorts) PopupMenuItem(value: v, child: Text(l))],
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: Text(_sorts.firstWhere((s) => s.$1 == _sort).$2,
                        style: display(18), overflow: TextOverflow.ellipsis),
                  ),
                  const Icon(Icons.expand_more),
                ]),
              ),
            ),
          ),
        ],
      ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Segmented<String>(
            options: const [('any', 'Të gjitha'), ('new_sale', 'Të reja'), ('discounted', 'Zbritje'), ('real', 'Reale')],
            value: _deal,
            onChanged: (v) {
              setState(() => _deal = v);
              _refresh();
            },
          ),
        ),
        const SizedBox(height: 8),
      ]);
}
