import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class C {
  static const blue = Color(0xFF2457F5);
  static const blueHi = Color(0xFF6C8FFF);
  static const page = Color(0xFF0A0A0B);
  static const card = Color(0xFF151517);
  static const card2 = Color(0xFF1F1F23);
  static const line = Color(0xFF2A2A2F);
  static const mute = Color(0xFF9A9AA3);
  static const ink = Color(0xFF111113);
  static const red = Color(0xFFD92D20);
  static const navOn = Color(0xFF313137);
}

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  OutlineInputBorder b(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide(color: c));
  return base.copyWith(
    scaffoldBackgroundColor: C.page,
    colorScheme: base.colorScheme.copyWith(primary: C.blue, surface: C.card),
    textTheme: GoogleFonts.dmSansTextTheme(base.textTheme).apply(bodyColor: Colors.white, displayColor: Colors.white),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.card,
      hintStyle: const TextStyle(color: Color(0xFF8A8A93)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      border: b(C.line),
      enabledBorder: b(C.line),
      focusedBorder: b(C.blueHi),
    ),
  );
}
