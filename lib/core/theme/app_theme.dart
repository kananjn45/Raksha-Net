import 'package:flutter/material.dart';

class AppTheme {
  // -------------------------------------------------------------
  // Signature Pink & Violet Color Grading System
  // -------------------------------------------------------------

  // Vibrant Neon Pink & Rose Accents
  static const Color pink900 = Color(0xFF831843);
  static const Color pink800 = Color(0xFF9D174D);
  static const Color pink700 = Color(0xFFBE185D);
  static const Color pink600 = Color(0xFFDB2777);
  static const Color pink500 = Color(0xFFEC4899);
  static const Color pink400 = Color(0xFFF472B6);
  static const Color pink200 = Color(0xFFFBCFE8);
  static const Color pink100 = Color(0xFFFCE7F3);
  static const Color pink50 = Color(0xFFFDF2F8);

  // Intense Emergency Rose
  static const Color rose600 = Color(0xFFE11D48);
  static const Color rose500 = Color(0xFFF43F5E);
  static const Color rose200 = Color(0xFFFECDD3);
  static const Color rose100 = Color(0xFFFFE4E6);
  static const Color rose50 = Color(0xFFFFF1F2);

  // Royal Electric Violet & Amethyst
  static const Color violet900 = Color(0xFF2E1065);
  static const Color violet800 = Color(0xFF4C1D95);
  static const Color violet700 = Color(0xFF6D28D9);
  static const Color violet600 = Color(0xFF7C3AED);
  static const Color violet500 = Color(0xFF8B5CF6);
  static const Color violet400 = Color(0xFFA78BFA);
  static const Color violet300 = Color(0xFFC4B5FD);
  static const Color violet200 = Color(0xFFDDD6FE);
  static const Color violet100 = Color(0xFFEDE9FE);
  static const Color violet50 = Color(0xFFF5F3FF);

  // Safe Mesh Emerald Accents
  static const Color meshGreen900 = Color(0xFF064E3B);
  static const Color meshGreen800 = Color(0xFF065F46);
  static const Color meshGreen700 = Color(0xFF047857);
  static const Color meshGreen600 = Color(0xFF059669);
  static const Color meshGreen500 = Color(0xFF10B981);
  static const Color meshGreen200 = Color(0xFFA7F3D0);
  static const Color meshGreen100 = Color(0xFFD1FAE5);
  static const Color meshGreen50 = Color(0xFFECFDF5);

  // Warning Amber
  static const Color warningAmber = Color(0xFFD97706);
  static const Color warningAmberTint = Color(0xFFFFFBEB);
  static const Color warningAmberBorder = Color(0xFFFDE68A);

  // Premium Architectural Slate Neutrals (Crisp, Subtle, Anti-Slop)
  static const Color slate900 = Color(0xFF0F172A);
  static const Color slate800 = Color(0xFF1E293B);
  static const Color slate700 = Color(0xFF334155);
  static const Color slate600 = Color(0xFF475569);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate300 = Color(0xFFCBD5E1);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate100 = Color(0xFFF8FAFC);
  static const Color slate50 = Color(0xFFFFFFFF);

  // Backward compatibility mappings with refined grades
  static const Color crimson900 = Color(0xFF7F1D1D);
  static const Color crimson800 = Color(0xFF991B1B);
  static const Color crimson700 = Color(0xFFB91C1C);
  static const Color crimson600 = Color(0xFFDC2626);
  static const Color crimson500 = Color(0xFFEF4444);
  static const Color crimson100 = Color(0xFFFEE2E2);
  static const Color crimson50 = Color(0xFFFEF2F2);

  static const Color tacticalIndigo = Color(0xFF4F46E5);
  static const Color tacticalIndigoLight = Color(0xFF6366F1);
  static const Color tacticalIndigoTint = Color(0xFFEEF2FF);
  static const Color tacticalIndigoBorder = Color(0xFFC7D2FE);

  static const Color primaryPink = pink500;
  static const Color primaryViolet = violet600;
  static const Color primaryRed = crimson600;
  static const Color darkRed = crimson700;
  static const Color safeGreen = meshGreen600;
  static const Color meshIndigo = Color(0xFF4F46E5);

  // Berry Pink to Crimson Red Palette (From Meenu Push)
  static const Color primaryBerry = Color(0xFFB80046);
  static const Color darkBerry = Color(0xFF880E4F);
  static const Color vividPink = Color(0xFFE91E63);
  static const Color softRose = Color(0xFFF06292);
  static const Color blushPink = Color(0xFFF8BBD0);
  static const Color lightBlush = Color(0xFFFCE4EC);
  static const Color ultraLightBlush = Color(0xFFFFF0F5);

  // Background and Surface
  static const Color bgWhite = Color(0xFFFFFFFF);
  static const Color bgLight = Color(0xFFFAFAFB);
  static const Color cardBg = Color(0xFFFFFFFF);

  // Text & Accents
  static const Color textDark = Color(0xFF1E293B);
  static const Color textMuted = Color(0xFF64748B);
  static const Color borderSubtle = Color(0xFFE2E8F0);
  static const Color policeBlue = Color(0xFF1E40AF);
  static const Color accentPink = lightBlush;
  static const Color textPrimary = textDark;
  static const Color backgroundLight = bgLight;
  static const Color borderLight = borderSubtle;
  static const Color womenPurple = Color(0xFF9333EA);
  static const Color cardDark = Color(0xFFFFFFFF);
  static const Color cardDarkElevated = Color(0xFFF8FAFC);
  static const Color surfaceDark = Color(0xFFFFFFFF);

  // Subtle Premium Elevation Box Shadows
  static const List<BoxShadow> subtleElevation = [
    BoxShadow(
      color: Color(0x0A0F172A),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> cardElevation = [
    BoxShadow(
      color: Color(0x0A0F172A),
      blurRadius: 12,
      offset: Offset(0, 3),
    ),
  ];

  // Signature Authoritative Crimson SOS Gradient (Subtle & Tactile)
  static const LinearGradient sosGradient = LinearGradient(
    colors: [
      Color(0xFFEF4444), // Bright Carmine
      Color(0xFFDC2626), // Deep Crimson
      Color(0xFFB91C1C), // Rich Burgundy
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient violetPinkGradient = LinearGradient(
    colors: [
      Color(0xFF7C3AED), // Violet
      Color(0xFFEC4899), // Pink
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient violetHeaderGradient = LinearGradient(
    colors: [
      Color(0xFF2E1065), // Midnight Plum
      Color(0xFF4C1D95), // Deep Violet
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient softPillGradient = LinearGradient(
    colors: [
      Color(0xFFFDF2F8), // Soft Pink Tint
      Color(0xFFF5F3FF), // Soft Violet Tint
    ],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static ThemeData get lightTheme {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: violet600,
        primary: violet600,
        secondary: pink500,
        tertiary: rose500,
        surface: Colors.white,
      ),
      useMaterial3: true,
      scaffoldBackgroundColor: slate100,
      fontFamily: 'Inter',
      appBarTheme: const AppBarTheme(
        backgroundColor: violet900,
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
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: slate200, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        elevation: 3,
        indicatorColor: violet100,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: violet700,
            );
          }
          return const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: slate500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: violet700, size: 24);
          }
          return const IconThemeData(color: slate500, size: 22);
        }),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
