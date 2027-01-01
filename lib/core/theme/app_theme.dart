import 'package:flutter/services.dart';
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

/// Token radius konsisten bergaya Synchro SaaS (crisp cards, pills, modals).
class AppRadius {
  const AppRadius._();

  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;
}

/// Token elevasi halus & border hairline 1px bergaya Synchro.
class AppShadows {
  const AppShadows._();

  static List<BoxShadow> card(bool isDark) {
    if (isDark) {
      return [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.22),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ];
    }
    return const [
      BoxShadow(
        color: Color(0x05000000),
        blurRadius: 8,
        offset: Offset(0, 2),
      ),
    ];
  }

  static List<BoxShadow> modal(bool isDark) {
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.16),
        blurRadius: 28,
        offset: const Offset(0, 12),
      ),
    ];
  }

  static Border? cardBorder(bool isDark) {
    return Border.all(
      color: isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight,
      width: 1,
    );
  }
}

/// Palet warna resmi Synchro Dashboard (Jet Black, Off-White Canvas, Hairline Borders,
/// Coral Orange & Pastel Status Pills — Light & Dark mode aware).
class AppPalette {
  const AppPalette._();

  // Core Synchro Surfaces & Ink (Light)
  static const Color synchroBgLight = Color(0xFFF7F7F8);
  static const Color synchroSidebarLight = Color(0xFFF4F5F7);
  static const Color synchroCardLight = Color(0xFFFFFFFF);
  static const Color synchroSoftFillLight = Color(0xFFF3F4F6);
  static const Color synchroBorderLight = Color(0xFFE6E8EC);
  static const Color synchroBlack = Color(0xFF18181B);
  static const Color synchroMutedLight = Color(0xFF71717A);
  static const Color synchroSubtleLight = Color(0xFFA1A1AA);

  // Core Synchro Surfaces & Ink (Dark — Linear/Notion/M3 4-level neutral charcoal hierarchy)
  static const Color synchroBgDark = Color(0xFF12141A); // Level 0: Canvas
  static const Color synchroSidebarDark = Color(0xFF171A22); // Level 1: Drawer / Nav
  static const Color synchroCardDark = Color(0xFF1B1F27); // Level 1: Section Card
  static const Color synchroCardElevatedDark = Color(0xFF232834); // Level 2: Nested Card / Modal
  static const Color synchroSoftFillDark = Color(0xFF2B3140); // Level 3: Input / Pill Fill
  static const Color synchroBorderDark = Color(0xFF2D3342); // Quiet ~8% hairline border
  static const Color synchroWhite = Color(0xFFECEFF4); // 93% off-white (no glare)
  static const Color synchroMutedDark = Color(0xFF94A0B8); // 65% secondary metadata
  static const Color synchroSubtleDark = Color(0xFF6C768C); // 45% placeholder / subtle

  // Signature Coral Orange Accent (Milestone Actual Bar & Dark Mode Primary CTA)
  static const Color synchroOrange = Color(0xFFFF6B35);
  static const Color synchroOrangeBright = Color(0xFFFF5E2B);
  static const Color synchroAccentDark = Color(0xFFEA6736); // Desaturated warm coral for Dark CTA
  static const Color synchroBarTrackLight = Color(0xFFECEEF2);
  static const Color synchroBarTrackDark = Color(0xFF2C3344);

  /// Warna background tombol aksi utama (CTA) yang adaptif Light & Dark Mode:
  /// Light = Jet Black, Dark = Warm Coral Accent (menghindari tombol putih silau).
  static Color ctaBg(bool isDark) => isDark ? synchroAccentDark : synchroBlack;

  /// Warna teks/ikon di atas tombol CTA utama.
  static Color ctaFg(bool isDark) => Colors.white;

  /// Warna kartu bertingkat (kartu di dalam section, dialog, modal) agar terpisah jelas.
  static Color elevatedCard(bool isDark) =>
      isDark ? synchroCardElevatedDark : synchroCardLight;

  // Semantic Pastel Chips & Activity Pills (Light)
  static const Color synchroBlueBg = Color(0xFFEFF6FF);
  static const Color synchroBlueFg = Color(0xFF2563EB);
  static const Color synchroPeachBg = Color(0xFFFFF4ED);
  static const Color synchroPeachFg = Color(0xFFEA580C);
  static const Color synchroPurpleBg = Color(0xFFF3E8FF);
  static const Color synchroPurpleFg = Color(0xFF7C3AED);
  static const Color synchroRedBg = Color(0xFFFEE2E2);
  static const Color synchroRedFg = Color(0xFFDC2626);
  static const Color synchroGreenBg = Color(0xFFECFDF5);
  static const Color synchroGreenFg = Color(0xFF16A34A);
  static const Color synchroAmberBg = Color(0xFFFEF3C7);
  static const Color synchroAmberFg = Color(0xFFD97706);

