import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class K {
  static const bg = Color(0xFFF6F6F3);
  static const ink = Color(0xFF111214);
  static const muted = Color(0xFF5B5F66);
  static const line = Color(0xFFE4E4DF);
  static const card = Colors.white;
  static const blue = Color(0xFF1F3DFF);
  static const blueSoft = Color(0xFFE3E8FF);
  static const green = Color(0xFF0A6B42);
  static const greenSoft = Color(0xFFDDF2E6);
  static const orange = Color(0xFFA83800);
  static const orangeSoft = Color(0xFFFDE6D6);
  static const chip = Color(0xFFEAEAE4);
}

String eur(double v) => '€${v.toStringAsFixed(2)}';

TextStyle display(double size, {Color color = K.ink, FontWeight w = FontWeight.w700}) =>
    GoogleFonts.spaceGrotesk(fontSize: size, fontWeight: w, color: color, height: 1.2);

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: K.blue, surface: K.bg, primary: K.blue),
    scaffoldBackgroundColor: K.bg,
  );
  return base.copyWith(
    textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: K.ink, displayColor: K.ink),
    appBarTheme: const AppBarTheme(backgroundColor: K.bg, elevation: 0, scrolledUnderElevation: 0),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: K.blueSoft,
      labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
    ),
  );
}
