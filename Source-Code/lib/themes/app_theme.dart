import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_typography.dart';

/// Theme extension providing light- and dark-aware blue & purple gradients.
@immutable
class VisoraGradients extends ThemeExtension<VisoraGradients> {
  const VisoraGradients({
    required this.brand,
    required this.button,
    required this.background,
    required this.subtleHeader,
    required this.cardShadowColor,
  });

  final LinearGradient brand;
  final LinearGradient button;
  final LinearGradient background;
  final LinearGradient subtleHeader;
  final Color cardShadowColor;

  static const VisoraGradients light = VisoraGradients(
    brand: AppColors.brandGradient,
    button: AppColors.buttonGradient,
    background: AppColors.lightBackgroundGradient,
    subtleHeader: AppColors.lightSubtleHeaderGradient,
    cardShadowColor: Color.fromRGBO(37, 99, 235, 0.10),
  );

  static const VisoraGradients dark = VisoraGradients(
    brand: LinearGradient(
      begin: Alignment.bottomLeft,
      end: Alignment.topRight,
      colors: <Color>[
        AppColors.darkPrimary,
        AppColors.darkTertiary,
        AppColors.darkSecondary,
      ],
    ),
    button: AppColors.buttonGradient,
    background: AppColors.darkBackgroundGradient,
    subtleHeader: AppColors.darkSubtleHeaderGradient,
    cardShadowColor: Color.fromRGBO(0, 0, 0, 0.35),
  );

  @override
  VisoraGradients copyWith({
    LinearGradient? brand,
    LinearGradient? button,
    LinearGradient? background,
    LinearGradient? subtleHeader,
    Color? cardShadowColor,
  }) {
    return VisoraGradients(
      brand: brand ?? this.brand,
      button: button ?? this.button,
      background: background ?? this.background,
      subtleHeader: subtleHeader ?? this.subtleHeader,
      cardShadowColor: cardShadowColor ?? this.cardShadowColor,
    );
  }

  @override
  VisoraGradients lerp(ThemeExtension<VisoraGradients>? other, double t) {
    if (other is! VisoraGradients) {
      return this;
    }
    return VisoraGradients(
      brand: LinearGradient.lerp(brand, other.brand, t) ?? brand,
      button: LinearGradient.lerp(button, other.button, t) ?? button,
      background:
          LinearGradient.lerp(background, other.background, t) ?? background,
      subtleHeader: LinearGradient.lerp(subtleHeader, other.subtleHeader, t) ??
          subtleHeader,
      cardShadowColor:
          Color.lerp(cardShadowColor, other.cardShadowColor, t) ??
              cardShadowColor,
    );
  }
}

/// Reusable Material 3 light and dark themes for Visora.
abstract final class AppTheme {
  static const double radiusSmall = 10;
  static const double radiusMedium = 14;
  static const double radiusLarge = 20;
  static const double radiusXLarge = 28;

  static ThemeData get lightTheme => _buildTheme(isDark: false);

  static ThemeData get darkTheme => _buildTheme(isDark: true);

