import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../thlplayer_platform_interface.dart';
import '../models/thl_media_info.dart';
import '../models/thl_player_enums.dart';
import '../models/thl_player_options.dart';
import '../models/thl_player_state.dart';
import '../models/thl_track_info.dart';
import '../subtitle/thl_subtitle_parser.dart';

/// Event emitted when an A-B range loop wraps back to point A.
class THLRangeLoopEvent {
  const THLRangeLoopEvent({
    required this.start,
    required this.end,
    required this.loopCount,
  });

  final Duration start;
  final Duration end;
  final int loopCount;
}

/// Controller for managing a native THLPlayer instance from Dart/Flutter.
class THLPlayerController extends ValueNotifier<THLPlayerValue> {
  THLPlayerController({
    required this.dataSource,
    this.headers,
    this.options = const THLPlayerOptions.defaultOptions(),
    this.autoPlay = false,
    this.looping = false,
    this.initialVolume = 1.0,
    this.initialSpeed = 1.0,
  }) : super(
          THLPlayerValue(
            speed: initialSpeed,
            volume: initialVolume,
            isLooping: looping,
            deinterlaceMode: options.deinterlaceMode,
            secondaryAudioUrl: options.secondaryAudioUrl,
          ),
        );

  factory THLPlayerController.network(
    String url, {
    Map<String, String>? headers,
    THLPlayerOptions options = const THLPlayerOptions.defaultOptions(),
    bool autoPlay = false,
    bool looping = false,
    double volume = 1.0,
    double speed = 1.0,
  }) {
    return THLPlayerController(
      dataSource: url,
      headers: headers,
      options: options,
      autoPlay: autoPlay,
      looping: looping,
      initialVolume: volume,
      initialSpeed: speed,
    );
  }

  factory THLPlayerController.file(
    String path, {
    THLPlayerOptions options = const THLPlayerOptions.defaultOptions(),
    bool autoPlay = false,
    bool looping = false,
    double volume = 1.0,
    double speed = 1.0,
  }) {
    return THLPlayerController(
      dataSource: path,
      options: options,
      autoPlay: autoPlay,
      looping: looping,
      initialVolume: volume,
      initialSpeed: speed,
    );
  }

  final String dataSource;
  final Map<String, String>? headers;
  final THLPlayerOptions options;
  final bool autoPlay;
  final bool looping;
  final double initialVolume;
  final double initialSpeed;

  ThlplayerPlatform get _platform => ThlplayerPlatform.instance;

  StreamSubscription<Map<Object?, Object?>>? _eventSubscription;
  Completer<void>? _initCompleter;
  bool _isDisposed = false;

  // Flutter-side subtitle cues (used on Android for external SRT/VTT files).
  List<THLSubtitleCue> _externalSubtitleCues = const [];
  Duration _subtitleOffset = Duration.zero;

  final StreamController<void> _completedController =
      StreamController<void>.broadcast();
  final StreamController<String> _errorController =
      StreamController<String>.broadcast();
  final StreamController<Duration> _seekCompleteController =
      StreamController<Duration>.broadcast();
  final StreamController<THLRangeLoopEvent> _rangeLoopController =
      StreamController<THLRangeLoopEvent>.broadcast();
  final StreamController<String> _decoderFallbackController =
      StreamController<String>.broadcast();

  Stream<void> get onCompleted => _completedController.stream;
  Stream<String> get onError => _errorController.stream;
  Stream<Duration> get onSeekComplete => _seekCompleteController.stream;
  Stream<THLRangeLoopEvent> get onRangeLoop => _rangeLoopController.stream;
  Stream<String> get onDecoderFallback => _decoderFallbackController.stream;

