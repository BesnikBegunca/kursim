import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'screens/compare_screen.dart';
import 'screens/home_screen.dart';
import 'screens/watchlist_screen.dart';
import 'theme.dart';

void main() => runApp(const KursimApp());

class KursimApp extends StatelessWidget {
  const KursimApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Kursim',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const Shell(),
      );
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
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Api.instance.registerDevice().ignore();
    _checkAlerts();
    // Without push set up, poll for new alerts while the app is open.
    _poll = Timer.periodic(const Duration(minutes: 5), (_) => _checkAlerts());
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

  Future<void> _checkAlerts() async {
    try {
      final alerts = await Api.instance.alerts();
      if (mounted) setState(() => _unread = alerts.where((a) => !a.read).length);
    } catch (_) {/* offline: ignore */}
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
            }),
          ),
          const CompareHub(),
          WatchlistScreen(
            startOnAlerts: _openAlerts,
            onAlertsSeen: () => setState(() {
              _unread = 0;
              _openAlerts = false;
            }),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() {
          _tab = i;
          _openAlerts = false;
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
        ],
      ),
    );
  }
}
