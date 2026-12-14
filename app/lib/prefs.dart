import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local-only user preferences (no account needed).
class Prefs extends ChangeNotifier {
  Prefs._();
  static final Prefs instance = Prefs._();

  late SharedPreferences _p;

  bool onboarded = false;
  List<String> favoriteStores = [];
  String? mySize;

  /// Screenshot scene (only read by SCREENSHOTS builds).
  String? shot;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    onboarded = _p.getBool('onboarded') ?? false;
    favoriteStores = _p.getStringList('favorite_stores') ?? [];
    mySize = _p.getString('my_size');
    shot = _p.getString('shot');
    // Screenshot builds: the CI script passes the scene with SIMCTL_CHILD_KURSIM_SHOT.
    if (const bool.fromEnvironment('SCREENSHOTS')) {
      final env = Platform.environment;
      shot = env['KURSIM_SHOT'] ?? shot;
      if (env['KURSIM_ONBOARDED'] != null) onboarded = env['KURSIM_ONBOARDED'] == 'true';
    }
  }

  Future<void> setOnboarded() async {
    onboarded = true;
    await _p.setBool('onboarded', true);
    notifyListeners();
  }

  Future<void> toggleStore(String slug) async {
    favoriteStores = favoriteStores.contains(slug)
        ? (favoriteStores.toList()..remove(slug))
        : [...favoriteStores, slug];
    await _p.setStringList('favorite_stores', favoriteStores);
    notifyListeners();
  }

  Future<void> setSize(String? size) async {
    mySize = size;
    if (size == null) {
      await _p.remove('my_size');
    } else {
      await _p.setString('my_size', size);
    }
    notifyListeners();
  }
}