  static ThemeData _buildTheme({required bool isDark}) {
    final ColorScheme colorScheme = isDark ? _darkColorScheme : _lightColorScheme;
    final TextTheme textTheme =
        isDark ? AppTypography.darkTextTheme : AppTypography.lightTextTheme;
    final Color borderColor =
        isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final Color cardColor = isDark ? AppColors.darkCard : AppColors.lightCard;
    final Color fillColor =
        isDark ? AppColors.darkSurface : AppColors.lightSurfaceTint;
    final VisoraGradients gradients =
        isDark ? VisoraGradients.dark : VisoraGradients.light;

    final RoundedRectangleBorder buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radiusMedium),
    );

    final OutlineInputBorder inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radiusMedium),
      borderSide: BorderSide(color: borderColor, width: 1.2),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[gradients],
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        margin: EdgeInsets.zero,
        shadowColor: gradients.cardShadowColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLarge),
          side: BorderSide(color: borderColor),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.secondary,
          foregroundColor: colorScheme.onSecondary,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colorScheme.primary,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          side: BorderSide(color: colorScheme.primary, width: 1.4),
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colorScheme.primary,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fillColor,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
          borderSide: BorderSide(color: colorScheme.error, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
          borderSide: BorderSide(color: colorScheme.error, width: 1.8),
        ),
        labelStyle: textTheme.bodyMedium,
        hintStyle: textTheme.bodyMedium,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colorScheme.secondaryContainer,
        selectedColor: colorScheme.primaryContainer,
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        labelStyle: textTheme.labelMedium?.copyWith(
          color: colorScheme.onSecondaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        backgroundColor: isDark ? AppColors.darkSurface : AppColors.white,
        indicatorColor: colorScheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
          (Set<WidgetState> states) {
            final bool selected = states.contains(WidgetState.selected);
            return textTheme.labelMedium?.copyWith(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected
                  ? colorScheme.primary
                  : (isDark
                      ? AppColors.darkTextMuted
                      : AppColors.lightTextMuted),
            );
          },
        ),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>(
          (Set<WidgetState> states) {
            final bool selected = states.contains(WidgetState.selected);
            return IconThemeData(
              color: selected
                  ? colorScheme.primary
                  : (isDark
                      ? AppColors.darkTextMuted
                      : AppColors.lightTextMuted),
            );
          },
        ),
      ),
      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXLarge),
          side: BorderSide(color: borderColor),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isDark ? AppColors.darkSurfaceHigh : AppColors.lightTextPrimary,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: AppColors.white,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
        ),
      ),
    );
  }

  static const ColorScheme _lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.royalBlue,
    onPrimary: AppColors.white,
    primaryContainer: AppColors.lightPrimaryContainer,
    onPrimaryContainer: AppColors.lightOnPrimaryContainer,
    secondary: AppColors.purple,
    onSecondary: AppColors.white,
    secondaryContainer: AppColors.lightSecondaryContainer,
    onSecondaryContainer: AppColors.lightOnSecondaryContainer,
    tertiary: AppColors.deepViolet,
    onTertiary: AppColors.white,
    tertiaryContainer: AppColors.lightTertiaryContainer,
    onTertiaryContainer: AppColors.lightOnTertiaryContainer,
    error: AppColors.error,
    onError: AppColors.white,
    surface: AppColors.lightBackground,
    onSurface: AppColors.lightTextPrimary,
    onSurfaceVariant: AppColors.lightTextSecondary,
    outline: AppColors.lightOutlineStrong,
    outlineVariant: AppColors.lightBorder,
    shadow: Color(0xFF0F172A),
    scrim: Color(0xFF000000),
    inverseSurface: AppColors.darkSurface,
    onInverseSurface: AppColors.darkTextPrimary,
    inversePrimary: AppColors.darkPrimary,
  );

  static const ColorScheme _darkColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppColors.darkPrimary,
    onPrimary: AppColors.darkOnPrimary,
    primaryContainer: AppColors.darkPrimaryContainer,
    onPrimaryContainer: AppColors.darkOnPrimaryContainer,
    secondary: AppColors.darkSecondary,
    onSecondary: AppColors.darkOnSecondary,
    secondaryContainer: AppColors.darkSecondaryContainer,
    onSecondaryContainer: AppColors.darkOnSecondaryContainer,
    tertiary: AppColors.darkTertiary,
    onTertiary: AppColors.darkOnPrimary,
    tertiaryContainer: Color(0xFF312E81),
    onTertiaryContainer: Color(0xFFE0E7FF),
    error: AppColors.errorDark,
    onError: Color(0xFF450A0A),
    surface: AppColors.darkBackground,
    onSurface: AppColors.darkTextPrimary,
    onSurfaceVariant: AppColors.darkTextSecondary,
    outline: AppColors.darkTextMuted,
    outlineVariant: AppColors.darkBorder,
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: AppColors.lightBackground,
    onInverseSurface: AppColors.lightTextPrimary,
    inversePrimary: AppColors.royalBlue,
  );
}
