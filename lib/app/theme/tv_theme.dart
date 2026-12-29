import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Editorial Cinema matte neutral palette and typography.
abstract final class TvColors {
  static const Color background = Color(0xFF0B0B0C);
  static const Color surface = Color(0xFF141416);
  static const Color surfaceElevated = Color(0xFF1D1D20);
  static const Color textPrimary = Color(0xFFF4F1EA);
  static const Color textSecondary = Color(0xFF9A9893);
  static const Color accent = Color(0xFFE5A93B);
  static const Color borderSubtle = Color.fromRGBO(244, 241, 234, 0.12);
  static const Color focusBorder = textPrimary;
}

abstract final class TvTypography {
  static TextStyle heroTitle(BuildContext context, {double size = 46}) {
    return GoogleFonts.fraunces(
      fontSize: size,
      fontWeight: FontWeight.w600,
      height: 1.04,
      letterSpacing: -0.6,
      color: TvColors.textPrimary,
    );
  }

  static TextStyle pageTitle(BuildContext context, {double size = 32}) {
    return GoogleFonts.fraunces(
      fontSize: size,
      fontWeight: FontWeight.w600,
      height: 1.1,
      letterSpacing: -0.4,
      color: TvColors.textPrimary,
    );
  }

  static TextStyle sectionHeading({double size = 18}) {
    return GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.2,
      color: TvColors.textPrimary,
    );
  }

  static TextStyle metadata({Color color = TvColors.textSecondary}) {
    return GoogleFonts.plusJakartaSans(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      letterSpacing: -0.1,
      color: color,
    );
  }
}

abstract final class TvTheme {
  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      primary: TvColors.accent,
      onPrimary: TvColors.background,
      secondary: TvColors.accent,
      onSecondary: TvColors.background,
      surface: TvColors.surface,
      onSurface: TvColors.textPrimary,
      error: TvColors.accent,
      onError: TvColors.background,
    );

    final baseTextTheme = GoogleFonts.plusJakartaSansTextTheme(
      ThemeData.dark().textTheme,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: TvColors.background,
      canvasColor: TvColors.background,
      cardColor: TvColors.surface,
      dividerColor: TvColors.borderSubtle,
      textTheme: baseTextTheme.copyWith(
        displayLarge: GoogleFonts.fraunces(
          fontSize: 48,
          fontWeight: FontWeight.w600,
          height: 1.04,
          letterSpacing: -0.6,
          color: TvColors.textPrimary,
        ),
        displaySmall: GoogleFonts.fraunces(
          fontSize: 32,
          fontWeight: FontWeight.w600,
          height: 1.08,
          letterSpacing: -0.4,
          color: TvColors.textPrimary,
        ),
        headlineMedium: GoogleFonts.fraunces(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          height: 1.12,
          letterSpacing: -0.3,
          color: TvColors.textPrimary,
        ),
        titleLarge: GoogleFonts.plusJakartaSans(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: TvColors.textPrimary,
        ),
        titleMedium: GoogleFonts.plusJakartaSans(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.15,
          color: TvColors.textPrimary,
        ),
        bodyLarge: GoogleFonts.plusJakartaSans(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          height: 1.45,
          letterSpacing: -0.1,
          color: TvColors.textPrimary,
        ),
        bodyMedium: GoogleFonts.plusJakartaSans(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          height: 1.45,
          letterSpacing: -0.1,
          color: TvColors.textSecondary,
        ),
        labelLarge: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
          color: TvColors.textPrimary,
        ),
      ),
    );
  }
}
