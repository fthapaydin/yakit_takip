import 'package:material_ui/material_ui.dart';

/// "Kontak" — İsviçre/Alman otomotiv göstergelerinden ilham alan,
/// yapay zeka klişelerinden (mor/mavi gradyanlar, parlak gölgeler, soluk M3 mavisi)
/// arındırılmış gündüz & gece renk ve tipografi sistemi.
class AppColors {
  const AppColors._();

  // Gündüz (Mat Kağıt & Koyu Arduvaz)
  static const Color background = Color(0xFFF4F3EE);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFEAE8E0);
  static const Color border = Color(0xFFDDD9CE);

  static const Color ink = Color(0xFF141C24);
  static const Color inkSecondary = Color(0xFF5A646E);
  static const Color inkMuted = Color(0xFF879099);

  // Gece Sürüşü (Koyu Asfalt & Karbon)
  static const Color darkBackground = Color(0xFF0F141A);
  static const Color darkSurface = Color(0xFF171F27);
  static const Color darkSurfaceMuted = Color(0xFF212B36);
  static const Color darkBorder = Color(0xFF2B3744);
  static const Color darkInk = Color(0xFFF2F4F7);
  static const Color darkInkSecondary = Color(0xFF9BA7B4);

  // Marka & Kadran Tonları
  static const Color slateDark = Color(0xFF141C24);
  static const Color slateMid = Color(0xFF202D3A);
  static const Color fuelAmber = Color(0xFFD46A1E);
  static const Color fuelAmberBright = Color(0xFFE37B30);
  static const Color fuelAmberSoft = Color(0xFFF9EFE7);
  static const Color darkAmberSoft = Color(0xFF332115);

  static const Color positive = Color(0xFF1D6E44);
  static const Color darkPositive = Color(0xFF57C98C);
  static const Color positiveSoft = Color(0xFFE7F3EC);
  static const Color darkPositiveSoft = Color(0xFF152D22);

  static const Color danger = Color(0xFFB9382C);
  static const Color darkDanger = Color(0xFFF0796E);
  static const Color dangerSoft = Color(0xFFFAECEB);
  static const Color darkDangerSoft = Color(0xFF331A19);
}

/// Aktif temaya (Açık / Koyu) göre kontrastı garantili yüzey ve vurgu renkleri döndürür.
class KontakTokens {
  const KontakTokens({
    required this.isDark,
    required this.bg,
    required this.card,
    required this.muted,
    required this.border,
    required this.ink,
    required this.subInk,
    required this.hintInk,
    required this.accent,
    required this.accentBg,
    required this.positive,
    required this.positiveBg,
    required this.danger,
    required this.dangerBg,
  });

  final bool isDark;
  final Color bg;
  final Color card;
  final Color muted;
  final Color border;
  final Color ink;
  final Color subInk;
  final Color hintInk;
  final Color accent;
  final Color accentBg;
  final Color positive;
  final Color positiveBg;
  final Color danger;
  final Color dangerBg;

  static KontakTokens of(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) {
      return const KontakTokens(
        isDark: true,
        bg: AppColors.darkBackground,
        card: AppColors.darkSurface,
        muted: AppColors.darkSurfaceMuted,
        border: AppColors.darkBorder,
        ink: AppColors.darkInk,
        subInk: AppColors.darkInkSecondary,
        hintInk: AppColors.inkMuted,
        accent: AppColors.fuelAmberBright,
        accentBg: AppColors.darkAmberSoft,
        positive: AppColors.darkPositive,
        positiveBg: AppColors.darkPositiveSoft,
        danger: AppColors.darkDanger,
        dangerBg: AppColors.darkDangerSoft,
      );
    }
    return const KontakTokens(
      isDark: false,
      bg: AppColors.background,
      card: AppColors.surface,
      muted: AppColors.surfaceMuted,
      border: AppColors.border,
      ink: AppColors.ink,
      subInk: AppColors.inkSecondary,
      hintInk: AppColors.inkMuted,
      accent: AppColors.fuelAmber,
      accentBg: AppColors.fuelAmberSoft,
      positive: AppColors.positive,
      positiveBg: AppColors.positiveSoft,
      danger: AppColors.danger,
      dangerBg: AppColors.dangerSoft,
    );
  }
}

class AppTheme {
  const AppTheme._();

  static const List<FontFeature> tabularNums = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// Uygulama yazı tipi: Inter (OFL, assets/fonts içine gömülü, ağdan
  /// indirilmez). Bileşen temalarındaki TextStyle'lar DefaultTextStyle'ı
  /// devralmadığı için ailesi burada da açıkça verilir.
  static const String fontFamily = 'Inter';

  static ThemeData light() {
    const ColorScheme scheme = ColorScheme.light(
      primary: AppColors.slateDark,
      onPrimary: Colors.white,
      secondary: AppColors.fuelAmber,
      onSecondary: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      error: AppColors.danger,
      onError: Colors.white,
      secondaryContainer: AppColors.surfaceMuted,
      onSecondaryContainer: AppColors.ink,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: AppColors.ink,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.35,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.fuelAmberSoft,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 66,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((
          Set<WidgetState> states,
        ) {
          final bool selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? AppColors.ink : AppColors.inkSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((
          Set<WidgetState> states,
        ) {
          final bool selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? AppColors.fuelAmber : AppColors.inkSecondary,
          );
        }),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          color: AppColors.inkSecondary,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        hintStyle: const TextStyle(
          fontFamily: fontFamily,
          color: AppColors.inkMuted,
          fontSize: 13.5,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.slateDark, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.slateDark,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: const Size.fromHeight(46),
          side: const BorderSide(color: AppColors.border, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.slateDark,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  static ThemeData dark() {
    const ColorScheme scheme = ColorScheme.dark(
      primary: AppColors.fuelAmberBright,
      onPrimary: Colors.white,
      secondary: AppColors.fuelAmberBright,
      onSecondary: Colors.white,
      surface: AppColors.darkSurface,
      onSurface: AppColors.darkInk,
      error: AppColors.darkDanger,
      onError: Colors.white,
      secondaryContainer: AppColors.darkSurfaceMuted,
      onSecondaryContainer: AppColors.darkInk,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: AppColors.darkInk,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: AppColors.darkInk,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.35,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.darkSurface,
        indicatorColor: AppColors.darkAmberSoft,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 66,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((
          Set<WidgetState> states,
        ) {
          final bool selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? AppColors.darkInk : AppColors.darkInkSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((
          Set<WidgetState> states,
        ) {
          final bool selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected
                ? AppColors.fuelAmberBright
                : AppColors.darkInkSecondary,
          );
        }),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkSurface,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.darkBorder, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkBorder,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF131920),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          color: AppColors.darkInkSecondary,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        hintStyle: const TextStyle(
          fontFamily: fontFamily,
          color: AppColors.inkMuted,
          fontSize: 13.5,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
            color: AppColors.fuelAmberBright,
            width: 1.6,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.fuelAmberBright,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.darkInk,
          minimumSize: const Size.fromHeight(46),
          side: const BorderSide(color: AppColors.darkBorder, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.darkSurfaceMuted,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: AppColors.darkInk,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
