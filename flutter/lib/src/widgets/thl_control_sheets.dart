import 'dart:async';

import 'package:flutter/material.dart';

import '../controller/thl_player_controller.dart';
import '../models/thl_media_info.dart';
import '../models/thl_player_enums.dart';
import '../models/thl_player_state.dart';
import '../models/thl_player_theme.dart';
import '../models/thl_track_info.dart';
import 'thl_formatters.dart';
import 'thl_liquid_glass.dart';

/// Shows a Liquid Glass bottom sheet picker for generic options (speed, fit mode).
Future<void> showTHLOptionPickerSheet<T>({
  required BuildContext context,
  required String title,
  required List<(T value, String label)> options,
  required T selectedValue,
  required ValueChanged<T> onSelected,
  THLPlayerTheme? theme,
  Color? accentColor,
}) {
  final resolved = THLPlayerTheme.resolve(
    context,
    theme: theme,
    accentColor: accentColor,
  );
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.35),
    elevation: 0,
    builder: (sheetCtx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: THLLiquidGlassContainer(
            theme: resolved,
            borderRadius: BorderRadius.circular(resolved.sheetRadius),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SheetHandle(title: title, theme: resolved),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: options.map((entry) {
                    final selected = entry.$1 == selectedValue;
                    return _GlassChoiceChip(
                      label: entry.$2,
                      selected: selected,
                      theme: resolved,
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        onSelected(entry.$1);
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Shows a Liquid Glass bottom sheet for selecting video, audio, and subtitle tracks.
Future<void> showTHLTrackSelectorSheet({
  required BuildContext context,
  required THLPlayerController controller,
  THLPlayerTheme? theme,
  Color? accentColor,
}) {
  final resolved = THLPlayerTheme.resolve(
    context,
    theme: theme,
    accentColor: accentColor,
  );
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.35),
    elevation: 0,
    isScrollControlled: true,
    builder: (sheetCtx) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: THLLiquidGlassContainer(
        theme: resolved,
        borderRadius: BorderRadius.circular(resolved.sheetRadius),
        child: _THLTrackSelectorSheet(
          controller: controller,
          theme: resolved,
        ),
      ),
    ),
  );
}

/// Shows the Liquid Glass advanced controls drawer (Secondary Audio, A-B Loop,
/// Deinterlace, Embedded Fonts / Delays / Color, Real-time Performance Stats).
Future<void> showTHLAdvancedPanelSheet({
  required BuildContext context,
  required THLPlayerController controller,
  THLPlayerTheme? theme,
  Color? accentColor,
}) {
  final resolved = THLPlayerTheme.resolve(
    context,
    theme: theme,
    accentColor: accentColor,
  );
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.35),
    elevation: 0,
    isScrollControlled: true,
    builder: (sheetCtx) => DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, scrollController) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: THLLiquidGlassContainer(
          theme: resolved,
          borderRadius: BorderRadius.circular(resolved.sheetRadius),
          child: _THLAdvancedPanelSheet(
            controller: controller,
            scrollController: scrollController,
            theme: resolved,
          ),
        ),
      ),
    ),
  );
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle({required this.title, required this.theme});

  final String title;
  final ResolvedTHLPlayerTheme theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.32),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Row(
          children: [
            Container(
              width: 3.5,
              height: 16,
              decoration: BoxDecoration(
                color: theme.accentColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: theme.foregroundColor,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _GlassChoiceChip extends StatelessWidget {
  const _GlassChoiceChip({
    required this.label,
    required this.selected,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final ResolvedTHLPlayerTheme theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? theme.accentColor.withValues(alpha: 0.34)
                : Colors.white.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? theme.accentColor.withValues(alpha: 0.85)
                  : Colors.white.withValues(alpha: 0.18),
              width: 0.9,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(Icons.check_rounded, size: 14, color: theme.foregroundColor),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  color: selected
                      ? theme.foregroundColor
                      : theme.secondaryForegroundColor,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _THLTrackSelectorSheet extends StatefulWidget {
  const _THLTrackSelectorSheet({
    required this.controller,
    required this.theme,
  });

  final THLPlayerController controller;
  final ResolvedTHLPlayerTheme theme;

  @override
  State<_THLTrackSelectorSheet> createState() => _THLTrackSelectorSheetState();
}

class _THLTrackSelectorSheetState extends State<_THLTrackSelectorSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _subUrlController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    widget.controller.refreshTracks();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _subUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    return SafeArea(
      child: SizedBox(
        height: 380,
        child: ValueListenableBuilder<THLPlayerValue>(
          valueListenable: widget.controller,
          builder: (context, value, _) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: _SheetHandle(title: '音视频与字幕轨道', theme: theme),
                ),
                TabBar(
                  controller: _tabController,
                  indicatorColor: theme.accentColor,
                  labelColor: theme.foregroundColor,
                  unselectedLabelColor: theme.secondaryForegroundColor,
                  dividerColor: Colors.white.withValues(alpha: 0.12),
                  tabs: [
                    Tab(text: '音轨 (${value.audioTracks.length})'),
                    Tab(text: '字幕 (${value.subtitleTracks.length})'),
                    Tab(text: '视频 (${value.videoTracks.length})'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildTrackList(
                        tracks: value.audioTracks,
                        emptyHint: '当前媒体无可选音轨',
                      ),
                      _buildSubtitleTab(value.subtitleTracks),
                      _buildTrackList(
                        tracks: value.videoTracks,
                        emptyHint: '当前媒体无多路视频轨',
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSubtitleTab(List<THLTrackInfo> tracks) {
    final theme = widget.theme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _subUrlController,
                  style: TextStyle(color: theme.foregroundColor, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: '输入外挂字幕 URL 或本地路径 (.srt / .vtt / .ass)',
                    hintStyle:
                        const TextStyle(color: Colors.white38, fontSize: 12),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.09),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: theme.accentColor),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.accentColor,
                ),
                onPressed: () async {
                  final url = _subUrlController.text.trim();
                  if (url.isEmpty) return;
                  await widget.controller.loadSubtitle(url, activate: true);
                },
                child: const Text('挂载'),
              ),
            ],
          ),
        ),
        ListTile(
          dense: true,
          leading: Icon(
            Icons.subtitles_off,
            color: theme.secondaryForegroundColor,
            size: 20,
          ),
          title: Text('关闭字幕', style: TextStyle(color: theme.foregroundColor)),
          onTap: () => widget.controller.closeTrack(THLTrackType.subtitle),
        ),
        Expanded(
          child: _buildTrackList(
            tracks: tracks,
            emptyHint: '无内嵌字幕轨道，可在上方挂载外挂字幕',
          ),
        ),
      ],
    );
  }

  Widget _buildTrackList({
    required List<THLTrackInfo> tracks,
    required String emptyHint,
  }) {
    final theme = widget.theme;
    if (tracks.isEmpty) {
      return Center(
        child: Text(
          emptyHint,
          style: TextStyle(color: theme.secondaryForegroundColor),
        ),
      );
    }
    return ListView.builder(
      itemCount: tracks.length,
      itemBuilder: (_, index) {
        final track = tracks[index];
        return ListTile(
          dense: true,
          leading: Icon(
            track.selected ? Icons.check_circle : Icons.radio_button_unchecked,
            color: track.selected ? theme.accentColor : Colors.white38,
            size: 20,
          ),
          title: Text(
            track.displayLabel,
            style: TextStyle(
              color: track.selected ? theme.accentColor : theme.foregroundColor,
              fontWeight: track.selected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
          subtitle: Text(
            'Stream #${track.index}${track.bitrate > 0 ? ' · ${THLFormatters.formatBitrate(track.bitrate)}' : ''}',
            style: const TextStyle(color: Colors.white38, fontSize: 12),
          ),
          onTap: () => widget.controller.selectTrack(track.index),
        );
      },
    );
  }
}

class _THLAdvancedPanelSheet extends StatefulWidget {
  const _THLAdvancedPanelSheet({
    required this.controller,
    required this.scrollController,
    required this.theme,
  });

  final THLPlayerController controller;
  final ScrollController scrollController;
  final ResolvedTHLPlayerTheme theme;

  @override
  State<_THLAdvancedPanelSheet> createState() => _THLAdvancedPanelSheetState();
}

class _THLAdvancedPanelSheetState extends State<_THLAdvancedPanelSheet> {
  final TextEditingController _secAudioCtrl = TextEditingController();
  THLPlayerStats _stats = const THLPlayerStats();
  Timer? _statsTimer;
  double _subtitleDelaySec = 0.0;
  double _audioDelaySec = 0.0;
  Duration _pointA = Duration.zero;
  Duration _pointB = const Duration(seconds: 10);

  @override
  void initState() {
    super.initState();
    final val = widget.controller.value;
    _secAudioCtrl.text = val.secondaryAudioUrl ?? '';
    _pointA = val.rangeLoopStart;
    _pointB = val.rangeLoopEnd > val.rangeLoopStart
        ? val.rangeLoopEnd
        : (val.duration > const Duration(seconds: 10)
            ? const Duration(seconds: 10)
            : val.duration);
    _pollStats();
    _statsTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _pollStats(),
    );
  }

  Future<void> _pollStats() async {
    final s = await widget.controller.getStats();
    if (mounted) {
      setState(() => _stats = s);
    }
  }

  @override
  void dispose() {
    _statsTimer?.cancel();
    _secAudioCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    return SafeArea(
      child: ValueListenableBuilder<THLPlayerValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) {
          return ListView(
            controller: widget.scrollController,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _SheetHandle(title: 'THLPlayer 高阶播控与诊断面板', theme: theme),
              const SizedBox(height: 14),
              _buildPerformanceCard(value),
              const SizedBox(height: 12),
              _buildDeinterlaceCard(value),
              const SizedBox(height: 12),
              _buildRangeLoopCard(value),
              const SizedBox(height: 12),
              _buildSecondaryAudioCard(value),
              const SizedBox(height: 12),
              _buildFontsAndSyncCard(value),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCard({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    final theme = widget.theme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: theme.accentColor, size: 18),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: theme.foregroundColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _buildPerformanceCard(THLPlayerValue value) {
    final theme = widget.theme;
    return _buildCard(
      icon: Icons.speed,
      title: '实时渲染与解码监控',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _MetricBadge(
                theme: theme,
                label: '输出 FPS',
                value: _stats.fpsAtOutput.toStringAsFixed(1),
                highlight: true,
              ),
              _MetricBadge(
                theme: theme,
                label: '源 FPS',
                value: _stats.fpsInMeta > 0
                    ? _stats.fpsInMeta.toStringAsFixed(1)
                    : 'N/A',
              ),
              _MetricBadge(
                theme: theme,
                label: '丢帧率',
                value: '${(_stats.dropFrameRate * 100).toStringAsFixed(1)}%',
              ),
              _MetricBadge(
                theme: theme,
                label: '解码器',
                value: _stats.isHardwareDecoding ? '硬解 (HW)' : '软解 (SW)',
              ),
              _MetricBadge(
                theme: theme,
                label: '下载速度',
                value: THLFormatters.formatBytesPerSec(_stats.tcpSpeed),
              ),
              _MetricBadge(
                theme: theme,
                label: '分辨率',
                value: value.videoWidth > 0
                    ? '${value.videoWidth}x${value.videoHeight}'
                    : '未知',
              ),
            ],
          ),
          if (_stats.videoDecoder.isNotEmpty || _stats.audioDecoder.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Video: ${_stats.videoDecoder}  |  Audio: ${_stats.audioDecoder}'
                '${_stats.isInterlacedDetected ? '  |  隔行扫描源' : ''}',
                style: TextStyle(
                  color: theme.secondaryForegroundColor,
                  fontSize: 12,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDeinterlaceCard(THLPlayerValue value) {
    final theme = widget.theme;
    return _buildCard(
      icon: Icons.deblur,
      title: '自适应反交错模式',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: THLDeinterlaceMode.values.map((mode) {
          final selected = value.deinterlaceMode == mode;
          return _GlassChoiceChip(
            label: mode.label,
            selected: selected,
            theme: theme,
            onTap: () => widget.controller.setDeinterlaceMode(mode),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRangeLoopCard(THLPlayerValue value) {
    final theme = widget.theme;
    return _buildCard(
      icon: Icons.repeat,
      title: 'A-B 区间无缝循环',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'A: ${THLFormatters.formatDuration(_pointA)}   '
                  'B: ${THLFormatters.formatDuration(_pointB)}   '
                  '循环次数: ${value.rangeLoopCount}',
                  style: TextStyle(
                    color: theme.secondaryForegroundColor,
                    fontSize: 13,
                  ),
                ),
              ),
              Switch(
                value: value.rangeLoopEnabled,
                activeThumbColor: theme.foregroundColor,
                activeTrackColor: theme.accentColor,
                onChanged: (enabled) {
                  widget.controller.setRangeLoop(
                    enabled: enabled,
                    start: _pointA,
                    end: _pointB,
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.foregroundColor,
                  side: BorderSide(color: theme.accentColor.withValues(alpha: 0.6)),
                ),
                onPressed: () {
                  setState(() => _pointA = value.position);
                  if (value.rangeLoopEnabled) {
                    widget.controller.setRangeLoop(
                      enabled: true,
                      start: _pointA,
                      end: _pointB,
                    );
                  }
                },
                icon: Icon(Icons.flag, size: 16, color: theme.accentColor),
                label: const Text('设当前为 A 点'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.foregroundColor,
                  side: BorderSide(color: theme.accentColor.withValues(alpha: 0.6)),
                ),
                onPressed: () {
                  setState(() => _pointB = value.position);
                  if (value.rangeLoopEnabled && _pointB > _pointA) {
                    widget.controller.setRangeLoop(
                      enabled: true,
                      start: _pointA,
                      end: _pointB,
                    );
                  }
                },
                icon: Icon(Icons.outlined_flag, size: 16, color: theme.accentColor),
                label: const Text('设当前为 B 点'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSecondaryAudioCard(THLPlayerValue value) {
    final theme = widget.theme;
    return _buildCard(
      icon: Icons.library_music,
      title: '双流独立副音轨同步',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _secAudioCtrl,
                  style: TextStyle(color: theme.foregroundColor, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: '输入副音轨音频 URL (评论音轨/配音)',
                    hintStyle:
                        const TextStyle(color: Colors.white38, fontSize: 12),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.08),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: theme.accentColor),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: theme.accentColor),
                onPressed: () {
                  final url = _secAudioCtrl.text.trim();
                  if (url.isNotEmpty) {
                    widget.controller.mountSecondaryAudio(url);
                  }
                },
                child: const Text('挂载'),
              ),
              if (value.secondaryAudioUrl != null) ...[
                const SizedBox(width: 6),
                TextButton(
                  onPressed: () => widget.controller.unmountSecondaryAudio(),
                  child: const Text('卸载'),
                ),
              ],
            ],
          ),
          if (value.secondaryAudioUrl != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '已挂载: ${value.secondaryAudioUrl}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: theme.accentColor, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFontsAndSyncCard(THLPlayerValue value) {
    final theme = widget.theme;
    return _buildCard(
      icon: Icons.tune,
      title: '音画同步、色彩与内嵌字体',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('字幕延迟',
                  style: TextStyle(
                      color: theme.secondaryForegroundColor, fontSize: 12)),
              Expanded(
                child: Slider(
                  value: _subtitleDelaySec.clamp(-5.0, 5.0),
                  min: -5.0,
                  max: 5.0,
                  divisions: 40,
                  activeColor: theme.accentColor,
                  onChanged: (v) {
                    setState(() => _subtitleDelaySec = v);
                    widget.controller.setSubtitleDelay(
                      Duration(milliseconds: (v * 1000).round()),
                    );
                  },
                ),
              ),
              Text(
                '${_subtitleDelaySec.toStringAsFixed(1)}s',
                style: TextStyle(
                    color: theme.secondaryForegroundColor, fontSize: 12),
              ),
            ],
          ),
          Row(
            children: [
              Text('音频延迟',
                  style: TextStyle(
                      color: theme.secondaryForegroundColor, fontSize: 12)),
              Expanded(
                child: Slider(
                  value: _audioDelaySec.clamp(-5.0, 5.0),
                  min: -5.0,
                  max: 5.0,
                  divisions: 40,
                  activeColor: theme.accentColor,
                  onChanged: (v) {
                    setState(() => _audioDelaySec = v);
                    widget.controller.setAudioDelay(
                      Duration(milliseconds: (v * 1000).round()),
                    );
                  },
                ),
              ),
              Text(
                '${_audioDelaySec.toStringAsFixed(1)}s',
                style: TextStyle(
                    color: theme.secondaryForegroundColor, fontSize: 12),
              ),
            ],
          ),
          Row(
            children: [
              Text('画面旋转',
                  style: TextStyle(
                      color: theme.secondaryForegroundColor, fontSize: 12)),
              const SizedBox(width: 12),
              ...[0.0, 90.0, 180.0, 270.0].map((deg) {
                final active = (value.manualRotationDegrees - deg).abs() < 1;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: _GlassChoiceChip(
                    label: '${deg.toInt()}°',
                    selected: active,
                    theme: theme,
                    onTap: () => widget.controller.setRotationDegrees(deg),
                  ),
                );
              }),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.foregroundColor,
                  side: BorderSide(color: theme.accentColor.withValues(alpha: 0.6)),
                ),
                onPressed: () => widget.controller.extractEmbeddedFonts(),
                icon: Icon(Icons.font_download, size: 16, color: theme.accentColor),
                label: const Text('提取内嵌字幕字体'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value.embeddedFonts.isEmpty
                      ? '未提取字体'
                      : '已注册 ${value.embeddedFonts.length} 个字体',
                  style: TextStyle(
                    color: theme.secondaryForegroundColor,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricBadge extends StatelessWidget {
  const _MetricBadge({
    required this.theme,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final ResolvedTHLPlayerTheme theme;
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: highlight
            ? theme.accentColor.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight
              ? theme.accentColor.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.14),
          width: 0.7,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: theme.secondaryForegroundColor, fontSize: 11),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: theme.foregroundColor,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