  /// Creates the native player instance, attaches its texture, and prepares playback.
  Future<void> initialize() async {
    if (_isDisposed) return;
    if (_initCompleter != null) {
      return _initCompleter!.future;
    }
    _initCompleter = Completer<void>();

    try {
      final handle = await _platform.create(
        url: dataSource,
        headers: headers,
        autoPlay: autoPlay,
        looping: looping,
        volume: initialVolume,
        speed: initialSpeed,
        options: options,
      );

      if (_isDisposed) {
        await _platform.dispose(handle.playerId);
        return;
      }

      value = value.copyWith(
        playerId: handle.playerId,
        textureId: handle.textureId,
        state: THLPlaybackState.preparing,
        isBuffering: true,
        clearError: true,
      );

      _eventSubscription = _platform.eventStream(handle.playerId).listen(
        _handleNativeEvent,
        onError: (Object err) {
          if (_isDisposed) return;
          value = value.copyWith(
            state: THLPlaybackState.error,
            isBuffering: false,
            errorMessage: err.toString(),
          );
          _errorController.add(err.toString());
        },
      );

      await _platform.prepare(handle.playerId);
      if (!_initCompleter!.isCompleted) {
        _initCompleter!.complete();
      }
    } catch (e) {
      if (!_isDisposed) {
        value = value.copyWith(
          state: THLPlaybackState.error,
          isBuffering: false,
          errorMessage: e.toString(),
        );
        _errorController.add(e.toString());
      }
      if (!_initCompleter!.isCompleted) {
        _initCompleter!.completeError(e);
      }
      rethrow;
    }
  }

  /// Re-initializes playback after an error or stop.
  Future<void> retry() async {
    if (_isDisposed) return;
    final oldId = value.playerId;
    await _eventSubscription?.cancel();
    _eventSubscription = null;
    if (oldId != null) {
      await _platform.dispose(oldId);
    }
    _initCompleter = null;
    value = THLPlayerValue(
      speed: value.speed,
      volume: value.volume,
      pitch: value.pitch,
      isLooping: value.isLooping,
      deinterlaceMode: value.deinterlaceMode,
      fitMode: value.fitMode,
    );
    await initialize();
  }

  Future<void> play() async {
    final id = value.playerId;
    if (id == null || _isDisposed) return;
    await _platform.play(id);
    value = value.copyWith(isPlaying: true, state: THLPlaybackState.playing);
  }

  Future<void> pause() async {
    final id = value.playerId;
    if (id == null || _isDisposed) return;
    await _platform.pause(id);
    value = value.copyWith(isPlaying: false, state: THLPlaybackState.paused);
  }

  Future<void> togglePlayPause() {
    if (value.isPlaying) {
      return pause();
    }
    return play();
  }

  Future<void> stop() async {
    final id = value.playerId;
    if (id == null || _isDisposed) return;
    await _platform.stop(id);
    value = value.copyWith(isPlaying: false, state: THLPlaybackState.stopped);
  }

  Future<void> seekTo(Duration position, {bool accurate = true}) async {
    final id = value.playerId;
    if (id == null || _isDisposed) return;
    final clampedMs = _clampPositionMs(position.inMilliseconds);
    value = value.copyWith(position: Duration(milliseconds: clampedMs));
    _updateExternalSubtitle(Duration(milliseconds: clampedMs));
    await _platform.seekTo(id, clampedMs, accurate: accurate);
  }

  Future<void> seekRelative(Duration delta, {bool accurate = true}) {
    return seekTo(value.position + delta, accurate: accurate);
  }

