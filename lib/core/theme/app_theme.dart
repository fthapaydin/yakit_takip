import 'package:material_ui/material_ui.dart';

/// Kontak renkleri (spec 15). Petrol mavisi zemin, yol işareti sarısı tek vurgu.
/// Ekranlar bu sabitleri değil [KontakTokens]'ı kullanır; buradakiler yalnızca
/// temadan bağımsız öğeler (plaka, sayaç, marka işareti) için açıktır.
class AppColors {
  const AppColors._();

  static const Color petrol = Color(0xFF0B4450);
  static const Color petrolDeep = Color(0xFF062E37);
  static const Color signal = Color(0xFFFFC21A);
  static const Color onSignal = Color(0xFF0C2429);

  static const Color onPetrol = Color(0xFFF1F6F6);
  static const Color onPetrolSub = Color(0xFFB4D0D5);

  static const Color plateBlue = Color(0xFF123C9C);
  static const Color plateInk = Color(0xFF14181A);
}

/// Aktif temaya göre kontrastı ölçülmüş renkler (metin çiftleri ≥ 4,5:1).
class KontakTokens {
  const KontakTokens({
    required this.isDark,
    required this.bg,
    required this.card,
    required this.muted,
    required this.border,
    required this.hero,
    required this.ink,
    required this.subInk,
    required this.hintInk,
    required this.accent,
    required this.accentBg,
    required this.positive,
    required this.positiveBg,
    required this.warning,
    required this.warningBg,
    required this.danger,
    required this.dangerBg,
    required this.onDanger,
    required this.chartFuel,
    required this.chartExpense,
  });

  final bool isDark;
  final Color bg;
  final Color card;
  final Color muted;
  final Color border;

  /// Ekran üstündeki petrol panel.
  final Color hero;
  final Color ink;
  final Color subInk;
  final Color hintInk;

  /// Bağlantı ve seçim rengi. Sarı metin rengi olarak kullanılmaz.
  final Color accent;
  final Color accentBg;
  final Color positive;
  final Color positiveBg;
  final Color warning;
  final Color warningBg;
  final Color danger;
  final Color dangerBg;
  final Color onDanger;
  final Color chartFuel;
  final Color chartExpense;

  static const KontakTokens light = KontakTokens(
    isDark: false,
    bg: Color(0xFFE9EEEF),
    card: Color(0xFFFFFFFF),
    muted: Color(0xFFDCE4E6),
    border: Color(0xFFCFD9DC),
    hero: AppColors.petrol,
    ink: Color(0xFF0C2429),
    subInk: Color(0xFF47636A),
    hintInk: Color(0xFF577077),
    accent: Color(0xFF0B5563),
    accentBg: Color(0xFFD3E4E7),
    positive: Color(0xFF2F6B1F),
    positiveBg: Color(0xFFDFEBD6),
    warning: Color(0xFF7A5200),
    warningBg: Color(0xFFFBEBC0),
    danger: Color(0xFFAD3218),
    dangerBg: Color(0xFFF6DED7),
    onDanger: Color(0xFFFFFFFF),
    chartFuel: Color(0xFF00809C),
    chartExpense: Color(0xFFC98500),
  );

  static const KontakTokens dark = KontakTokens(
    isDark: true,
    bg: Color(0xFF07191D),
    card: Color(0xFF0F272D),
    muted: Color(0xFF17343B),
    border: Color(0xFF1F3E46),
    hero: Color(0xFF0B343D),
    ink: Color(0xFFE6F0F1),
    subInk: Color(0xFF9DB8BD),
    hintInk: Color(0xFF7F9CA2),
    accent: Color(0xFF7CC7D2),
    accentBg: Color(0xFF143C45),
    positive: Color(0xFFA5CF7E),
    positiveBg: Color(0xFF1E3316),
    warning: Color(0xFFFFCE56),
    warningBg: Color(0xFF3A2E0C),
    danger: Color(0xFFF59077),
    dangerBg: Color(0xFF42201A),
    onDanger: Color(0xFF2A0D07),
    chartFuel: Color(0xFF1C9DB8),
    chartExpense: Color(0xFFC98A00),
  );

  static KontakTokens of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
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

  /// Düğme, alan ve küçük yüzeylerin ortak köşe yarıçapı.
  static const double radius = 10;

  static ThemeData light() => _build(KontakTokens.light, Brightness.light);
  static ThemeData dark() => _build(KontakTokens.dark, Brightness.dark);

  static TextStyle _text(
    double size,
    FontWeight weight,
    Color color, {
    double? spacing,
  }) => TextStyle(
    fontFamily: fontFamily,
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: spacing ?? 0,
  );

