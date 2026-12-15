import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../controller/thl_player_controller.dart';
import '../models/thl_player_enums.dart';
import '../models/thl_player_state.dart';
import '../models/thl_player_theme.dart';
import 'thl_debug_overlay.dart';
import 'thl_liquid_glass.dart';
import 'thl_video_controls.dart';

/// Builder signature for custom Flutter playback control overlays.
typedef THLControlsBuilder = Widget Function(
  BuildContext context,
  THLPlayerController controller,
);

/// Flutter video rendering view backed by native Texture + Flutter controller UI.
class THLVideoView extends StatefulWidget {
  const THLVideoView({
    super.key,
    required this.controller,
    this.title,
    this.showControls = true,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.onBack,
    this.controlsBuilder,
    this.backgroundColor = Colors.black,
    this.subtitleStyle,
    this.theme,
    this.accentColor,
    this.showDebugOverlay = false,
    this.showDebugButton = true,
    this.controlsAutoHideDelay = const Duration(seconds: 4),
  });

  final THLPlayerController controller;
  final String? title;
  final bool showControls;
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onBack;
  final THLControlsBuilder? controlsBuilder;
  final Color backgroundColor;
  final TextStyle? subtitleStyle;
  final THLPlayerTheme? theme;
  final Color? accentColor;
  final bool showDebugOverlay;
  final bool showDebugButton;
  final Duration controlsAutoHideDelay;

  @override
  State<THLVideoView> createState() => _THLVideoViewState();
}

class _THLVideoViewState extends State<THLVideoView> {
  late bool _debugOverlayVisible;

  @override
  void initState() {
    super.initState();
    _debugOverlayVisible = widget.showDebugOverlay;
  }

  @override
  void didUpdateWidget(covariant THLVideoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showDebugOverlay != widget.showDebugOverlay) {
      _debugOverlayVisible = widget.showDebugOverlay;
    }
  }

  @override
  Widget build(BuildContext context) {
    final resolved = THLPlayerTheme.resolve(
      context,
      theme: widget.theme,
      accentColor: widget.accentColor,
    );

    return ColoredBox(
      color: widget.backgroundColor,
      child: ValueListenableBuilder<THLPlayerValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) {
          return Stack(
            fit: StackFit.expand,
            children: [
              // Native Texture layer
              _buildVideoSurface(value),

              // Flutter TimedText / SRT / VTT subtitle overlay
              if (value.subtitleText.isNotEmpty)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: widget.showControls ? 76 : 20,
                  child: IgnorePointer(
                    child: Center(
                      child: THLLiquidGlassContainer(
                        theme: resolved,
                        borderRadius: BorderRadius.circular(10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        tintOpacityMultiplier: 0.95,
                        showShadow: false,
                        child: Text(
                          value.subtitleText,
                          textAlign: TextAlign.center,
                          style: widget.subtitleStyle ??
                              TextStyle(
                                color: resolved.foregroundColor,
                                fontSize: 15,
                                height: 1.35,
                                shadows: const [
                                  Shadow(
                                    color: Colors.black,
                                    blurRadius: 4,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Flutter-implemented Liquid Glass playback controls overlay
              if (widget.showControls)
                widget.controlsBuilder != null
                    ? widget.controlsBuilder!(context, widget.controller)
                    : THLVideoControls(
                        controller: widget.controller,
                        title: widget.title,
                        isFullscreen: widget.isFullscreen,
                        onToggleFullscreen: widget.onToggleFullscreen,
                        onBack: widget.onBack,
                        theme: widget.theme,
                        accentColor: widget.accentColor,
                        showDebugButton: widget.showDebugButton,
                        isDebugOverlayVisible: _debugOverlayVisible,
                        autoHideDelay: widget.controlsAutoHideDelay,
                        onToggleDebugOverlay: () {
                          setState(() {
                            _debugOverlayVisible = !_debugOverlayVisible;
                          });
                        },
                      ),

              // Liquid Glass real-time debug HUD overlay
              if (_debugOverlayVisible)
                Positioned(
                  top: widget.isFullscreen ? 62 : 52,
                  left: 10,
                  child: SafeArea(
                    bottom: false,
                    child: THLDebugOverlay(
                      controller: widget.controller,
                      theme: widget.theme,
                      accentColor: widget.accentColor,
                      onClose: () {
                        setState(() => _debugOverlayVisible = false);
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildVideoSurface(THLPlayerValue value) {
    final textureId = value.textureId;
    if (textureId == null || textureId < 0) {
      return const SizedBox.shrink();
    }

    final double rawW =
        value.videoWidth > 0 ? value.videoWidth.toDouble() : 16.0;
    final double rawH =
        value.videoHeight > 0 ? value.videoHeight.toDouble() : 9.0;

    final int quarterTurns = (value.rotationDegrees ~/ 90) % 4;
    final bool swapped = quarterTurns.isOdd;
    final double logicalRatio =
        swapped ? (rawH / rawW) : (rawW / rawH);

    final double targetRatio;
    final BoxFit boxFit;
    switch (value.fitMode) {
      case THLBoxFitMode.contain:
        targetRatio = logicalRatio;
        boxFit = BoxFit.contain;
        break;
      case THLBoxFitMode.cover:
        targetRatio = logicalRatio;
        boxFit = BoxFit.cover;
        break;
      case THLBoxFitMode.fill:
        return Texture(textureId: textureId);
      case THLBoxFitMode.ratio16x9:
        targetRatio = 16.0 / 9.0;
        boxFit = BoxFit.fill;
        break;
      case THLBoxFitMode.ratio4x3:
        targetRatio = 4.0 / 3.0;
        boxFit = BoxFit.fill;
        break;
    }

    Widget textureChild = SizedBox(
      width: math.max(1.0, rawW),
      height: math.max(1.0, rawH),
      child: Texture(textureId: textureId),
    );

    if (quarterTurns != 0) {
      textureChild = RotatedBox(
        quarterTurns: quarterTurns,
        child: textureChild,
      );
    }

    if (value.fitMode == THLBoxFitMode.ratio16x9 ||
        value.fitMode == THLBoxFitMode.ratio4x3) {
      return Center(
        child: AspectRatio(
          aspectRatio: targetRatio,
          child: FittedBox(
            fit: boxFit,
            clipBehavior: Clip.hardEdge,
            child: textureChild,
          ),
        ),
      );
    }

    return ClipRect(
      child: FittedBox(
        fit: boxFit,
        child: textureChild,
      ),
    );
  }
}
