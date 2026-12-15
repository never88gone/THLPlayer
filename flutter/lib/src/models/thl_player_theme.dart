import 'package:flutter/material.dart';

/// Visual theme configuration for [THLVideoView], [THLVideoControls],
/// [THLDebugOverlay], and control sheets.
class THLPlayerTheme {
  const THLPlayerTheme({
    this.accentColor,
    this.enableLiquidGlass = true,
    this.glassBlurSigma = 22.0,
    this.glassTintColor,
    this.glassBorderColor,
    this.foregroundColor = Colors.white,
    this.secondaryForegroundColor = Colors.white70,
    this.bufferedTrackColor = const Color(0x73FFFFFF),
    this.inactiveTrackColor = const Color(0x33FFFFFF),
    this.controlRadius = 18.0,
    this.sheetRadius = 24.0,
  });

  /// Primary accent color applied to active progress, sliders, chips, switches,
  /// and focused icons. Defaults to `Theme.of(context).colorScheme.primary`.
  final Color? accentColor;

  /// Enables Apple-style Liquid Glass blur & specular border across overlays.
  final bool enableLiquidGlass;

  /// Gaussian blur sigma used when [enableLiquidGlass] is enabled.
  final double glassBlurSigma;

  /// Base translucent tint for glass surfaces.
  final Color? glassTintColor;

  /// Specular border color for glass surfaces.
  final Color? glassBorderColor;

  /// Primary text and icon color.
  final Color foregroundColor;

  /// Muted text and secondary label color.
  final Color secondaryForegroundColor;

  /// Buffered progress bar color.
  final Color bufferedTrackColor;

  /// Unplayed track color.
  final Color inactiveTrackColor;

  /// Border radius for floating control bars and debug HUD cards.
  final double controlRadius;

  /// Border radius for modal control sheets and drawers.
  final double sheetRadius;

  /// Resolves an effective [THLPlayerTheme] against [BuildContext] and an
  /// optional quick [accentColor] override.
  static ResolvedTHLPlayerTheme resolve(
    BuildContext context, {
    THLPlayerTheme? theme,
    Color? accentColor,
  }) {
    final base = theme ?? const THLPlayerTheme();
    final effectiveAccent = accentColor ??
        base.accentColor ??
        Theme.of(context).colorScheme.primary;
    return ResolvedTHLPlayerTheme(
      accentColor: effectiveAccent,
      enableLiquidGlass: base.enableLiquidGlass,
      glassBlurSigma: base.glassBlurSigma,
      glassTintColor: base.glassTintColor ?? const Color(0x7010141D),
      glassBorderColor: base.glassBorderColor ?? const Color(0x3DFFFFFF),
      foregroundColor: base.foregroundColor,
      secondaryForegroundColor: base.secondaryForegroundColor,
      bufferedTrackColor: base.bufferedTrackColor,
      inactiveTrackColor: base.inactiveTrackColor,
      controlRadius: base.controlRadius,
      sheetRadius: base.sheetRadius,
    );
  }

  THLPlayerTheme copyWith({
    Color? accentColor,
    bool? enableLiquidGlass,
    double? glassBlurSigma,
    Color? glassTintColor,
    Color? glassBorderColor,
    Color? foregroundColor,
    Color? secondaryForegroundColor,
    Color? bufferedTrackColor,
    Color? inactiveTrackColor,
    double? controlRadius,
    double? sheetRadius,
  }) {
    return THLPlayerTheme(
      accentColor: accentColor ?? this.accentColor,
      enableLiquidGlass: enableLiquidGlass ?? this.enableLiquidGlass,
      glassBlurSigma: glassBlurSigma ?? this.glassBlurSigma,
      glassTintColor: glassTintColor ?? this.glassTintColor,
      glassBorderColor: glassBorderColor ?? this.glassBorderColor,
      foregroundColor: foregroundColor ?? this.foregroundColor,
      secondaryForegroundColor:
          secondaryForegroundColor ?? this.secondaryForegroundColor,
      bufferedTrackColor: bufferedTrackColor ?? this.bufferedTrackColor,
      inactiveTrackColor: inactiveTrackColor ?? this.inactiveTrackColor,
      controlRadius: controlRadius ?? this.controlRadius,
      sheetRadius: sheetRadius ?? this.sheetRadius,
    );
  }
}

/// Concrete resolved theme values with non-null accent and glass colors.
class ResolvedTHLPlayerTheme {
  const ResolvedTHLPlayerTheme({
    required this.accentColor,
    required this.enableLiquidGlass,
    required this.glassBlurSigma,
    required this.glassTintColor,
    required this.glassBorderColor,
    required this.foregroundColor,
    required this.secondaryForegroundColor,
    required this.bufferedTrackColor,
    required this.inactiveTrackColor,
    required this.controlRadius,
    required this.sheetRadius,
  });

  final Color accentColor;
  final bool enableLiquidGlass;
  final double glassBlurSigma;
  final Color glassTintColor;
  final Color glassBorderColor;
  final Color foregroundColor;
  final Color secondaryForegroundColor;
  final Color bufferedTrackColor;
  final Color inactiveTrackColor;
  final double controlRadius;
  final double sheetRadius;
}
