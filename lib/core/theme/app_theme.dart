import 'package:material_ui/material_ui.dart';

/// Token jarak berbasis kelipatan 4dp/8dp untuk konsistensi layout mobile.
class AppSpacing {
  const AppSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

/// Token radius konsisten bergaya iOS 18 (Inset Grouped, Widget Card, Pill).
class AppRadius {
  const AppRadius._();

  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double pill = 999;
}

/// Token warna sistem iOS 18 (Apple Notes, Reminders & Things 3 HIG — Light & OLED Dark).
class AppPalette {
  const AppPalette._();

  // iOS System Tints (Light)
  static const Color iosBlue = Color(0xFF007AFF);
  static const Color iosOrange = Color(0xFFFF9500);
  static const Color iosPurple = Color(0xFFAF52DE);
  static const Color iosGreen = Color(0xFF34C759);
  static const Color iosRed = Color(0xFFFF3B30);
  static const Color iosIndigo = Color(0xFF5856D6);
  static const Color iosYellow = Color(0xFFFFCC00);

  // iOS System Tints (Dark)
  static const Color iosBlueDark = Color(0xFF0A84FF);
  static const Color iosOrangeDark = Color(0xFFFF9F0A);
  static const Color iosPurpleDark = Color(0xFFBF5AF2);
  static const Color iosGreenDark = Color(0xFF30D158);
  static const Color iosRedDark = Color(0xFFFF453A);
  static const Color iosIndigoDark = Color(0xFF5E5CE6);

  // iOS System Grouped Surfaces & Separators
  static const Color groupedBgLight = Color(0xFFF2F2F7);
  static const Color groupedBgDark = Color(0xFF000000);
  static const Color cardBgLight = Color(0xFFFFFFFF);
  static const Color cardBgDark = Color(0xFF1C1C1E);
  static const Color searchFillLight = Color(0xFFE5E5EA);
  static const Color searchFillDark = Color(0xFF2C2C2E);
  static const Color separatorLight = Color(0xFFC6C6C8);
  static const Color separatorDark = Color(0xFF38383A);
  static const Color secondaryLabelLight = Color(0xFF8E8E93);
  static const Color secondaryLabelDark = Color(0xFF98989F);

  // Alias kompatibilitas untuk komponen lintas fitur
  static const Color violetPrimary = iosBlue;
  static const Color violetSoft = iosIndigo;
  static const Color darkPill = Color(0xFF1C1C1E);
  static const Color softSurfaceLight = searchFillLight;
  static const Color softSurfaceDark = cardBgDark;

  static const Color peachBgLight = Color(0xFFFFF3E0);
  static const Color peachFgLight = iosOrange;
  static const Color peachBgDark = Color(0xFF332614);
  static const Color peachFgDark = iosOrangeDark;
}

/// Design system Light & Dark theme bergaya iOS 18 Native HIG untuk Notify.
class AppTheme {
  const AppTheme._();

  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppPalette.iosBlue,
      brightness: Brightness.light,
      primary: AppPalette.iosBlue,
      surface: AppPalette.cardBgLight,
    );

    return _buildTheme(
      colorScheme: colorScheme,
      scaffoldBackground: AppPalette.groupedBgLight,
      cardBackground: AppPalette.cardBgLight,
      separatorColor: AppPalette.separatorLight,
    );
  }

  static ThemeData get dark {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppPalette.iosBlueDark,
      brightness: Brightness.dark,
      primary: AppPalette.iosBlueDark,
      surface: AppPalette.cardBgDark,
    );

    return _buildTheme(
      colorScheme: colorScheme,
      scaffoldBackground: AppPalette.groupedBgDark,
      cardBackground: AppPalette.cardBgDark,
      separatorColor: AppPalette.separatorDark,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required Color scaffoldBackground,
    required Color cardBackground,
    required Color separatorColor,
  }) {
    final baseTextTheme = (colorScheme.brightness == Brightness.dark
            ? Typography.material2021().white
            : Typography.material2021().black)
        .apply(
      bodyColor: colorScheme.onSurface,
      displayColor: colorScheme.onSurface,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackground,
      splashFactory: InkSparkle.splashFactory,
      dividerTheme: DividerThemeData(
        color: separatorColor.withValues(alpha: 0.6),
        thickness: 0.5,
        space: 0.5,
      ),
      cardTheme: CardThemeData(
        color: cardBackground,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: baseTextTheme.titleLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
      ),
      textTheme: baseTextTheme.copyWith(
        bodyLarge: baseTextTheme.bodyLarge?.copyWith(
          fontSize: 16,
          height: 1.45,
          letterSpacing: -0.2,
        ),
        bodyMedium: baseTextTheme.bodyMedium?.copyWith(
          fontSize: 14.5,
          height: 1.4,
          letterSpacing: -0.15,
        ),
        titleLarge: baseTextTheme.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          height: 1.25,
          letterSpacing: -0.4,
        ),
        headlineSmall: baseTextTheme.headlineSmall?.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          height: 1.15,
          letterSpacing: -0.6,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 10,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 10,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardBackground,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: separatorColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: separatorColor.withValues(alpha: 0.7)),
        ),
      ),
    );
  }
}
