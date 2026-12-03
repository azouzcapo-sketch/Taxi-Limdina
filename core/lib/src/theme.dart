import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'i18n.dart';

class TC {
  static const black = Color(0xFF111214);
  static const black2 = Color(0xFF22242A);
  static const yellow = Color(0xFFFFC400);
  static const yellowSoft = Color(0xFFFFF3C4);
  static const yellowDark = Color(0xFF7A5C00);
  static const ground = Color(0xFFF6F6F6);
  /// Gris clair des champs et des cartes de service (style Uber).
  static const chip = Color(0xFFEEEEEE);
  static const line = Color(0xFFE2E2E2);
  static const text = Color(0xFF16171A);
  static const muted = Color(0xFF5C5E66);
  static const onDarkMuted = Color(0xFFB5B7BF);
  static const green = Color(0xFF0F7A55);
  static const greenSoft = Color(0xFFDDF3EA);
  static const red = Color(0xFFB3261E);
  static const redSoft = Color(0xFFFBE2DF);
  static const blueSoft = Color(0xFFE3ECF8);
  static const blue = Color(0xFF1F4E8C);
}

ThemeData taxiTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: TC.yellow,
      primary: TC.black,
      secondary: TC.yellow,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: TC.ground,
  );
  final text = GoogleFonts.cairoTextTheme(base.textTheme)
      .apply(bodyColor: TC.text, displayColor: TC.text);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return base.copyWith(
    textTheme: text.copyWith(
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: TC.black,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      shape: const Border(bottom: BorderSide(color: TC.line)),
      titleTextStyle:
          GoogleFonts.cairo(fontSize: 19, fontWeight: FontWeight.w800, color: TC.black),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: const DialogThemeData(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating, backgroundColor: TC.black),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        backgroundColor: TC.black,
        foregroundColor: Colors.white,
        disabledBackgroundColor: TC.chip,
        shape: shape,
        textStyle: GoogleFonts.cairo(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 50),
        shape: shape,
        foregroundColor: TC.black,
        side: const BorderSide(color: TC.line),
        textStyle: GoogleFonts.cairo(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: TC.chip,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: TC.black, width: 2)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: TC.chip,
      labelTextStyle: WidgetStatePropertyAll(
          GoogleFonts.cairo(fontSize: 12, fontWeight: FontWeight.w600)),
    ),
  );
}

/// 4.5 → « 4,500 د.ت »
String money(double v) => tr('${v.toStringAsFixed(3).replaceAll('.', ',')} د.ت', '${v.toStringAsFixed(3).replaceAll('.', ',')} DT');
