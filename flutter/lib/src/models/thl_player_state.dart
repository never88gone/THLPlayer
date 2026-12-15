import 'thl_player_enums.dart';
import 'thl_track_info.dart';

/// Immutable snapshot of the current player state held by [THLPlayerController].
class THLPlayerValue {
  const THLPlayerValue({
    this.playerId,
    this.textureId,
    this.state = THLPlaybackState.idle,
    this.isInitialized = false,
    this.isPlaying = false,
    this.isBuffering = false,
    this.bufferingProgress = 0,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.videoWidth = 0,
    this.videoHeight = 0,
    this.rotationDegrees = 0,
    this.speed = 1.0,
    this.volume = 1.0,
    this.pitch = 1.0,
    this.isLooping = false,
    this.deinterlaceMode = THLDeinterlaceMode.auto,
    this.fitMode = THLBoxFitMode.contain,
    this.tracks = const [],
    this.subtitleText = '',
    this.secondaryAudioUrl,
    this.rangeLoopEnabled = false,
    this.rangeLoopStart = Duration.zero,
    this.rangeLoopEnd = Duration.zero,
    this.rangeLoopCount = 0,
    this.embeddedFonts = const [],
    this.brightness = 1.0,
    this.saturation = 1.0,
    this.contrast = 1.0,
    this.manualRotationDegrees = 0.0,
    this.errorCode,
    this.errorMessage,
  });

  final int? playerId;
  final int? textureId;
  final THLPlaybackState state;
  final bool isInitialized;
  final bool isPlaying;
  final bool isBuffering;
  final int bufferingProgress;
  final Duration position;
  final Duration duration;
  final Duration buffered;
  final int videoWidth;
  final int videoHeight;
  final int rotationDegrees;
  final double speed;
  final double volume;
  final double pitch;
  final bool isLooping;
  final THLDeinterlaceMode deinterlaceMode;
  final THLBoxFitMode fitMode;
  final List<THLTrackInfo> tracks;
  final String subtitleText;
  final String? secondaryAudioUrl;
  final bool rangeLoopEnabled;
  final Duration rangeLoopStart;
  final Duration rangeLoopEnd;
  final int rangeLoopCount;
  final List<String> embeddedFonts;
  final double brightness;
  final double saturation;
  final double contrast;
  final double manualRotationDegrees;
  final int? errorCode;
  final String? errorMessage;

  bool get hasError => state == THLPlaybackState.error || errorMessage != null;

  bool get hasTexture => textureId != null && textureId! >= 0;

  double get aspectRatio {
    if (videoWidth <= 0 || videoHeight <= 0) {
      return 16 / 9;
    }
    return videoWidth / videoHeight;
  }

  List<THLTrackInfo> get videoTracks =>
      tracks.where((t) => t.type == THLTrackType.video).toList(growable: false);

  List<THLTrackInfo> get audioTracks =>
      tracks.where((t) => t.type == THLTrackType.audio).toList(growable: false);

  List<THLTrackInfo> get subtitleTracks =>
      tracks.where((t) => t.type == THLTrackType.subtitle).toList(growable: false);

  THLPlayerValue copyWith({
    int? playerId,
    int? textureId,
    THLPlaybackState? state,
    bool? isInitialized,
    bool? isPlaying,
    bool? isBuffering,
    int? bufferingProgress,
    Duration? position,
    Duration? duration,
    Duration? buffered,
    int? videoWidth,
    int? videoHeight,
    int? rotationDegrees,
    double? speed,
    double? volume,
    double? pitch,
    bool? isLooping,
    THLDeinterlaceMode? deinterlaceMode,
    THLBoxFitMode? fitMode,
    List<THLTrackInfo>? tracks,
    String? subtitleText,
    String? secondaryAudioUrl,
    bool clearSecondaryAudio = false,
    bool? rangeLoopEnabled,
    Duration? rangeLoopStart,
    Duration? rangeLoopEnd,
    int? rangeLoopCount,
    List<String>? embeddedFonts,
    double? brightness,
    double? saturation,
    double? contrast,
    double? manualRotationDegrees,
    int? errorCode,
    String? errorMessage,
    bool clearError = false,
  }) {
    return THLPlayerValue(
      playerId: playerId ?? this.playerId,
      textureId: textureId ?? this.textureId,
      state: state ?? this.state,
      isInitialized: isInitialized ?? this.isInitialized,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      bufferingProgress: bufferingProgress ?? this.bufferingProgress,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      buffered: buffered ?? this.buffered,
      videoWidth: videoWidth ?? this.videoWidth,
      videoHeight: videoHeight ?? this.videoHeight,
      rotationDegrees: rotationDegrees ?? this.rotationDegrees,
      speed: speed ?? this.speed,
      volume: volume ?? this.volume,
      pitch: pitch ?? this.pitch,
      isLooping: isLooping ?? this.isLooping,
      deinterlaceMode: deinterlaceMode ?? this.deinterlaceMode,
      fitMode: fitMode ?? this.fitMode,
      tracks: tracks ?? this.tracks,
      subtitleText: subtitleText ?? this.subtitleText,
      secondaryAudioUrl:
          clearSecondaryAudio ? null : (secondaryAudioUrl ?? this.secondaryAudioUrl),
      rangeLoopEnabled: rangeLoopEnabled ?? this.rangeLoopEnabled,
      rangeLoopStart: rangeLoopStart ?? this.rangeLoopStart,
      rangeLoopEnd: rangeLoopEnd ?? this.rangeLoopEnd,
      rangeLoopCount: rangeLoopCount ?? this.rangeLoopCount,
      embeddedFonts: embeddedFonts ?? this.embeddedFonts,
      brightness: brightness ?? this.brightness,
      saturation: saturation ?? this.saturation,
      contrast: contrast ?? this.contrast,
      manualRotationDegrees: manualRotationDegrees ?? this.manualRotationDegrees,
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