  // Semantic Pastel Chips (Dark)
  static const Color synchroBlueBgDark = Color(0xFF1B2B44);
  static const Color synchroBlueFgDark = Color(0xFF60A5FA);
  static const Color synchroPeachBgDark = Color(0xFF3A2317);
  static const Color synchroPeachFgDark = Color(0xFFFB923C);
  static const Color synchroPurpleBgDark = Color(0xFF2E2047);
  static const Color synchroPurpleFgDark = Color(0xFFC084FC);
  static const Color synchroRedBgDark = Color(0xFF3F1C22);
  static const Color synchroRedFgDark = Color(0xFFF87171);
  static const Color synchroGreenBgDark = Color(0xFF133326);
  static const Color synchroGreenFgDark = Color(0xFF4ADE80);
  static const Color synchroAmberBgDark = Color(0xFF3A2B12);
  static const Color synchroAmberFgDark = Color(0xFFFBBF24);

  // Alias kompatibilitas komponen lain agar tetap mulus
  static const Color iosBlue = synchroBlack;
  static const Color iosBlueDark = synchroWhite;
  static const Color iosOrange = synchroOrange;
  static const Color iosOrangeDark = synchroOrange;
  static const Color iosPurple = synchroPurpleFg;
  static const Color iosPurpleDark = synchroPurpleFgDark;
  static const Color iosGreen = synchroGreenFg;
  static const Color iosGreenDark = synchroGreenFgDark;
  static const Color iosRed = synchroRedFg;
  static const Color iosRedDark = synchroRedFgDark;
  static const Color iosIndigo = synchroBlueFg;
  static const Color iosIndigoDark = synchroBlueFgDark;
  static const Color iosYellow = synchroAmberFg;

  static const Color groupedBgLight = synchroBgLight;
  static const Color groupedBgDark = synchroBgDark;
  static const Color cardBgLight = synchroCardLight;
  static const Color cardBgDark = synchroCardDark;
  static const Color searchFillLight = synchroSoftFillLight;
  static const Color searchFillDark = synchroSoftFillDark;
  static const Color separatorLight = synchroBorderLight;
  static const Color separatorDark = synchroBorderDark;
  static const Color secondaryLabelLight = synchroMutedLight;
  static const Color secondaryLabelDark = synchroMutedDark;
}

/// Design system Light & Dark theme bergaya Synchro untuk Notify.
class AppTheme {
  const AppTheme._();

  static const String fontFamily = 'Poppins';

  /// Warna surface kartu/popup Synchro sesuai kecerahan tema aktif.
  static Color cardBackgroundOf(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? AppPalette.synchroCardElevatedDark
        : AppPalette.synchroCardLight;
  }

  /// Warna garis tepi hairline Synchro sesuai kecerahan tema aktif.
  static Color borderColorOf(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? AppPalette.synchroBorderDark
        : AppPalette.synchroBorderLight;
  }

