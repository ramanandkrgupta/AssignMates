import 'package:flutter/material.dart';

const brandColor = Color(0xFFFFAF00);

/// Light look for forms, whatever theme the phone uses.
final formTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(seedColor: brandColor, primary: const Color(0xFF8A5A00), onPrimary: Colors.white),
  scaffoldBackgroundColor: Colors.white,
  appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white, foregroundColor: Colors.black, elevation: 0, centerTitle: true),
  inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), errorMaxLines: 3, helperMaxLines: 3),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: brandColor,
      foregroundColor: Colors.black,
      minimumSize: const Size.fromHeight(52),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  ),
);
