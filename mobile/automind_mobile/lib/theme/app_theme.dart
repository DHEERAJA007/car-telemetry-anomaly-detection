import 'package:flutter/material.dart';

/// Design tokens for the dark theme; the colours match the web pages.
class AppColors {
  AppColors._();

  // Surfaces
  static const Color surface = Color(0xFF121315);
  static const Color surfaceContainerLowest = Color(0xFF0D0E10);
  static const Color surfaceContainerLow = Color(0xFF1B1C1E);
  static const Color surfaceContainer = Color(0xFF1F2022);
  static const Color surfaceContainerHigh = Color(0xFF292A2C);
  static const Color surfaceContainerHighest = Color(0xFF343537);
  static const Color surfaceBright = Color(0xFF38393B);

  // Text
  static const Color onSurface = Color(0xFFE3E2E4);
  static const Color onSurfaceVariant = Color(0xFFE8BCB5);

  // Primary red
  static const Color primaryContainer = Color(0xFFD40000);
  static const Color onPrimaryContainer = Color(0xFFFFE3DE);
  static const Color primary = Color(0xFFFFB4A8);
  static const Color error = Color(0xFFFFB4AB);
  static const Color errorContainer = Color(0xFF93000A);
  static const Color onErrorContainer = Color(0xFFFFDAD6);

  // Gold accent
  static const Color secondary = Color(0xFFE9C178);
  static const Color secondaryContainer = Color(0xFF5D4202);
  static const Color onSecondaryContainer = Color(0xFFD6B068);
  static const Color secondaryFixedDim = Color(0xFFE9C178);

  // Success green
  static const Color tertiary = Color(0xFF5BDE9E);
  static const Color tertiaryContainer = Color(0xFF00784D);
  static const Color tertiaryFixedDim = Color(0xFF5BDE9E);

  static const Color outline = Color(0xFFAF8781);
  static const Color outlineVariant = Color(0xFF33353A);
}

/// Spacing scale.
class AppSpacing {
  AppSpacing._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double margin = 16;
  static const double lg = 20;
  static const double xl = 28;
}

/// Corner radii.
class AppRadius {
  AppRadius._();
  static const double base = 2;
  static const double lg = 4;
  static const double xl = 8;
  static const double full = 12;
}

/// Font families; Flutter falls back to the platform font when one isn't bundled.
class AppFonts {
  AppFonts._();
  static const String headline = 'SpaceGrotesk';
  static const String body = 'Inter';
  static const String mono = 'JetBrainsMono';
}

class AppTheme {
  AppTheme._();

  static ThemeData get dark {
    const colorScheme = ColorScheme.dark(
      surface: AppColors.surface,
      onSurface: AppColors.onSurface,
      primary: AppColors.primaryContainer,
      onPrimary: AppColors.onPrimaryContainer,
      primaryContainer: AppColors.primaryContainer,
      onPrimaryContainer: AppColors.onPrimaryContainer,
      secondary: AppColors.secondary,
      onSecondary: AppColors.surface,
      secondaryContainer: AppColors.secondaryContainer,
      onSecondaryContainer: AppColors.onSecondaryContainer,
      tertiary: AppColors.tertiary,
      tertiaryContainer: AppColors.tertiaryContainer,
      error: AppColors.error,
      errorContainer: AppColors.errorContainer,
      onErrorContainer: AppColors.onErrorContainer,
      outline: AppColors.outline,
      outlineVariant: AppColors.outlineVariant,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.surface,
      fontFamily: AppFonts.body,
      splashFactory: InkRipple.splashFactory,
    );

    return base.copyWith(
      textTheme: _textTheme(base.textTheme),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.full),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.outlineVariant,
        thickness: 1,
      ),
    );
  }

  static TextTheme _textTheme(TextTheme t) {
    return t.copyWith(
      // headline-md 20/26 600 — screen titles
      titleLarge: const TextStyle(
        fontFamily: AppFonts.headline,
        fontSize: 20,
        height: 26 / 20,
        fontWeight: FontWeight.w600,
        color: AppColors.onSurface,
      ),
      // title-sm 16/22 600 — card titles
      titleMedium: const TextStyle(
        fontFamily: AppFonts.headline,
        fontSize: 16,
        height: 22 / 16,
        fontWeight: FontWeight.w600,
        color: AppColors.onSurface,
      ),
      // body-md 14/20 400
      bodyMedium: const TextStyle(
        fontFamily: AppFonts.body,
        fontSize: 14,
        height: 20 / 14,
        color: AppColors.onSurface,
      ),
      // body-sm 12/16 400
      bodySmall: const TextStyle(
        fontFamily: AppFonts.body,
        fontSize: 12,
        height: 16 / 12,
        color: AppColors.onSurfaceVariant,
      ),
      // label-md 12/16 500 mono
      labelMedium: const TextStyle(
        fontFamily: AppFonts.mono,
        fontSize: 12,
        height: 16 / 12,
        letterSpacing: 0.5,
        fontWeight: FontWeight.w500,
        color: AppColors.onSurface,
      ),
      // label-xs 10/12 600 mono
      labelSmall: const TextStyle(
        fontFamily: AppFonts.mono,
        fontSize: 10,
        height: 12 / 10,
        letterSpacing: 1.0,
        fontWeight: FontWeight.w600,
        color: AppColors.onSurfaceVariant,
      ),
    );
  }
}

/// Text styles that don't map onto Material's TextTheme slots (telemetry values).
class AppTextStyles {
  AppTextStyles._();

  // telemetry-display 32/36 700
  static const TextStyle telemetryDisplay = TextStyle(
    fontFamily: AppFonts.mono,
    fontSize: 32,
    height: 36 / 32,
    letterSpacing: -1,
    fontWeight: FontWeight.w700,
    color: AppColors.onSurface,
  );

  // headline-lg 24/30 600 (used where display is a touch smaller)
  static const TextStyle headlineLg = TextStyle(
    fontFamily: AppFonts.headline,
    fontSize: 24,
    height: 30 / 24,
    fontWeight: FontWeight.w600,
    color: AppColors.onSurface,
  );

  // telemetry-value 18/22 600
  static const TextStyle telemetryValue = TextStyle(
    fontFamily: AppFonts.mono,
    fontSize: 18,
    height: 22 / 18,
    fontWeight: FontWeight.w600,
    color: AppColors.onSurface,
  );

  // telemetry-unit 11/14 500
  static const TextStyle telemetryUnit = TextStyle(
    fontFamily: AppFonts.mono,
    fontSize: 11,
    height: 14 / 11,
    letterSpacing: 0.9,
    fontWeight: FontWeight.w500,
    color: AppColors.onSurfaceVariant,
  );
}
