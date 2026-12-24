import 'package:flutter/material.dart';

class AppColors {
  // Vibrant Violet Accent
  static const Color accentViolet = Color(0xFF8B5CF6);

  // Dark Mode Palette
  static const Color darkBackground = Color(0xFF0F172A);
  static const Color darkChatListSurface = Color(0xFF1E293B);
  static const Color darkSurfaceContainerHigh = Color(0xFF334155);
  static const Color darkSurfaceContainerHighest = Color(0xFF475569);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkDivider = Color(0xFF334155);

  // Light Mode Palette
  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color lightChatListSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceContainerHigh = Color(0xFFF1F5F9);
  static const Color lightSurfaceContainerHighest = Color(0xFFE2E8F0);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF64748B);
  static const Color lightDivider = Color(0xFFE2E8F0);

  // Cuqter Core Palette mappings
  static const Color baseScreen = darkBackground; // #0F172A
  static const Color persistentBar = darkChatListSurface; // #1E293B
  static const Color interactiveContainer = darkSurfaceContainerHigh; // #334155
  static const Color interactiveFocus = accentViolet; // #8B5CF6
  static const Color textSecondary = darkTextSecondary; // #94A3B8
  static const Color accentHighlight = accentViolet; // #8B5CF6
  static const Color textPrimary = darkTextPrimary; // #F8FAFC

  // Backgrounds
  static const Color mainBackground = darkBackground;
  static const Color secondaryBackground = darkChatListSurface;

  // Brand
  static const Color primaryBrand = accentViolet;
  static const Color primaryLight = Color(0xFFA78BFA);

  // Messaging
  static const Color outgoingMessage = accentViolet; // #8B5CF6
  static const Color incomingMessage = darkChatListSurface; // #1E293B

  // Text
  static const Color userText = textPrimary;
  static const Color secondaryText = textSecondary;

  // Accent & States
  static const Color accent = accentViolet; // #8B5CF6
  static const Color onlineSuccess = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color errorFailed = Color(0xFFEF4444);
  static const Color infoLinks = Color(0xFFA78BFA);

  // Borders/Dividers
  static const Color divider = darkDivider;

  // Legacy mappings to prevent build errors
  static const Color primary = primaryBrand;
  static const Color secondary = primaryLight;
  static const Color background = mainBackground;
  static const Color card = secondaryBackground;
  static const Color text = userText;
  static const Color white = Colors.white;
  static const Color black = Colors.black;
  static const Color grey = secondaryText;
  static const Color blueDefault = primaryBrand;
}
