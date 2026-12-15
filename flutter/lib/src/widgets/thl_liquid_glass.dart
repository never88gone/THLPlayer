import 'dart:ui';

import 'package:flutter/material.dart';

import '../models/thl_player_theme.dart';

/// Shared Liquid Glass surface with backdrop blur, subtle accent-tinted
/// translucency, top specular reflection, and soft elevation shadow.
class THLLiquidGlassContainer extends StatelessWidget {
  const THLLiquidGlassContainer({
    super.key,
    required this.theme,
    required this.child,
    this.borderRadius,
    this.padding,
    this.margin,
    this.tintOpacityMultiplier = 1.0,
    this.showShadow = true,
  });

  final ResolvedTHLPlayerTheme theme;
  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double tintOpacityMultiplier;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(theme.controlRadius);
    final baseAlpha =
        (theme.glassTintColor.a * tintOpacityMultiplier).clamp(0.15, 0.92);
    final tintedTop = Color.lerp(
      theme.glassTintColor.withValues(alpha: baseAlpha),
      theme.accentColor.withValues(alpha: baseAlpha),
      0.08,
    )!;
    final tintedBottom = theme.glassTintColor.withValues(
      alpha: (baseAlpha + 0.08).clamp(0.2, 0.95),
    );

    Widget surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.12),
            tintedTop,
            tintedBottom,
          ],
          stops: const [0.0, 0.28, 1.0],
        ),
        border: Border.all(
          color: theme.glassBorderColor,
          width: 0.9,
        ),
      ),
      child: child,
    );

    if (theme.enableLiquidGlass && theme.glassBlurSigma > 0) {
      surface = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: theme.glassBlurSigma,
            sigmaY: theme.glassBlurSigma,
          ),
          child: surface,
        ),
      );
    } else {
      surface = ClipRRect(
        borderRadius: radius,
        child: surface,
      );
    }

    if (showShadow) {
      surface = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.34),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: theme.accentColor.withValues(alpha: 0.08),
              blurRadius: 16,
              spreadRadius: -2,
            ),
          ],
        ),
        child: surface,
      );
    }

    if (margin != null) {
      return Padding(padding: margin!, child: surface);
    }
    return surface;
  }
}

/// Interactive Liquid Glass pill button used in video controls.
class THLLiquidGlassPill extends StatelessWidget {
  const THLLiquidGlassPill({
    super.key,
    required this.theme,
    required this.label,
    required this.onTap,
    this.icon,
    this.highlighted = false,
  });

  final ResolvedTHLPlayerTheme theme;
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final bgColor = highlighted
        ? theme.accentColor.withValues(alpha: 0.32)
        : Colors.white.withValues(alpha: 0.14);
    final borderColor = highlighted
        ? theme.accentColor.withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.24);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor, width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 12.5, color: theme.foregroundColor),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  color: theme.foregroundColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
