double? _d(dynamic v) => v == null ? null : (v as num).toDouble();

/// The API sends UTC timestamps without a zone suffix.
DateTime _utc(String s) => DateTime.parse(s.endsWith('Z') || s.contains('+') ? s : '${s}Z');

class Store {
  final String slug;
  final String name;
  final String website;

  Store({required this.slug, required this.name, required this.website});

  factory Store.fromJson(Map<String, dynamic> j) =>
      Store(slug: j['slug'], name: j['name'], website: j['website'] ?? '');
}

class ProductCategory {
  final String slug;
  final String label;
  final int count;

  ProductCategory.fromJson(Map<String, dynamic> j)
      : slug = j['slug'],
        label = j['label'],
        count = j['count'];
}

/// real | fake | lowest | none | new
enum DealKind { real, fake, lowest, none, fresh }

DealKind dealKindFrom(String? s) {
  switch (s) {
    case 'real':
      return DealKind.real;
    case 'fake':
      return DealKind.fake;
    case 'lowest':
      return DealKind.lowest;
    case 'new':
      return DealKind.fresh;
    default:
      return DealKind.none;
  }
}

class Product {
  final int id;
  final Store store;
  final String name;
  final String url;
  final String? imageUrl;
  final double price;
  final double? originalPrice;
  final String currency;
  final double? shownDiscountPct;
  final DealKind dealKind;
  final double? realDiscountPct;
  final List<String> sizesInStock;
  final String? color;
  bool watched;

  Product({
    required this.id,
    required this.store,
    required this.name,
    required this.url,
    required this.imageUrl,
    required this.price,
    required this.originalPrice,
    required this.currency,
    required this.shownDiscountPct,
    required this.dealKind,
    required this.realDiscountPct,
    required this.sizesInStock,
    required this.color,
    required this.watched,
  });

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: j['id'],
        store: Store.fromJson(j['store']),
        name: j['name'],
        url: j['url'],
        imageUrl: j['image_url'],
        price: _d(j['price'])!,
        originalPrice: _d(j['original_price']),
        currency: j['currency'] ?? 'EUR',
        shownDiscountPct: _d(j['shown_discount_pct']),
        dealKind: dealKindFrom(j['deal_kind']),
        realDiscountPct: _d(j['real_discount_pct']),
        sizesInStock: List<String>.from(j['sizes_in_stock'] ?? const []),
        color: j['color'],
        watched: j['watched'] ?? false,
      );
}

class Verdict {
  final DealKind kind;
  final String reason;
  final double? usualPrice;
  final double? minPrice;
  final double? maxPrice;
  final double? medianPrice;
  final double? inflatedFrom;
  final int? inflatedDaysBeforeSale;

  Verdict.fromJson(Map<String, dynamic> j)
      : kind = dealKindFrom(j['kind']),
        reason = j['reason'] ?? '',
        usualPrice = _d(j['usual_price']),
        minPrice = _d(j['min_price']),
        maxPrice = _d(j['max_price']),
        medianPrice = _d(j['median_price']),
        inflatedFrom = _d(j['inflated_from']),
        inflatedDaysBeforeSale = j['inflated_days_before_sale'];
}

class Alternative {
  final Product product;
  final int score;
  final double difference;

  Alternative.fromJson(Map<String, dynamic> j)
      : product = Product.fromJson(j['product']),
        score = j['score'],
        difference = _d(j['difference'])!;
}

class ProductDetail {
  final Product product;
  final List<String> images;
  final String? composition;
  final DateTime lastSeen;
  final Verdict verdict;
  final Alternative? bestAlternative;

  ProductDetail.fromJson(Map<String, dynamic> j)
      : product = Product.fromJson(j),
        images = List<String>.from(j['images'] ?? const []),
        composition = j['composition'],
        lastSeen = _utc(j['last_seen']),
        verdict = Verdict.fromJson(j['verdict']),
        bestAlternative =
            j['best_alternative'] == null ? null : Alternative.fromJson(j['best_alternative']);
}

class PricePoint {
  final DateTime date;
  final double price;
  final double? originalPrice;

  PricePoint.fromJson(Map<String, dynamic> j)
      : date = DateTime.parse(j['date']),
        price = _d(j['price'])!,
        originalPrice = _d(j['original_price']);
}

class DealSummary {
  final int products;
  final int withDiscount;
  final int real;
  final int fake;
  final int stores;
  final int newSales;

  DealSummary.fromJson(Map<String, dynamic> j)
      : products = j['products'],
        withDiscount = j['with_discount'],
        real = j['real'],
        fake = j['fake'],
        stores = j['stores'] ?? 0,
        newSales = j['new_sales'] ?? 0;
}

class Watch {
  final int id;
  final Product product;
  final double? targetPrice;
  final String? size;
  final bool reached;

  Watch.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        product = Product.fromJson(j['product']),
        targetPrice = _d(j['target_price']),
        size = j['size'],
        reached = j['reached'];
}

class AlertItem {
  final int id;
  final int? productId;
  final String kind;
  final String title;
  final String body;
  final bool read;
  final DateTime createdAt;

  AlertItem.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        productId = j['product_id'],
        kind = j['kind'],
        title = j['title'],
        body = j['body'],
        read = j['read'],
        createdAt = _utc(j['created_at']);
}

class NotifySettings {
  bool anyDrop;
  bool sizeBack;
  bool onlyReal;
  bool sales;

  NotifySettings({required this.anyDrop, required this.sizeBack, required this.onlyReal, this.sales = true});

  factory NotifySettings.fromJson(Map<String, dynamic> j) => NotifySettings(
      anyDrop: j['notify_any_drop'],
      sizeBack: j['notify_size_back'],
      onlyReal: j['only_real'],
      sales: j['notify_sales'] ?? true);

  NotifySettings copyWith({bool? anyDrop, bool? sizeBack, bool? onlyReal, bool? sales}) => NotifySettings(
      anyDrop: anyDrop ?? this.anyDrop,
      sizeBack: sizeBack ?? this.sizeBack,
      onlyReal: onlyReal ?? this.onlyReal,
      sales: sales ?? this.sales);

  Map<String, dynamic> toJson() =>
      {'notify_any_drop': anyDrop, 'notify_size_back': sizeBack, 'only_real': onlyReal, 'notify_sales': sales};
}

class LiveSize {
  final String name;
  final bool inStock;
  final bool soon;

  LiveSize.fromJson(Map<String, dynamic> j)
      : name = j['name'] ?? '',
        inStock = j['in_stock'] ?? false,
        soon = j['soon'] ?? false;
}

class LiveInfo {
  final bool supported;
  final List<LiveSize> sizes;

  LiveInfo.fromJson(Map<String, dynamic> j)
      : supported = j['supported'] ?? false,
        sizes = ((j['sizes'] as List?) ?? const []).map((s) => LiveSize.fromJson(s)).toList();
}
