import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../controller/thl_player_controller.dart';
import '../models/thl_player_enums.dart';
import '../models/thl_player_state.dart';
import '../models/thl_player_theme.dart';
import 'thl_control_sheets.dart';
import 'thl_formatters.dart';
import 'thl_fullscreen_page.dart';
import 'thl_liquid_glass.dart';

/// Complete Flutter-rendered Liquid Glass playback controller overlay for
/// [THLVideoView].
class THLVideoControls extends StatefulWidget {
  const THLVideoControls({
    super.key,
    required this.controller,
    this.title,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.onBack,
    this.onSnapshotCaptured,
    this.showAdvancedButton = true,
    this.showDebugButton = true,
    this.isDebugOverlayVisible = false,
    this.onToggleDebugOverlay,
    this.theme,
    this.accentColor,
    this.autoHideDelay = const Duration(seconds: 4),
  });

  final THLPlayerController controller;
  final String? title;
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onBack;
  final ValueChanged<Uint8List>? onSnapshotCaptured;
  final bool showAdvancedButton;
  final bool showDebugButton;
  final bool isDebugOverlayVisible;
  final VoidCallback? onToggleDebugOverlay;
  final THLPlayerTheme? theme;
  final Color? accentColor;
  final Duration autoHideDelay;

  @override
  State<THLVideoControls> createState() => _THLVideoControlsState();
}

enum _GestureMode { none, seek, volume, brightness }

class _THLVideoControlsState extends State<THLVideoControls> {
  bool _visible = true;
  bool _locked = false;
  Timer? _hideTimer;

  // Seek slider dragging state
  bool _isDraggingSlider = false;
  double _dragSliderValue = 0.0;

  // Touch drag gestures state
  _GestureMode _gestureMode = _GestureMode.none;
  double _gestureStartX = 0.0;
  double _gestureStartY = 0.0;
  Duration _gestureSeekTarget = Duration.zero;
  Duration _gestureSeekOrigin = Duration.zero;
  double _gestureOriginVolume = 1.0;
  double _virtualBrightness = 1.0;
  double _gestureOriginBrightness = 1.0;

