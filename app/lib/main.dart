import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'prefs.dart';
import 'push.dart';
import 'screens/product_screen.dart';
import 'screens/compare_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/watchlist_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Prefs.instance.load();
  runApp(const KursimApp());
}

class KursimApp extends StatelessWidget {
  const KursimApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Kursim',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('sq'),
        supportedLocales: const [Locale('sq'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Root(),
      );
}

/// Shows the onboarding once, then the app.
class Root extends StatefulWidget {
  const Root({super.key});

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  @override
  Widget build(BuildContext context) {
    if (!Prefs.instance.onboarded) {
      return OnboardingScreen(onDone: () async {
        await Prefs.instance.setOnboarded();
        Push.instance.enable(); // iOS asks for permission once
        if (mounted) setState(() {});
      });
    }
    return const Shell();
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  int _unread = 0;
  bool _openAlerts = false;
  int _watchRefresh = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Api.instance.registerDevice().ignore();
    _checkAlerts();
    Push.instance.onOpen = _openFromPush;
    Push.instance.start().then((data) {
      if (data != null) _openFromPush(data);
    });
    // Until push notifications are set up, check for new alerts while the app is open.
    _poll = Timer.periodic(const Duration(minutes: 5), (_) => _checkAlerts());
    if (Push.screenshots) WidgetsBinding.instance.addPostFrameCallback((_) => _screenshotScene());
  }

  /// App Store screenshot builds (--dart-define=SCREENSHOTS=true) open the scene named by the
  /// "shot" preference, set from the CI script with `simctl spawn ... defaults write`.
  Future<void> _screenshotScene() async {
    final shot = Prefs.instance.shot;
    if (shot == null || shot == 'home') return;
    try {
      try {
        await Api.instance.registerDevice();
      } catch (_) {}
      var list = await Api.instance.products(store: 'zara');
      if (list.isEmpty) list = await Api.instance.products();
      final p = list.firstWhere((p) => p.imageUrl != null && p.imageUrl!.isNotEmpty, orElse: () => list.first);
      if (!mounted) return;
      if (shot == 'product') {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProductScreen(productId: p.id)));
      } else if (shot == 'compare') {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => CompareScreen(productId: p.id)));
      } else if (shot == 'watch') {
        for (final x in list.take(3)) {
          try {
            await Api.instance.watch(x.id);
          } catch (_) {}
        }
        if (mounted) setState(() { _tab = 2; _watchRefresh++; });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAlerts();
  }

  void _openFromPush(Map<String, String> data) {
    final id = int.tryParse(data['product_id'] ?? '');
    if (!mounted) return;
    if (id != null) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProductScreen(productId: id)));
    } else {
      setState(() {
        _tab = 2;
        _openAlerts = true;
        _watchRefresh++;
      });
    }
    _checkAlerts();
  }

  Future<void> _checkAlerts() async {
    try {
      final alerts = await Api.instance.alerts();
      if (mounted) setState(() => _unread = alerts.where((a) => !a.read).length);
    } catch (_) {
      // offline: try again later
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(
            unreadAlerts: _unread,
            onOpenAlerts: () => setState(() {
              _tab = 2;
              _openAlerts = true;
              _watchRefresh++;
            }),
          ),
          const CompareHub(),
          WatchlistScreen(
            refreshToken: _watchRefresh,
            startOnAlerts: _openAlerts,
            onAlertsSeen: () => setState(() {
              _unread = 0;
              _openAlerts = false;
            }),
          ),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() {
          _tab = i;
          _openAlerts = false;
          if (i == 2) _watchRefresh++;
        }),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Kreu'),
          const NavigationDestination(icon: Icon(Icons.compare_arrows), label: 'Krahaso'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _unread > 0,
              label: Text('$_unread'),
              child: const Icon(Icons.visibility_outlined),
            ),
            selectedIcon: const Icon(Icons.visibility),
            label: 'Monitoro',
          ),
          const NavigationDestination(
              icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profili'),
        ],
      ),
    );
  }
}
