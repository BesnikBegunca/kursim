import 'package:flutter/material.dart';

import '../theme.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Page {
  final IconData icon;
  final Color bg;
  final Color fg;
  final String title;
  final String body;
  const _Page(this.icon, this.bg, this.fg, this.title, this.body);
}

const _pages = [
  _Page(Icons.storefront_outlined, K.blueSoft, K.blue, 'Të gjitha dyqanet në një vend',
      'Zara, Bershka, Pull&Bear, Stradivarius, Mango, Massimo Dutti, Oysho dhe Zara Home — zbritjet e tyre, të mbledhura disa herë në ditë.'),
  _Page(Icons.verified_outlined, K.greenSoft, K.green, 'Zbritje reale apo e rreme?',
      'Ruajmë historikun e çmimit. Nëse çmimi u ngrit para "zbritjes", të paralajmërojmë.'),
  _Page(Icons.compare_arrows, K.orangeSoft, K.orange, 'I njëjti produkt, më lirë',
      'Shohim nëse i njëjti produkt ose një shumë i ngjashëm kushton më pak në një dyqan tjetër.'),
  _Page(Icons.notifications_active_outlined, K.blueSoft, K.blue, 'Monitoro dhe prit',
      'Vendos çmimin që do të paguash. Të lajmërojmë kur bie çmimi ose kthehet masa jote.'),
];

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _ctrl = PageController();
  int _page = 0;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: widget.onDone, child: const Text('Kalo')),
          ),
          Expanded(
            child: PageView.builder(
              controller: _ctrl,
              itemCount: _pages.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) {
                final p = _pages[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(color: p.bg, shape: BoxShape.circle),
                      child: Icon(p.icon, size: 64, color: p.fg),
                    ),
                    const SizedBox(height: 32),
                    Text(p.title, textAlign: TextAlign.center, style: display(26)),
                    const SizedBox(height: 12),
                    Text(p.body,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16, color: K.muted, height: 1.5)),
                  ]),
                );
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _pages.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _page ? K.ink : K.ink.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
                backgroundColor: K.blue,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: last
                  ? widget.onDone
                  : () => _ctrl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
              child: Text(last ? 'Fillo' : 'Vazhdo', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ),
        ]),
      ),
    );
  }
}