  @override
  void initState() {
    super.initState();
    _restartHideTimer();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _restartHideTimer() {
    _hideTimer?.cancel();
    if (!_visible) return;
    _hideTimer = Timer(widget.autoHideDelay, () {
      if (!mounted) return;
      if (widget.controller.value.isPlaying && !_isDraggingSlider) {
        setState(() => _visible = false);
      }
    });
  }

  void _toggleControlsVisibility() {
    setState(() => _visible = !_visible);
    if (_visible) {
      _restartHideTimer();
    } else {
      _hideTimer?.cancel();
    }
  }

  void _handleFullscreenTap() {
    if (widget.onToggleFullscreen != null) {
      widget.onToggleFullscreen!();
      return;
    }
    pushTHLFullscreenPlayer(
      context: context,
      controller: widget.controller,
      title: widget.title,
      theme: widget.theme,
      accentColor: widget.accentColor,
      showDebugOverlay: widget.isDebugOverlayVisible,
    );
  }

  Future<void> _handleSnapshot(ResolvedTHLPlayerTheme resolved) async {
    final bytes = await widget.controller.takeSnapshot();
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前暂无可截取的视频帧')),
      );
      return;
    }
    if (widget.onSnapshotCaptured != null) {
      widget.onSnapshotCaptured!(bytes);
      return;
    }
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: THLLiquidGlassContainer(
          theme: resolved,
          borderRadius: BorderRadius.circular(20),
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '视频截图预览',
                style: TextStyle(
                  color: resolved.foregroundColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: resolved.accentColor,
                ),
                onPressed: () => Navigator.of(dlgCtx).pop(),
                child: const Text('关闭'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolved = THLPlayerTheme.resolve(
      context,
      theme: widget.theme,
      accentColor: widget.accentColor,
    );

    return ValueListenableBuilder<THLPlayerValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        return MouseRegion(
          onHover: (_) {
            if (!_visible) {
              setState(() => _visible = true);
            }
            _restartHideTimer();
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Virtual brightness dimmer overlay
              if (_virtualBrightness < 0.99)
                IgnorePointer(
                  child: Container(
                    color: Colors.black.withValues(
                      alpha: (1.0 - _virtualBrightness).clamp(0.0, 0.75),
                    ),
                  ),
                ),

              // Main gesture surface
              _buildGestureDetector(value),

              // Center status indicators (buffering / error / gesture HUD / pause icon)
              _buildCenterIndicators(value, resolved),

              // Top & Bottom Liquid Glass control bars
              if (!_locked) ...[
                _buildTopBar(value, resolved),
                _buildBottomBar(value, resolved),
              ] else if (_visible) ...[
                _buildLockOnlyButton(resolved),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildGestureDetector(THLPlayerValue value) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _toggleControlsVisibility,
      onDoubleTap: _locked ? null : () => widget.controller.togglePlayPause(),
      onHorizontalDragStart: _locked
          ? null
          : (details) {
              if (value.duration <= Duration.zero) return;
              _gestureMode = _GestureMode.seek;
              _gestureStartX = details.localPosition.dx;
              _gestureSeekOrigin = value.position;
              _gestureSeekTarget = value.position;
              setState(() {});
            },
      onHorizontalDragUpdate: _locked
          ? null
          : (details) {
              if (_gestureMode != _GestureMode.seek) return;
              final width = context.size?.width ?? 400;
              final dx = details.localPosition.dx - _gestureStartX;
              final deltaSec = (dx / width) * 90.0;
              final targetMs = (_gestureSeekOrigin.inMilliseconds +
                      (deltaSec * 1000).round())
                  .clamp(0, value.duration.inMilliseconds);
              setState(() {
                _gestureSeekTarget = Duration(milliseconds: targetMs);
              });
            },
      onHorizontalDragEnd: _locked
          ? null
          : (_) {
              if (_gestureMode == _GestureMode.seek) {
                widget.controller.seekTo(_gestureSeekTarget, accurate: true);
              }
              setState(() => _gestureMode = _GestureMode.none);
            },
      onVerticalDragStart: _locked
          ? null
          : (details) {
              final width = context.size?.width ?? 400;
              _gestureStartY = details.localPosition.dy;
              if (details.localPosition.dx < width * 0.5) {
                _gestureMode = _GestureMode.brightness;
                _gestureOriginBrightness = _virtualBrightness;
              } else {
                _gestureMode = _GestureMode.volume;
                _gestureOriginVolume = value.volume;
              }
              setState(() {});
            },
      onVerticalDragUpdate: _locked
          ? null
          : (details) {
              if (_gestureMode != _GestureMode.volume &&
                  _gestureMode != _GestureMode.brightness) {
                return;
              }
              final height = context.size?.height ?? 300;
              final dy = _gestureStartY - details.localPosition.dy;
              final delta = dy / (height * 0.65);
              if (_gestureMode == _GestureMode.volume) {
                widget.controller.setVolume(
                  (_gestureOriginVolume + delta).clamp(0.0, 1.0),
                );
              } else {
                setState(() {
                  _virtualBrightness =
                      (_gestureOriginBrightness + delta).clamp(0.25, 1.0);
                });
              }
            },
      onVerticalDragEnd: _locked
          ? null
          : (_) => setState(() => _gestureMode = _GestureMode.none),
    );
  }

  Widget _buildCenterIndicators(
    THLPlayerValue value,
    ResolvedTHLPlayerTheme resolved,
  ) {
    if (value.hasError) {
      return Center(
        child: THLLiquidGlassContainer(
          theme: resolved,
          borderRadius: BorderRadius.circular(18),
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: Colors.redAccent,
                size: 36,
              ),
              const SizedBox(height: 8),
              Text(
                value.errorMessage ?? '播放失败',
                textAlign: TextAlign.center,
                style: TextStyle(color: resolved.foregroundColor, fontSize: 13),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: resolved.accentColor,
                  foregroundColor: Colors.white,
                ),
                onPressed: widget.controller.retry,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('重试播放'),
              ),
            ],
          ),
        ),
      );
    }

