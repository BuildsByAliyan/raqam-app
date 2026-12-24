import 'package:flutter/material.dart';

abstract final class AppColors {
  static const purple = Color(0xFF7C3AED);
  static const night = Color(0xFF0C1010);
  static const soft = Color(0xFF141414);
  static const tile = Color(0xFF222222);
  static const line = Color(0xFF474743);
  static const mute = Color(0xFF8D8D87);
  static const tint = Color(0xFFEDE5FF);
}

const headingStyle = TextStyle(
  fontFamily: 'Outfit',
  fontWeight: FontWeight.w700,
  color: Colors.white,
);

ThemeData buildTheme() {
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Figtree',
    scaffoldBackgroundColor: AppColors.night,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.purple,
      onPrimary: Colors.white,
      secondary: AppColors.purple,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.purple,
      onSecondaryContainer: Colors.white,
      surface: AppColors.night,
      onSurface: Colors.white,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.night,
      scrolledUnderElevation: 0,
      titleTextStyle: headingStyle.copyWith(fontSize: 22),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: AppColors.soft,
      indicatorColor: AppColors.purple,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.tile,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide.none,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        textStyle: const TextStyle(
          fontFamily: 'Figtree',
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
