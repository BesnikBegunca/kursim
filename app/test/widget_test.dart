import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kursim/models.dart';
import 'package:kursim/screens/onboarding_screen.dart';
import 'package:kursim/widgets.dart';

Map<String, dynamic> _product({String? deal = 'fake'}) => {
      'id': 1,
      'store': {'slug': 'zara', 'name': 'Zara', 'website': 'https://www.zara.com'},
      'name': 'Hooded puffer jacket',
      'url': 'https://www.zara.com/p1',
      'image_url': null,
      'price': 29.95,
      'original_price': 39.95,
      'currency': 'EUR',
      'shown_discount_pct': 25.0,
      'deal_kind': deal,
      'real_discount_pct': 0,
      'sizes_in_stock': ['S', 'M'],
      'color': 'Black',
      'watched': false,
    };

void main() {
  test('parses a product from the API', () {
    final p = Product.fromJson(_product());
    expect(p.dealKind, DealKind.fake);
    expect(p.price, 29.95);
    expect(p.realDiscountPct, 0.0);
    expect(p.sizesInStock, ['S', 'M']);
  });

  test('parses product detail with verdict and alternative', () {
    final d = ProductDetail.fromJson({
      ..._product(),
      'composition': '100% polyester',
      'category': 'jacket',
      'last_seen': '2026-12-10T21:07:35.140194',
      'verdict': {
        'kind': 'fake',
        'reason': 'x',
        'usual_price': 29.95,
        'min_price': 27.85,
        'max_price': 39.84,
        'median_price': 29.95,
        'inflated_from': 39.84,
        'inflated_days_before_sale': 8,
        'price_since': '2026-12-10T21:07:35',
      },
      'best_alternative': {
        'product': {..._product(deal: 'none'), 'id': 2, 'price': 25.99},
        'score': 92,
        'difference': -3.96,
      },
    });
    expect(d.verdict.kind, DealKind.fake);
    expect(d.lastSeen.isUtc, isTrue);
    expect(d.bestAlternative!.difference, -3.96);
  });

  testWidgets('deal badge shows a fake discount', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: DealBadge(kind: DealKind.fake, shownPct: 25)),
    ));
    expect(find.text('E rreme −25%'), findsOneWidget);
  });

  testWidgets('onboarding pages through to the end', (tester) async {
    var done = false;
    await tester.pumpWidget(MaterialApp(home: OnboardingScreen(onDone: () => done = true)));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Vazhdo'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Fillo'));
    expect(done, isTrue);
  });
}
