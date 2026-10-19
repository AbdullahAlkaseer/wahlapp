
import 'package:flutter/material.dart';

class AppTheme {
  // ==========================================
  // WAHLAPP – DARK PREMIUM
  // ==========================================

  static const Color navy = Color(0xFF080F20);
  static const Color primary = Color(0xFF1677FF);
  static const Color background = Color(0xFF080F20);
  static const Color surface = Color(0xFF17243B);
  static const Color text = Color(0xFFF8FAFC);
  static const Color muted = Color(0xFFABBAD0);
  static const Color border = Color(0xFF34445E);
  static const Color success = Color(0xFF34D399);

  static const Color surfaceLight = Color(0xFF24334E);
  static const Color accent = Color(0xFF60A5FA);
  static const Color error = Color(0xFFF87171);

  static ThemeData get light => dark;

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: primary,
      onPrimary: Colors.white,
      surface: surface,
      onSurface: text,
      error: error,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,

      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: background,
      cardColor: surface,
      dividerColor: border,

      fontFamily: 'Roboto',

      // ==========================================
      // APP BAR
      // ==========================================

      appBarTheme: const AppBarTheme(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
        iconTheme: IconThemeData(
          color: Colors.white,
        ),
      ),

      // ==========================================
      // KARTEN
      // ==========================================

      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(
            color: border,
            width: 1,
          ),
        ),
      ),

      // ==========================================
      // EINGABEFELDER
      // ==========================================

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceLight,

        hintStyle: const TextStyle(
          color: muted,
        ),

        labelStyle: const TextStyle(
          color: muted,
        ),

        prefixIconColor: muted,
        suffixIconColor: muted,

        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 17,
        ),

        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: border,
          ),
        ),

        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: border,
          ),
        ),

        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: primary,
            width: 2,
          ),
        ),

        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: error,
          ),
        ),
      ),

      // ==========================================
      // BUTTONS
      // ==========================================

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: surfaceLight,
          disabledForegroundColor: muted,
          elevation: 0,

          minimumSize: const Size(0, 52),

          padding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 14,
          ),

          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),

          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size(0, 52),
          side: const BorderSide(
            color: border,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),

      // ==========================================
      // SCHRIFTEN
      // ==========================================

      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          color: text,
          fontSize: 36,
          fontWeight: FontWeight.w800,
        ),

        headlineMedium: TextStyle(
          color: text,
          fontSize: 28,
          fontWeight: FontWeight.bold,
        ),

        titleLarge: TextStyle(
          color: text,
          fontSize: 21,
          fontWeight: FontWeight.w700,
        ),

        titleMedium: TextStyle(
          color: text,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),

        bodyLarge: TextStyle(
          color: text,
          fontSize: 16,
        ),

        bodyMedium: TextStyle(
          color: text,
          fontSize: 15,
        ),

        bodySmall: TextStyle(
          color: muted,
          fontSize: 13,
        ),
      ),

      // ==========================================
      // CHECKBOXEN UND AUSWAHL
      // ==========================================

      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary;
          }
          return surfaceLight;
        }),
        checkColor: WidgetStateProperty.all(
          Colors.white,
        ),
        side: const BorderSide(
          color: muted,
          width: 1.5,
        ),
      ),

      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return accent;
          }
          return muted;
        }),
      ),

      // ==========================================
      // MELDUNGEN
      // ==========================================

      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceLight,
        contentTextStyle: const TextStyle(
          color: text,
          fontSize: 14,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),

      // ==========================================
      // DIALOGE
      // ==========================================

      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(
            color: border,
          ),
        ),
      ),
    );
  }
}
