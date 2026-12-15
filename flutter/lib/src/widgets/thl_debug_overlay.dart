import 'dart:async';

import 'package:flutter/material.dart';

import '../controller/thl_player_controller.dart';
import '../models/thl_media_info.dart';
import '../models/thl_player_state.dart';
import '../models/thl_player_theme.dart';
import 'thl_formatters.dart';
import 'thl_liquid_glass.dart';

/// Floating Liquid Glass debug HUD overlay displaying live decoder, FPS,
/// resolution, buffer, and network throughput diagnostics.
class THLDebugOverlay extends StatefulWidget {
  const THLDebugOverlay({
    super.key,
    required this.controller,
    this.theme,
    this.accentColor,
    this.onClose,
  });

  final THLPlayerController controller;
  final THLPlayerTheme? theme;
  final Color? accentColor;
  final VoidCallback? onClose;

  @override
  State<THLDebugOverlay> createState() => _THLDebugOverlayState();
}

class _THLDebugOverlayState extends State<THLDebugOverlay> {
  THLPlayerStats _stats = const THLPlayerStats();
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _fetchStats();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _fetchStats(),
    );
  }

  Future<void> _fetchStats() async {
    final stats = await widget.controller.getStats();
    if (mounted) {
      setState(() => _stats = stats);
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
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
        final fpsStr = _stats.fpsInMeta > 0
            ? '${_stats.fpsAtOutput.toStringAsFixed(1)} / ${_stats.fpsInMeta.toStringAsFixed(1)}'
            : _stats.fpsAtOutput.toStringAsFixed(1);
        final resStr = value.videoWidth > 0
            ? '${value.videoWidth}x${value.videoHeight}'
            : '--';

        return THLLiquidGlassContainer(
          theme: resolved,
          borderRadius: BorderRadius.circular(14),
          padding: const EdgeInsets.fromLTRB(10, 7, 9, 8),
          tintOpacityMultiplier: 0.96,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 196, maxWidth: 256),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: resolved.accentColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: resolved.accentColor.withValues(alpha: 0.65),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '调试监视器',
                      style: TextStyle(
                        color: resolved.foregroundColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: resolved.accentColor.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: resolved.accentColor.withValues(alpha: 0.55),
                          width: 0.6,
                        ),
                      ),
                      child: Text(
                        _stats.isHardwareDecoding ? 'HW' : 'SW',
                        style: TextStyle(
                          color: resolved.foregroundColor,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (widget.onClose != null)
                      InkWell(
                        onTap: widget.onClose,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: resolved.secondaryForegroundColor,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Divider(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                const SizedBox(height: 4),
                _HudRow(
                  theme: resolved,
                  label: '分辨率',
                  value: '$resStr · ${value.speed}x',
                ),
                _HudRow(
                  theme: resolved,
                  label: '帧率 FPS',
                  value: fpsStr,
                ),
                _HudRow(
                  theme: resolved,
                  label: '丢帧率',
                  value:
                      '${(_stats.dropFrameRate * 100).toStringAsFixed(1)}% (${_stats.dropFrameCount})',
                ),
                _HudRow(
                  theme: resolved,
                  label: '解码器',
                  value: _stats.videoDecoder.isNotEmpty
                      ? _stats.videoDecoder
                      : (_stats.isHardwareDecoding ? 'Hardware' : 'Software'),
                ),
                _HudRow(
                  theme: resolved,
                  label: '码率 / 网速',
                  value:
                      '${THLFormatters.formatBitrate(_stats.bitrate)} · ${THLFormatters.formatBytesPerSec(_stats.tcpSpeed)}',
                ),
                _HudRow(
                  theme: resolved,
                  label: '反交错',
                  value: value.deinterlaceMode.label,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HudRow extends StatelessWidget {
  const _HudRow({
    required this.theme,
    required this.label,
    required this.value,
  });

  final ResolvedTHLPlayerTheme theme;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.2),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              color: theme.secondaryForegroundColor,
              fontSize: 10.5,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: theme.foregroundColor,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
