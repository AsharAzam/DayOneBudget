import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/features/language_settings/domain/app_language.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

abstract final class AppTheme {
  static const darkScheme = ColorScheme.dark(
    primary: AppColors.emerald,
    onPrimary: Colors.white,
    secondary: Color(0xFF8FB4D9),
    onSecondary: Color(0xFF0E1724),
    error: Color(0xFFFF8A93),
    onError: Color(0xFF2A0E12),
    surface: Color(0xFF1B2838),
    onSurface: Color(0xFFE8EEF6),
  );

  static ThemeData light(AppLanguage language) {
    const colorScheme = ColorScheme.light(
      primary: AppColors.emerald,
      onPrimary: Colors.white,
      secondary: AppColors.navy,
      onSecondary: Colors.white,
      error: AppColors.danger,
      onError: Colors.white,
      surface: Colors.white,
      onSurface: AppColors.navy,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,
      splashFactory: InkSparkle.splashFactory,
    );
    final fontFamily = language == AppLanguage.urdu
        ? GoogleFonts.notoSansArabic().fontFamily
        : GoogleFonts.inter().fontFamily;
    final textTheme = base.textTheme.apply(
      fontFamily: fontFamily,
      bodyColor: AppColors.ink,
      displayColor: AppColors.navy,
    );
    final styled = textTheme.copyWith(
      bodyLarge: textTheme.bodyLarge?.copyWith(height: 1.4),
      bodyMedium: textTheme.bodyMedium?.copyWith(height: 1.4),
      bodySmall:
          textTheme.bodySmall?.copyWith(color: AppColors.muted, height: 1.35),
      titleLarge: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    );

    return base.copyWith(
      textTheme: styled,
      primaryTextTheme: styled,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.navy,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: styled.titleLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.navy,
        contentTextStyle: styled.bodyMedium?.copyWith(color: Colors.white),
        behavior: SnackBarBehavior.floating,
      ),
      dividerColor: AppColors.line,
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        height: 68,
        indicatorColor: AppColors.emeraldTint,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? AppColors.emeraldDark : AppColors.muted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? AppColors.emeraldDark : AppColors.muted,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        labelStyle: styled.bodyMedium?.copyWith(color: AppColors.muted),
        hintStyle: styled.bodyMedium?.copyWith(color: AppColors.muted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.emerald, width: 1.4),
        ),
      ),
    );
  }

  static ThemeData dark(AppLanguage language) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: darkScheme,
      scaffoldBackgroundColor: const Color(0xFF0E1724),
      splashFactory: InkSparkle.splashFactory,
    );
    final fontFamily = language == AppLanguage.urdu
        ? GoogleFonts.notoSansArabic().fontFamily
        : GoogleFonts.inter().fontFamily;
    final textTheme = base.textTheme.apply(
      fontFamily: fontFamily,
      bodyColor: darkScheme.onSurface,
      displayColor: darkScheme.onSurface,
    );
    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFF0E1724),
        foregroundColor: darkScheme.onSurface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF24344A),
        contentTextStyle:
            textTheme.bodyMedium?.copyWith(color: darkScheme.onSurface),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: darkScheme.surface,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFF1B2838),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF152232),
        indicatorColor: const Color(0xFF1E4D38),
        height: 68,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF24344A),
        labelStyle:
            textTheme.bodyMedium?.copyWith(color: const Color(0xFFB7C3D4)),
        hintStyle:
            textTheme.bodyMedium?.copyWith(color: const Color(0xFFB7C3D4)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF33465F)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF33465F)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.emerald, width: 1.4),
        ),
      ),
    );
  }
}