  /// Shape dialog standar Synchro dengan sudut [AppRadius.lg] dan border 1px.
  static ShapeBorder dialogShapeOf(BuildContext context) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      side: BorderSide(color: borderColorOf(context), width: 1),
    );
  }

  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppPalette.synchroBlack,
      brightness: Brightness.light,
      primary: AppPalette.synchroBlack,
      onPrimary: Colors.white,
      secondary: AppPalette.synchroOrange,
      surface: AppPalette.synchroCardLight,
      onSurface: AppPalette.synchroBlack,
      outlineVariant: AppPalette.synchroBorderLight,
    );

    return _buildTheme(
      colorScheme: colorScheme,
      scaffoldBackground: AppPalette.synchroBgLight,
      cardBackground: AppPalette.synchroCardLight,
      elevatedSurface: AppPalette.synchroCardLight,
      borderColor: AppPalette.synchroBorderLight,
      softFill: AppPalette.synchroSoftFillLight,
    );
  }

  static ThemeData get dark {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppPalette.synchroAccentDark,
      brightness: Brightness.dark,
      primary: AppPalette.synchroAccentDark,
      onPrimary: Colors.white,
      secondary: AppPalette.synchroOrange,
      onSecondary: Colors.white,
      surface: AppPalette.synchroCardDark,
      onSurface: AppPalette.synchroWhite,
      onSurfaceVariant: AppPalette.synchroMutedDark,
      surfaceContainerHigh: AppPalette.synchroCardElevatedDark,
      surfaceContainerHighest: AppPalette.synchroSoftFillDark,
      outline: AppPalette.synchroBorderDark,
      outlineVariant: AppPalette.synchroBorderDark,
    );

    return _buildTheme(
      colorScheme: colorScheme,
      scaffoldBackground: AppPalette.synchroBgDark,
      cardBackground: AppPalette.synchroCardDark,
      elevatedSurface: AppPalette.synchroCardElevatedDark,
      borderColor: AppPalette.synchroBorderDark,
      softFill: AppPalette.synchroSoftFillDark,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required Color scaffoldBackground,
    required Color cardBackground,
    required Color elevatedSurface,
    required Color borderColor,
    required Color softFill,
  }) {
    final baseTextTheme = (colorScheme.brightness == Brightness.dark
            ? Typography.material2021().white
            : Typography.material2021().black)
        .apply(
      fontFamily: fontFamily,
      bodyColor: colorScheme.onSurface,
      displayColor: colorScheme.onSurface,
    );

    final isDark = colorScheme.brightness == Brightness.dark;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
    final subtleInk =
        isDark ? AppPalette.synchroSubtleDark : AppPalette.synchroSubtleLight;
    final modalShadowColor = Colors.black.withValues(alpha: isDark ? 0.65 : 0.16);
    final dialogShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      side: BorderSide(color: borderColor, width: 1),
    );
    final menuShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      side: BorderSide(color: borderColor, width: 1),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      canvasColor: cardBackground,
      scaffoldBackgroundColor: scaffoldBackground,
      splashFactory: InkSparkle.splashFactory,
      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: cardBackground,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: borderColor, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: elevatedSurface,
        surfaceTintColor: Colors.transparent,
        shadowColor: modalShadowColor,
        shape: dialogShape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: elevatedSurface,
        modalBackgroundColor: elevatedSurface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Colors.black.withValues(alpha: isDark ? 0.68 : 0.45),
        dragHandleColor: isDark ? subtleInk : borderColor,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.lg),
          ),
          side: BorderSide(color: borderColor, width: 1),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: elevatedSurface,
        surfaceTintColor: Colors.transparent,
        shadowColor: modalShadowColor,
        shape: menuShape,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? softFill : AppPalette.synchroBlack,
        contentTextStyle: baseTextTheme.bodyMedium?.copyWith(
          color: isDark ? AppPalette.synchroWhite : Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: isDark ? BorderSide(color: borderColor) : BorderSide.none,
        ),
        elevation: 6,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: elevatedSurface,
        surfaceTintColor: Colors.transparent,
        shape: dialogShape,
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: elevatedSurface,
        shape: dialogShape,
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(elevatedSurface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(menuShape),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? scaffoldBackground : cardBackground,
        foregroundColor: colorScheme.onSurface,
        iconTheme: IconThemeData(color: colorScheme.onSurface),
        actionsIconTheme: IconThemeData(color: colorScheme.onSurface),
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: isDark
            ? const SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.light,
                statusBarBrightness: Brightness.dark,
                systemNavigationBarColor: AppPalette.synchroSidebarDark,
                systemNavigationBarIconBrightness: Brightness.light,
              )
            : const SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.dark,
                statusBarBrightness: Brightness.light,
                systemNavigationBarColor: AppPalette.synchroCardLight,
                systemNavigationBarIconBrightness: Brightness.dark,
              ),
        elevation: 0,
        centerTitle: false,
        titleTextStyle: baseTextTheme.titleLarge?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: mutedInk,
        textColor: colorScheme.onSurface,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return mutedInk;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark
                ? AppPalette.synchroAccentDark
                : AppPalette.synchroBlack;
          }
          return softFill;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return borderColor;
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        side: BorderSide(color: mutedInk, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark
                ? AppPalette.synchroAccentDark
                : AppPalette.synchroBlack;
          }
          return Colors.transparent;
        }),
        checkColor: const WidgetStatePropertyAll(Colors.white),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: softFill,
        selectedColor:
            isDark ? AppPalette.synchroAccentDark : AppPalette.synchroBlack,
        labelStyle: baseTextTheme.bodySmall?.copyWith(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: baseTextTheme.bodySmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
      textTheme: baseTextTheme.copyWith(
        bodyLarge: baseTextTheme.bodyLarge?.copyWith(
          fontSize: 15,
          height: 1.45,
          letterSpacing: -0.15,
        ),
        bodyMedium: baseTextTheme.bodyMedium?.copyWith(
          fontSize: 13.5,
          height: 1.4,
          letterSpacing: -0.1,
        ),
        titleLarge: baseTextTheme.titleLarge?.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w600,
          height: 1.25,
          letterSpacing: -0.35,
        ),
        headlineSmall: baseTextTheme.headlineSmall?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          height: 1.2,
          letterSpacing: -0.45,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          minimumSize: const Size(44, 42),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 10,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colorScheme.onSurface,
          minimumSize: const Size(44, 42),
          side: BorderSide(color: borderColor, width: 1),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 10,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colorScheme.onSurface,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(40, 40),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: softFill,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        hintStyle: TextStyle(color: subtleInk, fontSize: 13.5),
        labelStyle: TextStyle(color: mutedInk, fontSize: 13.5),
        prefixIconColor: mutedInk,
        suffixIconColor: mutedInk,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: colorScheme.primary,
            width: 1.5,
          ),
        ),
      ),
    );
  }
}
