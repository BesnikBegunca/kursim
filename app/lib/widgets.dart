import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

class DealBadge extends StatelessWidget {
  final DealKind kind;
  final double? shownPct;
  final double? realPct;

  const DealBadge({super.key, required this.kind, this.shownPct, this.realPct});

  @override
  Widget build(BuildContext context) {
    final (String text, Color bg, Color fg) = switch (kind) {
      DealKind.real => ('Reale −${(realPct ?? shownPct ?? 0).round()}%', K.greenSoft, K.green),
      DealKind.fake => ('E rreme −${(shownPct ?? 0).round()}%', K.orangeSoft, K.orange),
      DealKind.lowest => ('Më i ulëti 90 ditë', K.blueSoft, K.blue),
      DealKind.fresh => shownPct != null ? ('−${shownPct!.round()}%', K.chip, K.ink) : ('', K.chip, K.ink),
      DealKind.none => shownPct != null ? ('−${shownPct!.round()}%', K.chip, K.ink) : ('', K.chip, K.ink),
    };
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

class ProductImage extends StatelessWidget {
  final String? url;
  final double? width;
  final double? height;
  final double radius;

  const ProductImage({super.key, this.url, this.width, this.height, this.radius = 0});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: width,
      height: height,
      color: const Color(0xFFDCDFE6),
      alignment: Alignment.center,
      child: Icon(Icons.checkroom_outlined, color: K.ink.withValues(alpha: 0.3), size: 36),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url == null
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url!,
              width: width,
              height: height,
              fit: BoxFit.cover,
              placeholder: (_, __) => placeholder,
              errorWidget: (_, __, ___) => placeholder,
            ),
    );
  }
}

class StoreLabel extends StatelessWidget {
  final String name;
  const StoreLabel(this.name, {super.key});

  @override
  Widget build(BuildContext context) => Text(
        name.toUpperCase(),
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: K.muted),
      );
}

class ProductTile extends StatelessWidget {
  final Product product;
  final VoidCallback onTap;

  const ProductTile({super.key, required this.product, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = product;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ProductImage(url: p.imageUrl),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: DealBadge(kind: p.dealKind, shownPct: p.shownDiscountPct, realPct: p.realDiscountPct),
                  ),
                  if (p.watched)
                    const Positioned(
                      bottom: 8,
                      right: 8,
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Colors.white,
                        child: Icon(Icons.notifications_active_outlined, size: 16, color: K.blue),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StoreLabel(p.store.name),
                  const SizedBox(height: 2),
                  Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  PriceRow(price: p.price, original: p.originalPrice),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PriceRow extends StatelessWidget {
  final double price;
  final double? original;
  final double size;

  const PriceRow({super.key, required this.price, this.original, this.size = 16});

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(eur(price), style: TextStyle(fontSize: size, fontWeight: FontWeight.w700)),
          if (original != null && original! > price) ...[
            const SizedBox(width: 6),
            Text(eur(original!),
                style: TextStyle(
                    fontSize: size * 0.75, color: K.muted, decoration: TextDecoration.lineThrough)),
          ],
        ],
      );
}

class ErrorRetry extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;

  const ErrorRetry({super.key, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded, size: 40, color: K.muted),
              const SizedBox(height: 12),
              Text('$error', textAlign: TextAlign.center, style: const TextStyle(color: K.muted)),
              const SizedBox(height: 12),
              FilledButton(onPressed: onRetry, child: const Text('Provo përsëri')),
            ],
          ),
        ),
      );
}

class Segmented<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  const Segmented({super.key, required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: K.chip, borderRadius: BorderRadius.circular(10)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (v, label) in options)
              GestureDetector(
                onTap: () => onChanged(v),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: v == value ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(label,
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600, color: v == value ? K.ink : K.muted)),
                ),
              ),
          ],
        ),
      );
}
