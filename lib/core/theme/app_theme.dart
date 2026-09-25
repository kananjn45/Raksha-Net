import 'package:flutter/material.dart';

class AppTheme {
  // Stitch MCP Crisis Mesh Color Palette
  static const Color crimson900 = Color(0xFF7F1D1D);
  static const Color crimson800 = Color(0xFF991B1B);
  static const Color crimson700 = Color(0xFFB91C1C);
  static const Color crimson600 = Color(0xFFDC2626);
  static const Color crimson500 = Color(0xFFEF4444);
  static const Color crimson100 = Color(0xFFFEE2E2);
  static const Color crimson50 = Color(0xFFFEF2F2);

  static const Color meshGreen900 = Color(0xFF14532D);
  static const Color meshGreen800 = Color(0xFF166534);
  static const Color meshGreen700 = Color(0xFF15803D);
  static const Color meshGreen600 = Color(0xFF16A34A);
  static const Color meshGreen500 = Color(0xFF22C55E);
  static const Color meshGreen100 = Color(0xFFDCFCE7);
  static const Color meshGreen50 = Color(0xFFF0FDF4);

  static const Color tacticalIndigo = Color(0xFF303F9F);
  static const Color tacticalIndigoLight = Color(0xFF4755B6);
  static const Color tacticalIndigoTint = Color(0xFFEEF2FF);
  static const Color tacticalIndigoBorder = Color(0xFFC7D2FE);

  static const Color warningAmber = Color(0xFFD97706);
  static const Color warningAmberTint = Color(0xFFFFFBEB);
  static const Color warningAmberBorder = Color(0xFFFDE68A);

  static const Color slate900 = Color(0xFF0F172A);
  static const Color slate800 = Color(0xFF1E293B);
  static const Color slate700 = Color(0xFF334155);
  static const Color slate600 = Color(0xFF475569);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate300 = Color(0xFFCBD5E1);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate50 = Color(0xFFF8FAFC);

  // Backward compatibility aliases
  static const Color primaryRed = crimson600;
  static const Color darkRed = crimson700;
  static const Color safeGreen = meshGreen600;
  static const Color meshIndigo = tacticalIndigo;

  static ThemeData get lightTheme {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: crimson600,
        primary: crimson600,
        secondary: tacticalIndigo,
        surface: slate50,
      ),
      useMaterial3: true,
      scaffoldBackgroundColor: slate100,
      fontFamily: 'Inter',
      appBarTheme: const AppBarTheme(
        backgroundColor: crimson700,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: slate200, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