  Future<void> setSpeed(double speed) async {
    final clamped = speed.clamp(0.25, 4.0);
    final id = value.playerId;
    if (id != null && !_isDisposed) {
      await _platform.setSpeed(id, clamped);
    }
    value = value.copyWith(speed: clamped);
  }

  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    final id = value.playerId;
    if (id != null && !_isDisposed) {
      await _platform.setVolume(id, clamped);
    }
    value = value.copyWith(volume: clamped);
  }

  Future<void> setPitch(double pitch) async {
    final clamped = pitch.clamp(0.5, 2.0);
    final id = value.playerId;
    if (id != null && !_isDisposed) {
      await _platform.setPitch(id, clamped);
    }
    value = value.copyWith(pitch: clamped);
  }

  Future<void> setLooping(bool looping) async {
    final id = value.playerId;
    if (id != null && !_isDisposed) {
      await _platform.setLooping(id, looping);
    }
    value = value.copyWith(isLooping: looping);
  }

  void setFitMode(THLBoxFitMode fitMode) {
    if (_isDisposed) return;
    value = value.copyWith(fitMode: fitMode);
  }

  Future<List<THLTrackInfo>> refreshTracks() async {
    final id = value.playerId;
    if (id == null || _isDisposed) return const [];
    final tracks = await _platform.getTracks(id);
    if (!_isDisposed) {
      value = value.copyWith(tracks: tracks);
    }
    return tracks;
  }

  Future<void> selectTrack(int trackIndex) async {
    final id = value.playerId;
    if (id == null || _isDisposed) return;
    if (_externalSubtitleCues.isNotEmpty) {
      final isSub = value.subtitleTracks.any((t) => t.index == trackIndex);
      if (isSub) {
        _externalSubtitleCues = const [];
        value = value.copyWith(subtitleText: '');
      }
    }
    await _platform.selectTrack(id, trackIndex);
    await refreshTracks();
  }

  Future<void> closeTrack(THLTrackType type) async {
    final id = value.playerId;
    if (id == null || _isDisposed) return;
    if (type == THLTrackType.subtitle) {
      _externalSubtitleCues = const [];
      value = value.copyWith(subtitleText: '');
    }
    await _platform.closeTrack(id, type);
    await refreshTracks();
  }

  Future<bool> loadSubtitle(String url, {bool activate = true}) async {
    final id = value.playerId;
    if (id == null || _isDisposed) return false;
    final ok = await _platform.loadSubtitle(id, url, activate: activate);
    if (!kIsWeb && (Platform.isAndroid || Platform.isWindows) && activate) {
      final cues = await THLSubtitleParser.loadFromSource(url);
      if (!_isDisposed && cues.isNotEmpty) {
        _externalSubtitleCues = cues;
        _updateExternalSubtitle(value.position);
      }
    }
    await refreshTracks();
    return ok;
  }

  Future<void> setSubtitleDelay(Duration delay) async {
    _subtitleOffset = delay;
    _updateExternalSubtitle(value.position);
    final id = value.playerId;
    if (id == null || _isDisposed) return;
    await _platform.setSubtitleDelay(id, delay.inMilliseconds / 1000.0);
  }

  Future<void> setSuppressSubtitleRendering(bool suppress) async {
    final id = value.playerId;
    if (id == null || _isDisposed) return;
    try {
      await _platform.setSuppressSubtitleRendering(id, suppress);
    } catch (_) {}
  }

  Future<void> setAudioDelay(Duration delay) async {
    final id = value.playerId;
    if (id == null || _isDisposed) return;
    await _platform.setAudioDelay(id, delay.inMilliseconds / 1000.0);
  }

  Future<bool> mountSecondaryAudio(String url) async {
    final id = value.playerId;
    if (id == null || _isDisposed) return false;
    final ok = await _platform.mountSecondaryAudio(id, url);
    if (ok && !_isDisposed) {
      value = value.copyWith(secondaryAudioUrl: url);
    }
    return ok;
  }

  Future<bool> unmountSecondaryAudio() async {
    final id = value.playerId;
    if (id == null || _isDisposed) return false;
    final ok = await _platform.unmountSecondaryAudio(id);
    if (ok && !_isDisposed) {
      value = value.copyWith(clearSecondaryAudio: true);
    }
    return ok;
  }

  Future<void> setDeinterlaceMode(THLDeinterlaceMode mode) async {
    final id = value.playerId;
    if (id != null && !_isDisposed) {
      await _platform.setDeinterlaceMode(id, mode);
    }
    if (!_isDisposed) {
      value = value.copyWith(deinterlaceMode: mode);
    }
  }

  Future<void> setRangeLoop({
    required bool enabled,
    required Duration start,
    required Duration end,
  }) async {
    final id = value.playerId;
    if (id != null && !_isDisposed) {
      await _platform.setRangeLoop(
        id,
        enabled: enabled,
        startMs: start.inMilliseconds,
        endMs: end.inMilliseconds,
      );
    }
    if (!_isDisposed) {
      value = value.copyWith(
        rangeLoopEnabled: enabled && end > start,
        rangeLoopStart: start,
        rangeLoopEnd: end,
        rangeLoopCount: 0,
      );
    }
  }

  Future<List<String>> extractEmbeddedFonts() async {
    final id = value.playerId;
    if (id == null || _isDisposed) return const [];
    final fonts = await _platform.extractEmbeddedFonts(id);
    if (!_isDisposed) {
      value = value.copyWith(embeddedFonts: fonts);
    }
    return fonts;
  }

  Future<THLPlayerStats> getStats() async {
    final id = value.playerId;
    if (id == null || _isDisposed) return const THLPlayerStats();
    return _platform.getStats(id);
  }

  Future<THLMediaInfo> getMediaInfo() async {
    final id = value.playerId;
    if (id == null || _isDisposed) return const THLMediaInfo();
    return _platform.getMediaInfo(id);
  }

  Future<Uint8List?> takeSnapshot() async {
    final id = value.playerId;
    if (id == null || _isDisposed) return null;
    return _platform.takeSnapshot(id);
  }

  Future<void> setColorAdjustment({
    double? brightness,
    double? saturation,
    double? contrast,
  }) async {
    final b = (brightness ?? value.brightness).clamp(0.0, 2.0);
    final s = (saturation ?? value.saturation).clamp(0.0, 2.0);
    final c = (contrast ?? value.contrast).clamp(0.0, 2.0);
    final id = value.playerId;
    if (id != null && !_isDisposed) {
      await _platform.setColorAdjustment(
        id,
        brightness: b,
        saturation: s,
        contrast: c,
      );
    }
    if (!_isDisposed) {
      value = value.copyWith(brightness: b, saturation: s, contrast: c);
    }
  }

  Future<void> setRotationDegrees(double degrees) async {
    final id = value.playerId;
    if (id != null && !_isDisposed) {
      await _platform.setRotationDegrees(id, degrees);
    }
    if (!_isDisposed) {
      value = value.copyWith(manualRotationDegrees: degrees);
    }
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    await _eventSubscription?.cancel();
    _eventSubscription = null;
    final id = value.playerId;
    if (id != null) {
      await _platform.dispose(id);
    }
    await _completedController.close();
    await _errorController.close();
    await _seekCompleteController.close();
    await _rangeLoopController.close();
    await _decoderFallbackController.close();
    super.dispose();
  }

  void _handleNativeEvent(Map<Object?, Object?> event) {
    if (_isDisposed) return;
    final type = event['event'] as String?;
    switch (type) {
      case 'prepared':
        final durMs = (event['durationMs'] as num?)?.toInt() ?? 0;
        final w = (event['width'] as num?)?.toInt() ?? value.videoWidth;
        final h = (event['height'] as num?)?.toInt() ?? value.videoHeight;
        final tracks = _parseTracks(event['tracks']);
        value = value.copyWith(
          isInitialized: true,
          isBuffering: false,
          state: THLPlaybackState.prepared,
          duration: Duration(milliseconds: durMs),
          videoWidth: w,
          videoHeight: h,
          tracks: tracks,
        );
        break;
      case 'playbackState':
        final state = THLPlaybackState.fromWire(event['state'] as String?);
        final isPlaying = (event['isPlaying'] as bool?) ?? false;
        value = value.copyWith(state: state, isPlaying: isPlaying);
        break;
      case 'loadingState':
        final isBuffering = (event['isBuffering'] as bool?) ?? false;
        final progress = (event['bufferingProgress'] as num?)?.toInt() ?? 0;
        final playableMs = (event['playableDurationMs'] as num?)?.toInt() ?? 0;
        value = value.copyWith(
          isBuffering: isBuffering,
          bufferingProgress: progress,
          buffered: Duration(milliseconds: playableMs),
        );
        break;
      case 'videoSize':
        final w = (event['width'] as num?)?.toInt() ?? value.videoWidth;
        final h = (event['height'] as num?)?.toInt() ?? value.videoHeight;
        final rot = (event['rotation'] as num?)?.toInt() ?? value.rotationDegrees;
        value = value.copyWith(
          videoWidth: w,
          videoHeight: h,
          rotationDegrees: rot,
        );
        break;
      case 'position':
        final posMs = (event['positionMs'] as num?)?.toInt() ?? 0;
        final durMs = (event['durationMs'] as num?)?.toInt() ?? 0;
        final bufMs = (event['bufferedMs'] as num?)?.toInt() ?? 0;
        final pos = Duration(milliseconds: posMs);
        value = value.copyWith(
          position: pos,
          duration: durMs > 0 ? Duration(milliseconds: durMs) : value.duration,
          buffered: bufMs > 0 ? Duration(milliseconds: bufMs) : value.buffered,
        );
        _updateExternalSubtitle(pos);
        break;
      case 'seekComplete':
        final posMs = (event['positionMs'] as num?)?.toInt() ?? 0;
        final pos = Duration(milliseconds: posMs);
        value = value.copyWith(position: pos);
        _updateExternalSubtitle(pos);
        _seekCompleteController.add(pos);
        break;
      case 'completed':
        value = value.copyWith(
          state: THLPlaybackState.completed,
          isPlaying: false,
          isBuffering: false,
        );
        _completedController.add(null);
        break;
      case 'tracksChanged':
        value = value.copyWith(tracks: _parseTracks(event['tracks']));
        break;
      case 'timedText':
        if (_externalSubtitleCues.isEmpty) {
          final text = (event['text'] as String?) ?? '';
          value = value.copyWith(subtitleText: text);
        }
        break;
      case 'rangeLoop':
        final start = Duration(
          milliseconds: (event['startMs'] as num?)?.toInt() ?? 0,
        );
        final end = Duration(
          milliseconds: (event['endMs'] as num?)?.toInt() ?? 0,
        );
        final count = (event['loopCount'] as num?)?.toInt() ?? 0;
        value = value.copyWith(rangeLoopCount: count);
        _rangeLoopController.add(
          THLRangeLoopEvent(start: start, end: end, loopCount: count),
        );
        break;
      case 'decoderFallback':
        final reason = (event['reason'] as String?) ?? 'Fallback to software';
        _decoderFallbackController.add(reason);
        break;
      case 'error':
        final code = (event['code'] as num?)?.toInt() ?? -1;
        final msg = (event['message'] as String?) ?? 'Unknown playback error';
        value = value.copyWith(
          state: THLPlaybackState.error,
          isPlaying: false,
          isBuffering: false,
          errorCode: code,
          errorMessage: msg,
        );
        _errorController.add(msg);
        break;
    }
  }

  void _updateExternalSubtitle(Duration position) {
    if (_externalSubtitleCues.isEmpty) return;
    final cueText = THLSubtitleParser.findCueText(
          _externalSubtitleCues,
          position,
          offset: _subtitleOffset,
        ) ??
        '';
    if (cueText != value.subtitleText) {
      value = value.copyWith(subtitleText: cueText);
    }
  }

  List<THLTrackInfo> _parseTracks(Object? raw) {
    if (raw is! List) return value.tracks;
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(THLTrackInfo.fromMap)
        .toList(growable: false);
  }

  int _clampPositionMs(int ms) {
    final maxMs = value.duration.inMilliseconds;
    if (maxMs > 0) {
      return ms.clamp(0, maxMs);
    }
    return ms < 0 ? 0 : ms;
  }
}
