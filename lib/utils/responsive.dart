import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Density-independent (`dp`) and scale-independent (`sp`) sizing helpers
/// plus responsive layout breakpoints and relative sizing utilities.
///
/// In Flutter, logical pixels already correspond to density-independent pixels
/// (`dp`), and `Text` widgets automatically apply `MediaQuery.textScalerOf(context)`
/// (scale-independent pixels / `sp`). These helpers gently normalize baseline
/// dimensions across very narrow phones (320dp–360dp), standard phones (~390dp),
/// and large screens (tablets/desktop) without double-scaling text or producing
/// oversized elements on wide displays.
class Responsive {
  Responsive._();

  static const double _baselineWidth = 390.0;
  static const double compactBreakpoint = 360.0;
  static const double tabletBreakpoint = 640.0;
  static const double desktopBreakpoint = 960.0;

  /// Gentle viewport scale factor anchored on a 390dp phone shortestSide.
  /// Clamped so small phones shrink slightly to avoid clipping while tablets
  /// and desktops keep crisp, non-oversized proportions.
  static double _dimensionScale(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final shortest = math.min(size.width, size.height);
    if (shortest <= 0) return 1.0;
    return (shortest / _baselineWidth).clamp(0.86, 1.10);
  }

  /// Gentle text scale multiplier for base `sp` sizes.
  /// Flutter's `Text` multiplies `fontSize` by `MediaQuery.textScalerOf(context)`
  /// automatically, so this only adjusts the base size for compact/wide screens.
  static double _textBaseScale(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final shortest = math.min(size.width, size.height);
    if (shortest <= 0) return 1.0;
    return (shortest / _baselineWidth).clamp(0.90, 1.08);
  }

  /// Density-independent dimension (`dp`) normalized for the current viewport.
  static double dp(BuildContext context, double value) {
    return value * _dimensionScale(context);
  }

  /// Scale-independent text size (`sp`) adapted to viewport width.
  /// Let `Text` apply `MediaQuery.textScalerOf(context)` once; do not multiply
  /// again by `textScaler` here.
  static double sp(BuildContext context, double value) {
    return value * _textBaseScale(context);
  }

  /// Relative width as a fraction (`0.0`–`1.0`) of the window width.
  static double wp(BuildContext context, double fraction) {
    return MediaQuery.sizeOf(context).width * fraction;
  }

  /// Relative height as a fraction (`0.0`–`1.0`) of the window height.
  static double hp(BuildContext context, double fraction) {
    return MediaQuery.sizeOf(context).height * fraction;
  }

  /// Clamps `TextScaler` for tight UI chrome (badges, nav labels, pills)
  /// so accessibility scaling remains readable without clipping.
  static TextScaler clampedTextScaler(
    BuildContext context, {
    double minScale = 0.85,
    double maxScale = 1.20,
  }) {
    return MediaQuery.textScalerOf(
      context,
    ).clamp(minScaleFactor: minScale, maxScaleFactor: maxScale);
  }

  /// Relative chat message bubble max width (78% of available width, capped
  /// at 520dp on wide desktop/tablet panes for comfortable reading).
  static double bubbleMaxWidth(BuildContext context, double availableWidth) {
    if (availableWidth <= 0) return 260.0;
    final double ratio = availableWidth >= tabletBreakpoint ? 0.68 : 0.78;
    return math.min(availableWidth * ratio, 520.0);
  }

  /// Responsive dialog constraints that never overflow small viewports.
  static BoxConstraints dialogConstraints(
    BuildContext context, {
    double maxWidth = 420.0,
    double maxHeightFraction = 0.85,
  }) {
    final size = MediaQuery.sizeOf(context);
    return BoxConstraints(
      maxWidth: math.min(maxWidth, size.width * 0.92),
      maxHeight: size.height * maxHeightFraction,
    );
  }
}

/// Concise `BuildContext` extensions for `dp`, `sp`, and responsive helpers.
extension ResponsiveContext on BuildContext {
  double dp(double value) => Responsive.dp(this, value);
  double sp(double value) => Responsive.sp(this, value);
  double wp(double fraction) => Responsive.wp(this, fraction);
  double hp(double fraction) => Responsive.hp(this, fraction);

  bool get isCompactScreen =>
      MediaQuery.sizeOf(this).width < Responsive.compactBreakpoint;
  bool get isTabletOrWider =>
      MediaQuery.sizeOf(this).width >= Responsive.tabletBreakpoint;
  bool get isDesktopWidth =>
      MediaQuery.sizeOf(this).width >= Responsive.desktopBreakpoint;

  TextScaler clampedTextScaler({
    double minScale = 0.85,
    double maxScale = 1.20,
  }) => Responsive.clampedTextScaler(
    this,
    minScale: minScale,
    maxScale: maxScale,
  );
}