    if (_gestureMode != _GestureMode.none) {
      return IgnorePointer(
        child: Center(
          child: THLLiquidGlassContainer(
            theme: resolved,
            borderRadius: BorderRadius.circular(16),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            child: _buildGestureHud(value, resolved),
          ),
        ),
      );
    }

    if (value.isBuffering) {
      return IgnorePointer(
        child: Center(
          child: THLLiquidGlassContainer(
            theme: resolved,
            borderRadius: BorderRadius.circular(16),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.8,
                    color: resolved.accentColor,
                  ),
                ),
                if (value.bufferingProgress > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    '缓冲中 ${value.bufferingProgress}%',
                    style: TextStyle(
                      color: resolved.secondaryForegroundColor,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    if (!value.isPlaying && value.isInitialized && _visible && !_locked) {
      return Center(
        child: THLLiquidGlassContainer(
          theme: resolved,
          borderRadius: BorderRadius.circular(42),
          tintOpacityMultiplier: 0.9,
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                widget.controller.play();
                _restartHideTimer();
              },
              child: Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      resolved.accentColor.withValues(alpha: 0.25),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: resolved.foregroundColor,
                  size: 40,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildGestureHud(
    THLPlayerValue value,
    ResolvedTHLPlayerTheme resolved,
  ) {
    switch (_gestureMode) {
      case _GestureMode.seek:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.fast_forward_rounded, color: resolved.accentColor, size: 22),
            const SizedBox(width: 8),
            Text(
              '${THLFormatters.formatDuration(_gestureSeekTarget)} / '
              '${THLFormatters.formatDuration(value.duration)}',
              style: TextStyle(
                color: resolved.foregroundColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      case _GestureMode.volume:
        final pct = (value.volume * 100).round();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              pct == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
              color: resolved.accentColor,
              size: 22,
            ),
            const SizedBox(width: 8),
            Text(
              '音量 $pct%',
              style: TextStyle(color: resolved.foregroundColor, fontSize: 14),
            ),
          ],
        );
      case _GestureMode.brightness:
        final pct = (_virtualBrightness * 100).round();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.brightness_6_rounded, color: resolved.accentColor, size: 22),
            const SizedBox(width: 8),
            Text(
              '画面亮度 $pct%',
              style: TextStyle(color: resolved.foregroundColor, fontSize: 14),
            ),
          ],
        );
      case _GestureMode.none:
        return const SizedBox.shrink();
    }
  }

  Widget _buildTopBar(
    THLPlayerValue value,
    ResolvedTHLPlayerTheme resolved,
  ) {
    final hasBack = widget.isFullscreen || widget.onBack != null;
    final hasTitle = widget.title != null && widget.title!.trim().isNotEmpty;
    final hasResolution = value.videoWidth > 0 && value.videoHeight > 0;
    final showLeftCapsule = hasBack || hasTitle || hasResolution;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !_visible,
        child: AnimatedOpacity(
          opacity: _visible ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 220),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Row(
                children: [
                  if (showLeftCapsule)
                    Flexible(
                      child: THLLiquidGlassContainer(
                        theme: resolved,
                        borderRadius: BorderRadius.circular(22),
                        padding: EdgeInsets.fromLTRB(
                          hasBack ? 4 : 10,
                          4,
                          hasResolution ? 6 : 10,
                          4,
                        ),
                        tintOpacityMultiplier: 0.92,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (hasBack)
                              IconButton(
                                constraints: const BoxConstraints(
                                  minWidth: 30,
                                  minHeight: 30,
                                ),
                                padding: EdgeInsets.zero,
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.arrow_back_ios_new_rounded,
                                  color: resolved.foregroundColor,
                                  size: 17,
                                ),
                                onPressed: widget.onBack ?? _handleFullscreenTap,
                              ),
                            if (hasTitle)
                              Flexible(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    left: hasBack ? 2 : 0,
                                    right: hasResolution ? 6 : 2,
                                  ),
                                  child: Text(
                                    widget.title!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: resolved.foregroundColor,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            if (hasResolution)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: resolved.accentColor
                                      .withValues(alpha: 0.24),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: resolved.accentColor
                                        .withValues(alpha: 0.55),
                                    width: 0.7,
                                  ),
                                ),
                                child: Text(
                                  '${value.videoHeight}p',
                                  style: TextStyle(
                                    color: resolved.foregroundColor,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  if (showLeftCapsule) const SizedBox(width: 8) else const Spacer(),
                  if (showLeftCapsule) const Spacer(),
                  THLLiquidGlassContainer(
                    theme: resolved,
                    borderRadius: BorderRadius.circular(22),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 3,
                    ),
                    tintOpacityMultiplier: 0.92,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.showDebugButton &&
                            widget.onToggleDebugOverlay != null)
                          _GlassIconAction(
                            tooltip: '调试监视器',
                            icon: Icons.monitor_heart_outlined,
                            color: resolved.foregroundColor,
                            active: widget.isDebugOverlayVisible,
                            accentColor: resolved.accentColor,
                            onPressed: () {
                              widget.onToggleDebugOverlay!();
                              _restartHideTimer();
                            },
                          ),
                        _GlassIconAction(
                          tooltip: '截图',
                          icon: Icons.camera_alt_outlined,
                          color: resolved.foregroundColor,
                          onPressed: () => _handleSnapshot(resolved),
                        ),
                        _GlassIconAction(
                          tooltip: '锁定屏幕',
                          icon: Icons.lock_open_rounded,
                          color: resolved.foregroundColor,
                          onPressed: () {
                            setState(() => _locked = true);
                            _restartHideTimer();
                          },
                        ),
                        if (widget.showAdvancedButton)
                          _GlassIconAction(
                            tooltip: '高阶功能面板',
                            icon: Icons.tune_rounded,
                            color: resolved.foregroundColor,
                            onPressed: () {
                              _hideTimer?.cancel();
                              showTHLAdvancedPanelSheet(
                                context: context,
                                controller: widget.controller,
                                theme: widget.theme,
                                accentColor: widget.accentColor,
                              ).whenComplete(_restartHideTimer);
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLockOnlyButton(ResolvedTHLPlayerTheme resolved) {
    return Positioned(
      left: 14,
      top: 0,
      bottom: 0,
      child: Center(
        child: THLLiquidGlassContainer(
          theme: resolved,
          borderRadius: BorderRadius.circular(26),
          child: IconButton(
            tooltip: '解锁控制栏',
            icon: Icon(Icons.lock_rounded, color: resolved.accentColor),
            onPressed: () {
              setState(() {
                _locked = false;
                _visible = true;
              });
              _restartHideTimer();
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar(
    THLPlayerValue value,
    ResolvedTHLPlayerTheme resolved,
  ) {
    final totalMs = value.duration.inMilliseconds.toDouble();
    final posMs = value.position.inMilliseconds
        .toDouble()
        .clamp(0.0, totalMs > 0 ? totalMs : 0.0);
    final bufRatio = totalMs > 0
        ? (value.buffered.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final sliderValue = _isDraggingSlider ? _dragSliderValue : posMs;
    final displayPosition = _isDraggingSlider
        ? Duration(milliseconds: _dragSliderValue.round())
        : value.position;

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        ignoring: !_visible,
        child: AnimatedOpacity(
          opacity: _visible ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 220),
          child: SafeArea(
            top: false,
            child: THLLiquidGlassContainer(
              theme: resolved,
              margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              borderRadius: BorderRadius.circular(resolved.controlRadius),
              tintOpacityMultiplier: 0.96,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Progress slider with buffered indicator
                  SizedBox(
                    height: 24,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: bufRatio,
                              minHeight: 3,
                              backgroundColor: resolved.inactiveTrackColor,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                resolved.bufferedTrackColor,
                              ),
                            ),
                          ),
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3.2,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6.5,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 13,
                            ),
                            activeTrackColor: resolved.accentColor,
                            overlayColor:
                                resolved.accentColor.withValues(alpha: 0.24),
                            inactiveTrackColor: Colors.transparent,
                            thumbColor: resolved.foregroundColor,
                          ),
                          child: Slider(
                            value: totalMs > 0
                                ? sliderValue.clamp(0.0, totalMs)
                                : 0.0,
                            min: 0.0,
                            max: totalMs > 0 ? totalMs : 1.0,
                            onChangeStart: totalMs <= 0
                                ? null
                                : (v) {
                                    _hideTimer?.cancel();
                                    setState(() {
                                      _isDraggingSlider = true;
                                      _dragSliderValue = v;
                                    });
                                  },
                            onChanged: totalMs <= 0
                                ? null
                                : (v) => setState(() => _dragSliderValue = v),
                            onChangeEnd: totalMs <= 0
                                ? null
                                : (v) {
                                    setState(() => _isDraggingSlider = false);
                                    widget.controller.seekTo(
                                      Duration(milliseconds: v.round()),
                                      accurate: true,
                                    );
                                    _restartHideTimer();
                                  },
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Action row
                  Row(
                    children: [
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          value.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: resolved.foregroundColor,
                          size: 23,
                        ),
                        onPressed: () {
                          widget.controller.togglePlayPause();
                          _restartHideTimer();
                        },
                      ),
                      Expanded(
                        child: Text(
                          '${THLFormatters.formatDuration(displayPosition)} / '
                          '${THLFormatters.formatDuration(value.duration)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: resolved.foregroundColor,
                            fontSize: 11.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      THLLiquidGlassPill(
                        theme: resolved,
                        label: '${value.speed}x',
                        highlighted: (value.speed - 1.0).abs() > 0.01,
                        onTap: () {
                          _hideTimer?.cancel();
                          showTHLOptionPickerSheet<double>(
                            context: context,
                            title: '播放倍速',
                            options: const [
                              (0.5, '0.5x'),
                              (0.75, '0.75x'),
                              (1.0, '1.0x (正常)'),
                              (1.25, '1.25x'),
                              (1.5, '1.5x'),
                              (2.0, '2.0x'),
                              (3.0, '3.0x'),
                            ],
                            selectedValue: value.speed,
                            onSelected: widget.controller.setSpeed,
                            theme: widget.theme,
                            accentColor: widget.accentColor,
                          ).whenComplete(_restartHideTimer);
                        },
                      ),
                      const SizedBox(width: 4),
                      THLLiquidGlassPill(
                        theme: resolved,
                        label: '轨道',
                        onTap: () {
                          _hideTimer?.cancel();
                          showTHLTrackSelectorSheet(
                            context: context,
                            controller: widget.controller,
                            theme: widget.theme,
                            accentColor: widget.accentColor,
                          ).whenComplete(_restartHideTimer);
                        },
                      ),
                      const SizedBox(width: 4),
                      THLLiquidGlassPill(
                        theme: resolved,
                        label: value.fitMode.label,
                        highlighted: value.fitMode != THLBoxFitMode.contain,
                        onTap: () {
                          _hideTimer?.cancel();
                          showTHLOptionPickerSheet<THLBoxFitMode>(
                            context: context,
                            title: '画面填充比例',
                            options: THLBoxFitMode.values
                                .map((m) => (m, m.label))
                                .toList(),
                            selectedValue: value.fitMode,
                            onSelected: widget.controller.setFitMode,
                            theme: widget.theme,
                            accentColor: widget.accentColor,
                          ).whenComplete(_restartHideTimer);
                        },
                      ),
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          widget.isFullscreen
                              ? Icons.fullscreen_exit_rounded
                              : Icons.fullscreen_rounded,
                          color: resolved.foregroundColor,
                          size: 21,
                        ),
                        onPressed: _handleFullscreenTap,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassIconAction extends StatelessWidget {
  const _GlassIconAction({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
    this.active = false,
    this.accentColor,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;
  final bool active;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final child = IconButton(
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, color: color, size: 19),
      onPressed: onPressed,
    );
    if (!active || accentColor == null) return child;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: accentColor!.withValues(alpha: 0.36),
        shape: BoxShape.circle,
        border: Border.all(
          color: accentColor!.withValues(alpha: 0.85),
          width: 0.8,
        ),
      ),
      child: child,
    );
  }
}