  static ThemeData _build(KontakTokens t, Brightness brightness) {
    final ColorScheme scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.petrol,
          brightness: brightness,
        ).copyWith(
          primary: t.accent,
          onPrimary: t.isDark ? t.bg : t.card,
          secondary: t.accent,
          onSecondary: t.isDark ? t.bg : t.card,
          surface: t.card,
          onSurface: t.ink,
          onSurfaceVariant: t.subInk,
          surfaceContainerHighest: t.muted,
          surfaceTint: Colors.transparent,
          secondaryContainer: t.accentBg,
          onSecondaryContainer: t.ink,
          outline: t.border,
          outlineVariant: t.border,
          error: t.danger,
          onError: t.onDanger,
        );

    final RoundedRectangleBorder shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );

    OutlineInputBorder field(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: color, width: width),
    );

    final ThemeData base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      colorScheme: scheme,
    );

    return base.copyWith(
      scaffoldBackgroundColor: t.bg,
      // M3'ün varsayılan harf aralığı Inter'de gevşek duruyor.
      textTheme: base.textTheme
          .copyWith(
            bodyLarge: base.textTheme.bodyLarge?.copyWith(letterSpacing: 0),
            bodyMedium: base.textTheme.bodyMedium?.copyWith(letterSpacing: 0),
            bodySmall: base.textTheme.bodySmall?.copyWith(letterSpacing: 0),
            titleMedium: base.textTheme.titleMedium?.copyWith(letterSpacing: 0),
            labelLarge: base.textTheme.labelLarge?.copyWith(letterSpacing: 0),
          )
          .apply(bodyColor: t.ink, displayColor: t.ink),
      appBarTheme: AppBarTheme(
        backgroundColor: t.bg,
        foregroundColor: t.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: _text(22, FontWeight.w700, t.ink, spacing: -0.5),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        titleTextStyle: _text(18, FontWeight.w700, t.ink, spacing: -0.3),
        contentTextStyle: _text(14.5, FontWeight.w400, t.ink),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: t.card,
        surfaceTintColor: Colors.transparent,
        shape: shape,
        textStyle: _text(14.5, FontWeight.w500, t.ink),
      ),
      dividerTheme: DividerThemeData(color: t.border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        labelStyle: _text(14.5, FontWeight.w400, t.subInk),
        floatingLabelStyle: _text(14.5, FontWeight.w500, t.subInk),
        hintStyle: _text(14.5, FontWeight.w400, t.hintInk),
        suffixStyle: _text(14.5, FontWeight.w400, t.subInk),
        errorStyle: _text(12.5, FontWeight.w500, t.danger),
        errorMaxLines: 3,
        border: field(t.border, 1),
        enabledBorder: field(t.border, 1),
        focusedBorder: field(t.accent, 2),
        errorBorder: field(t.danger, 1.2),
        focusedErrorBorder: field(t.danger, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              backgroundColor: AppColors.signal,
              foregroundColor: AppColors.onSignal,
              disabledBackgroundColor: t.muted,
              disabledForegroundColor: t.hintInk,
              minimumSize: const Size.fromHeight(50),
              elevation: 0,
              shape: shape,
              textStyle: _text(15.5, FontWeight.w600, AppColors.onSignal),
            ).copyWith(
              // Koyu sarı basılı durumu; varsayılan beyaz katman soluk duruyor.
              overlayColor: const WidgetStatePropertyAll<Color>(
                Color(0x1F0C2429),
              ),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: t.ink,
          backgroundColor: t.card,
          minimumSize: const Size.fromHeight(48),
          side: BorderSide(color: t.border),
          shape: shape,
          textStyle: _text(14.5, FontWeight.w600, t.ink),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: t.accent,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: shape,
          textStyle: _text(14.5, FontWeight.w600, t.accent),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> s) =>
              s.contains(WidgetState.selected) ? t.card : t.hintInk,
        ),
        trackColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> s) =>
              s.contains(WidgetState.selected) ? t.accent : t.muted,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> s) =>
              s.contains(WidgetState.selected) ? t.accent : t.hintInk,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: t.accent,
        inactiveTrackColor: t.muted,
        thumbColor: t.accent,
        overlayColor: t.accent.withValues(alpha: 0.12),
        inactiveTickMarkColor: Colors.transparent,
        activeTickMarkColor: Colors.transparent,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: t.accent,
        linearTrackColor: t.muted,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: t.isDark ? t.muted : AppColors.petrolDeep,
        contentTextStyle: _text(14, FontWeight.w500, AppColors.onPetrol),
        behavior: SnackBarBehavior.floating,
        shape: shape,
      ),
    );
  }
}
