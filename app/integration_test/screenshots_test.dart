// App Store screenshots on a simulator:
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/screenshots_test.dart --dart-define=SCREENSHOTS=true --dart-define=API_URL=...
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kursim/main.dart' as app;
import 'package:kursim/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> wait(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    await wait(t, 1.5);
    await binding.takeScreenshot(name);
  }

  testWidgets('App Store screenshots', (t) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    app.main();
    await wait(t, 3);

    // Onboarding, page 2 ("Zbritje reale apo e rreme?")
    await t.tap(find.text('Vazhdo'));
    await wait(t, 1);
    await shot(t, '05_prezantimi');
    await t.tap(find.text('Kalo'));
    await wait(t, 10); // first data load + pictures

    await shot(t, '01_kreu');

    // Product page
    await t.tap(find.byType(ProductTile).first);
    await wait(t, 8);
    await shot(t, '02_produkti');

    // Watch it
    final watch = find.text('Monitoro çmimin');
    if (watch.evaluate().isNotEmpty) {
      await t.tap(watch);
      await wait(t, 1.5);
      final start = find.text('Fillo monitorimin');
      if (start.evaluate().isNotEmpty) {
        await t.tap(start);
        await wait(t, 3);
      }
    }

    // Compare
    final cmp = find.byIcon(Icons.compare_arrows);
    if (cmp.evaluate().isNotEmpty) {
      await t.ensureVisible(cmp.first);
      await wait(t, 0.5);
      await t.tap(cmp.first);
      await wait(t, 6);
      await shot(t, '03_krahaso');
      await t.pageBack();
      await wait(t, 1);
    }
    await t.pageBack();
    await wait(t, 2);

    // Monitoro tab
    await t.tap(find.text('Monitoro').last);
    await wait(t, 5);
    await shot(t, '04_monitoro');
  });
}
