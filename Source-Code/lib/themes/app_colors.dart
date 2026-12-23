import 'package:material_ui/material_ui.dart';

/// Centralized color palette and subtle gradients for Visora.
abstract final class AppColors {
  // Core brand colors
  static const Color royalBlue = Color(0xFF2563EB);
  static const Color purple = Color(0xFF7C3AED);
  static const Color deepViolet = Color(0xFF4F46E5);
  static const Color white = Color(0xFFFFFFFF);

  // Light theme surfaces & containers
  static const Color lightBackground = white;
  static const Color lightSurfaceTint = Color(0xFFF5F7FF);
  static const Color lightCard = white;
  static const Color lightPrimaryContainer = Color(0xFFDBEAFE);
  static const Color lightOnPrimaryContainer = Color(0xFF1E3A8A);
  static const Color lightSecondaryContainer = Color(0xFFEDE9FE);
  static const Color lightOnSecondaryContainer = Color(0xFF4C1D95);
  static const Color lightTertiaryContainer = Color(0xFFE0E7FF);
  static const Color lightOnTertiaryContainer = Color(0xFF312E81);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightOutlineStrong = Color(0xFFCBD5E1);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF475569);
  static const Color lightTextMuted = Color(0xFF64748B);

  // Dark theme surfaces & accents
  static const Color darkBackground = Color(0xFF0B1020);
  static const Color darkSurface = Color(0xFF11182B);
  static const Color darkCard = Color(0xFF161F38);
  static const Color darkSurfaceHigh = Color(0xFF1E2945);
  static const Color darkPrimary = Color(0xFF60A5FA);
  static const Color darkOnPrimary = Color(0xFF0B1F4A);
  static const Color darkPrimaryContainer = Color(0xFF1E3A8A);
  static const Color darkOnPrimaryContainer = Color(0xFFDBEAFE);
  static const Color darkSecondary = Color(0xFFA78BFA);
  static const Color darkOnSecondary = Color(0xFF2E1065);
  static const Color darkSecondaryContainer = Color(0xFF4C1D95);
  static const Color darkOnSecondaryContainer = Color(0xFFEDE9FE);
  static const Color darkTertiary = Color(0xFF818CF8);
  static const Color darkBorder = Color(0xFF253252);
  static const Color darkTextPrimary = Color(0xFFF1F5F9);
  static const Color darkTextSecondary = Color(0xFFCBD5E1);
  static const Color darkTextMuted = Color(0xFF94A3B8);

  // Semantic status colors
  static const Color success = Color(0xFF16A34A);
  static const Color successDark = Color(0xFF4ADE80);
  static const Color warning = Color(0xFFD97706);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color error = Color(0xFFDC2626);
  static const Color errorDark = Color(0xFFF87171);

  // Brand & subtle surface gradients
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: <Color>[royalBlue, deepViolet, purple],
  );

  static const LinearGradient buttonGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: <Color>[royalBlue, purple],
  );

  static const LinearGradient lightBackgroundGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFFF5F7FF),
      white,
      Color(0xFFF3EEFF),
    ],
  );

  static const LinearGradient darkBackgroundGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFF0B1020),
      Color(0xFF10172C),
      Color(0xFF181433),
    ],
  );

  static const LinearGradient lightSubtleHeaderGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFFEFF6FF),
      Color(0xFFF5F3FF),
    ],
  );

  static const LinearGradient darkSubtleHeaderGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFF172554),
      Color(0xFF2E1065),
    ],
  );
}
