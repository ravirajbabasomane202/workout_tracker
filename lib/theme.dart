import 'package:flutter/material.dart';

// Old names are kept so existing screens pick up the dark palette.
const lime = Color(0xFFB6F11F), green = Color(0xFF3FD267), blue = lime;
const bg = Color(0xFF0A0D0A), surface = Color(0xFF161A16), pale = Color(0xFF1F241F);
const navy = pale, line = pale, ink = Colors.white, muted = Color(0xFF8C948C);
const red = Color(0xFFF0442E), orange = Color(0xFFFF9F2E);
const accent = LinearGradient(colors: [green, lime]);

final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(22));
const _pill = StadiumBorder();

final appTheme = ThemeData(
  useMaterial3: true,
  fontFamily: 'DMSans',
  colorScheme: ColorScheme.fromSeed(seedColor: lime, brightness: Brightness.dark, primary: lime, onPrimary: Colors.black, surface: surface, onSurface: ink, error: red),
  scaffoldBackgroundColor: bg,
  appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, surfaceTintColor: Colors.transparent, titleTextStyle: TextStyle(fontFamily: 'DMSans', fontSize: 24, fontWeight: FontWeight.w800, color: ink)),
  filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 52), shape: _pill, foregroundColor: Colors.black)),
  outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52), shape: _pill, backgroundColor: pale, side: BorderSide.none)),
  textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(64, 48))),
  chipTheme: const ChipThemeData(backgroundColor: pale, selectedColor: Color(0xFF2E4A17), shape: _pill, side: BorderSide.none),
  inputDecorationTheme: InputDecorationTheme(isDense: true, filled: true, fillColor: pale, border: OutlineInputBorder(borderSide: BorderSide.none, borderRadius: BorderRadius.circular(16))),
  snackBarTheme: const SnackBarThemeData(contentTextStyle: TextStyle(color: ink)),
  expansionTileTheme: const ExpansionTileThemeData(shape: Border(), collapsedShape: Border()),
  progressIndicatorTheme: const ProgressIndicatorThemeData(color: lime, linearTrackColor: pale, circularTrackColor: pale),
);

Widget glow(Widget child) => DecoratedBox(
      decoration: const BoxDecoration(color: bg, gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.center, colors: [Color(0xFF1E3A1A), bg])),
      child: child,
    );

Widget panel(Widget child, {Color color = surface}) => Card(color: color, elevation: 0, shape: shape, clipBehavior: Clip.antiAlias, margin: const EdgeInsets.symmetric(vertical: 6), child: child);

Widget stat(IconData icon, String value, String label) => panel(Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: lime),
      Text(value, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
      Text(label, style: const TextStyle(color: muted)),
    ])));
