import 'package:flutter/material.dart';

/// Refined monochrome design tokens for Cuqter.
///
/// Uses deep near-black and pure white for primary backgrounds and text, with
/// neutral grayscale shades for containers, dividers, borders, and elevated
/// modal surfaces—eliminating blue/violet surface tints.
class AppColors {
  // Monochrome Primary Accents
  static const Color accentMonochromeLight = Color(0xFF18181B);
  static const Color accentMonochromeDark = Color(0xFFF4F4F5);
  static const Color accentViolet = accentMonochromeLight;

  // Dark Mode Palette (charcoal / near-black + elevated grays + crisp white)
  static const Color darkBackground = Color(0xFF0A0A0B);
  static const Color darkChatListSurface = Color(0xFF161618);
  static const Color darkSurfaceContainerHigh = Color(0xFF222225);
  static const Color darkSurfaceContainerHighest = Color(0xFF2C2C30);
  static const Color darkModalSurface = Color(0xFF1E1E22);
  static const Color darkModalBorder = Color(0xFF3F3F46);
  static const Color darkTextPrimary = Color(0xFFFFFFFF);
  static const Color darkTextSecondary = Color(0xFFA1A1AA);
  static const Color darkDivider = Color(0xFF27272A);
  static const Color darkScrim = Color(0xB8000000);

  // Light Mode Palette (pure white + soft light grays + deep black / dark gray)
  static const Color lightBackground = Color(0xFFFFFFFF);
  static const Color lightChatListSurface = Color(0xFFF4F4F5);
  static const Color lightSurfaceContainerHigh = Color(0xFFEBEBED);
  static const Color lightSurfaceContainerHighest = Color(0xFFE4E4E7);
  static const Color lightModalSurface = Color(0xFFFFFFFF);
  static const Color lightModalBorder = Color(0xFFD4D4D8);
  static const Color lightTextPrimary = Color(0xFF09090B);
  static const Color lightTextSecondary = Color(0xFF52525B);
  static const Color lightDivider = Color(0xFFE4E4E7);
  static const Color lightScrim = Color(0x8A000000);

  // Core Semantic Mappings
  static const Color baseScreen = darkBackground;
  static const Color persistentBar = darkChatListSurface;
  static const Color interactiveContainer = darkSurfaceContainerHigh;
  static const Color interactiveFocus = accentMonochromeLight;
  static const Color textSecondary = darkTextSecondary;
  static const Color accentHighlight = accentMonochromeDark;
  static const Color textPrimary = darkTextPrimary;

  // Backgrounds
  static const Color mainBackground = darkBackground;
  static const Color secondaryBackground = darkChatListSurface;

  // Brand
  static const Color primaryBrand = accentMonochromeLight;
  static const Color primaryLight = Color(0xFF52525B);

  // Messaging Bubbles (Monochrome)
  static const Color outgoingMessageDark = Color(0xFF27272A);
  static const Color incomingMessageDark = Color(0xFF161618);
  static const Color outgoingMessageLight = Color(0xFF18181B);
  static const Color incomingMessageLight = Color(0xFFF4F4F5);
  static const Color outgoingMessage = outgoingMessageDark;
  static const Color incomingMessage = incomingMessageDark;

  // Text
  static const Color userText = textPrimary;
  static const Color secondaryText = textSecondary;

  // Semantic Status Tokens
  static const Color accent = accentMonochromeLight;
  static const Color onlineSuccess = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color errorFailed = Color(0xFFEF4444);
  static const Color infoLinks = Color(0xFFA1A1AA);

  // Borders/Dividers
  static const Color divider = darkDivider;

  // Legacy mappings
  static const Color primary = primaryBrand;
  static const Color secondary = primaryLight;
  static const Color background = mainBackground;
  static const Color card = secondaryBackground;
  static const Color text = userText;
  static const Color white = Colors.white;
  static const Color black = Colors.black;
  static const Color grey = secondaryText;
  static const Color blueDefault = primaryBrand;

  // Theme-aware helpers
  static Color primaryBg(bool isDark) =>
      isDark ? darkBackground : lightBackground;
  static Color surfaceCard(bool isDark) =>
      isDark ? darkChatListSurface : lightChatListSurface;
  static Color elevatedSurface(bool isDark) =>
      isDark ? darkSurfaceContainerHigh : lightSurfaceContainerHigh;
  static Color textMain(bool isDark) =>
      isDark ? darkTextPrimary : lightTextPrimary;
  static Color textMuted(bool isDark) =>
      isDark ? darkTextSecondary : lightTextSecondary;
  static Color dividerColor(bool isDark) => isDark ? darkDivider : lightDivider;

  // Modal / Pop-up / Overlay tokens
  static Color modalSurface(bool isDark) =>
      isDark ? darkModalSurface : lightModalSurface;
  static Color modalBorder(bool isDark) =>
      isDark ? darkModalBorder : lightModalBorder;
  static Color modalScrim(bool isDark) => isDark ? darkScrim : lightScrim;

  static BoxDecoration modalDecoration(
    BuildContext context, {
    double borderRadius = 20,
    Color? surfaceOverride,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      color: surfaceOverride ?? modalSurface(isDark),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: modalBorder(isDark), width: 1.25),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.18),
          blurRadius: 24,
          spreadRadius: 1,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }
}
