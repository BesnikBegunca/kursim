import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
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

class _HomeScreenState extends State<HomeScreen> {
  final _api = Api.instance;
  final _search = TextEditingController();
  final _scroll = ScrollController();

  List<Store> _stores = [];
  Summary? _summary;
  final List<Product> _items = [];
  String? _store;
  bool _realOnly = false;
  bool _loading = false;
  bool _done = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) _loadMore();
    });
    _refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _items.clear();
      _done = false;
      _error = null;
    });
    try {
      final results = await Future.wait([_api.stores(), _api.summary()]);
      if (!mounted) return;
      setState(() {
        _stores = results[0] as List<Store>;
        _summary = results[1] as Summary;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
      return;
    }
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    setState(() => _loading = true);
    try {
      final page = await _api.products(
        q: _search.text,
        store: _store,
        deal: _realOnly ? 'real' : 'discounted',
        offset: _items.length,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _done = page.length < 30;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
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
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          controller: _scroll,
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
            SliverToBoxAdapter(child: _storeChips()),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              sliver: SliverList.list(children: [
                if (_summary != null) _summaryCard(_summary!),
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
                      : (_items.isEmpty
                          ? const Text('Asnjë produkt për këtë kërkim.', style: TextStyle(color: K.muted))
                          : const SizedBox.shrink()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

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

  Widget _storeChips() {
    final chips = <(String?, String)>[(null, 'Të gjitha'), ..._stores.map((s) => (s.slug, s.name))];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (slug, label) = chips[i];
          final selected = slug == _store;
          return ChoiceChip(
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            onSelected: (_) {
              setState(() => _store = slug);
              _refresh();
            },
            selectedColor: K.ink,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(color: selected ? Colors.white : K.ink, fontWeight: FontWeight.w500),
            shape: StadiumBorder(side: BorderSide(color: selected ? K.ink : K.line)),
          );
        },
      ),
    );
  }

  Widget _summaryCard(Summary s) {
    final share = s.withDiscount == 0 ? 0.0 : s.real / s.withDiscount;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: K.ink, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${s.withDiscount} produkte në zbritje', style: const TextStyle(color: Color(0xFFB9BCC2), fontSize: 13)),
                const SizedBox(height: 2),
                Text('${s.real} janë zbritje reale', style: display(22, color: Colors.white)),
                const SizedBox(height: 4),
                Text('${s.fake} të shënuara si të rreme', style: const TextStyle(color: Color(0xFFB9BCC2), fontSize: 12)),
              ],
            ),
          ),
          SizedBox(
            width: 52,
            height: 52,
            child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(
                value: share.clamp(0.0, 1.0),
                strokeWidth: 6,
                color: const Color(0xFF4ADE80),
                backgroundColor: const Color(0xFF3A3D44),
              ),
              Text('${(share * 100).round()}%',
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader() => Row(
        children: [
          Text('Zbritjet më të mira', style: display(19)),
          const Spacer(),
          const Text('Vetëm reale', style: TextStyle(fontSize: 13)),
          Switch(
            value: _realOnly,
            onChanged: (v) {
              setState(() => _realOnly = v);
              _refresh();
            },
          ),
        ],
      );
}
