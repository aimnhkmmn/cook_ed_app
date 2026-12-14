// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

class AppTheme {
  // ---------------------------------------------------------------------------
  // Spice Market palette
  // ---------------------------------------------------------------------------
  static const Color paprika = Color(0xFFC4521E);      // main brand colour
  static const Color paprikaDark = Color(0xFF8F3A12);
  static const Color turmeric = Color(0xFFE8A317);     // warm golden yellow
  static const Color saffron = Color(0xFFD97B29);      // orange accent
  static const Color cardamom = Color(0xFF86A844);     // green (stock OK)
  static const Color chili = Color(0xFFE04A3A);        // red (missing / errors)

  // ---------------------------------------------------------------------------
  // Dark mode palette: Sun-Drenched Earth (high contrast)
  // ---------------------------------------------------------------------------
  static const Color sand = Color(0xFFFFF4E0);        // bright warm cream (text)
  static const Color sandMuted = Color(0xFFD9BF9A);   // secondary text / hints
  static const Color sunGold = Color(0xFFF5BC4F);     // glowing golden primary
  static const Color terracotta = Color(0xFFEB7B4D);  // bright fired-clay accent
  static const Color clay = Color(0xFF7D3618);        // deep clay (containers)
  static const Color umber = Color(0xFF2C1B11);       // card surface
  static const Color umberRaised = Color(0xFF3B2618); // raised: inputs, chips, sheets

  // Dark mode surfaces
  static const Color darkBackground = Color(0xFF140C07); // near-black earth (scaffold)
  static const Color darkSurface = umber;                // cards
  static const Color darkBorder = Color(0xFF65452D);     // sun-baked soil outline
  static const Color darkText = sand;
  static const Color darkError = Color(0xFFFF7A66);      // bright, readable on dark

  // Light mode surfaces: cream / turmeric-tinted paper
  static const Color lightBackground = Color(0xFFFBF3E6);
  static const Color lightSurface = Color(0xFFFFFAF2);
  static const Color lightBorder = Color(0xFFEAD7BE);
  static const Color lightText = Color(0xFF3B2418);    // dark cinnamon brown

  // Legacy names: the screens still use these, so they now point at the
  // spice palette. (primaryGreen is now paprika, not green.)
  static const Color primaryGreen = paprika;
  static const Color primaryDarkGreen = paprikaDark;
  static const Color accentAmber = turmeric;
  static const Color accentOrange = saffron;

  // Status Colors for Portion & Stock Checking
  static const Color statusAdequate = cardamom;    // Checkmark ✓
  static const Color statusInsufficient = turmeric; // Exclamation !
  static const Color statusMissing = chili;         // Cross ×

  // Dark Theme
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: sunGold,
        onPrimary: darkBackground,
        primaryContainer: clay,
        onPrimaryContainer: sand,
        secondary: terracotta,
        onSecondary: darkBackground,
        secondaryContainer: clay,
        onSecondaryContainer: sand,
        tertiary: cardamom,
        onTertiary: darkBackground,
        surface: darkSurface,
        onSurface: darkText,
        onSurfaceVariant: sandMuted,
        surfaceContainerHighest: umberRaised,
        outline: darkBorder,
        outlineVariant: darkBorder,
        error: darkError,
        onError: darkBackground,
      ),
      scaffoldBackgroundColor: darkBackground,
      textTheme: ThemeData.dark().textTheme.apply(
            bodyColor: darkText,
            displayColor: darkText,
          ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: darkBorder, width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: darkBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: sunGold),
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: darkText,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: darkSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: sunGold,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? darkBackground
                : sandMuted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.bold
                : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? sunGold : sandMuted,
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: sunGold,
        foregroundColor: darkBackground,
        elevation: 4,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: sunGold,
          foregroundColor: darkBackground,
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: terracotta,
          foregroundColor: darkBackground,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: sunGold,
          side: const BorderSide(color: sunGold, width: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: sunGold),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: umberRaised,
        selectedColor: sunGold,
        labelStyle: const TextStyle(color: sand),
        secondaryLabelStyle: const TextStyle(color: darkBackground),
        checkmarkColor: darkBackground,
        side: const BorderSide(color: darkBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: umberRaised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: darkBorder),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: umberRaised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: sand,
        contentTextStyle: const TextStyle(color: darkBackground),
        actionTextColor: clay,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: sunGold,
        linearTrackColor: umberRaised,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? darkBackground
              : sandMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? sunGold
              : umberRaised,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: sunGold,
        textColor: darkText,
      ),
      dividerColor: darkBorder,
      iconTheme: const IconThemeData(color: sunGold),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: umberRaised,
        labelStyle: const TextStyle(color: sandMuted),
        floatingLabelStyle: const TextStyle(color: sunGold),
        hintStyle: const TextStyle(color: sandMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: sunGold, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkError),
        ),
      ),
    );
  }

  // Light Theme
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: paprika,
        brightness: Brightness.light,
        primary: primaryGreen,
        secondary: accentAmber,
        surface: lightSurface,
        onSurface: lightText,
        tertiary: cardamom,
        error: chili,
      ),
      scaffoldBackgroundColor: lightBackground,
      cardTheme: CardThemeData(
        color: lightSurface,
        elevation: 1,
        shadowColor: Colors.black.withValues(alpha: 0.04),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: lightBorder, width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: lightBackground,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: lightText,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryGreen,
          foregroundColor: Colors.white,
          elevation: 1,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: lightSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primaryGreen, width: 2),
        ),
      ),
    );
  }
}