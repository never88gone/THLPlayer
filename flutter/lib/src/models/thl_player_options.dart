import 'thl_player_enums.dart';

/// Configuration options passed when creating a native THLPlayer instance.
class THLPlayerOptions {
  const THLPlayerOptions({
    this.hardwareDecode = true,
    this.accurateSeek = true,
    this.deinterlaceMode = THLDeinterlaceMode.auto,
    this.maxBufferSize = 15 * 1024 * 1024,
    this.enablePlayCache = false,
    this.cacheDirectory,
    this.enableFastMemorySeekCache = false,
    this.fastMemorySeekMaxRangeSec = 15.0,
    this.autoDetectInterlaced = false,
    this.autoFallbackToSoftwareDecoder = true,
    this.audioPassthroughEnabled = false,
    this.secondaryAudioUrl,
    this.formatOptions = const {},
    this.playerOptions = const {},
  });

  /// Default balanced configuration for VOD playback.
  const THLPlayerOptions.defaultOptions() : this();

  /// Fast-start configuration optimized for short videos and instant startup.
  factory THLPlayerOptions.fastStart() => const THLPlayerOptions(
        maxBufferSize: 6 * 1024 * 1024,
        enableFastMemorySeekCache: true,
        formatOptions: {'probesize': 1024 * 256, 'analyzeduration': 500000},
      );

  /// Low-latency live streaming configuration.
  factory THLPlayerOptions.lowLatencyLive() => const THLPlayerOptions(
        hardwareDecode: false,
        accurateSeek: false,
        maxBufferSize: 2 * 1024 * 1024,
        formatOptions: {'fflags': 'nobuffer', 'flags': 'low_delay'},
        playerOptions: {'packet-buffering': 0, 'infbuf': 1},
      );

  final bool hardwareDecode;
  final bool accurateSeek;
  final THLDeinterlaceMode deinterlaceMode;
  final int maxBufferSize;
  final bool enablePlayCache;
  final String? cacheDirectory;
  final bool enableFastMemorySeekCache;
  final double fastMemorySeekMaxRangeSec;
  final bool autoDetectInterlaced;
  final bool autoFallbackToSoftwareDecoder;
  final bool audioPassthroughEnabled;
  final String? secondaryAudioUrl;
  final Map<String, Object> formatOptions;
  final Map<String, Object> playerOptions;

  Map<String, Object?> toMap() => {
        'hardwareDecode': hardwareDecode,
        'accurateSeek': accurateSeek,
        'deinterlaceMode': deinterlaceMode.wireValue,
        'maxBufferSize': maxBufferSize,
        'enablePlayCache': enablePlayCache,
        if (cacheDirectory != null) 'cacheDirectory': cacheDirectory,
        'enableFastMemorySeekCache': enableFastMemorySeekCache,
        'fastMemorySeekMaxRangeSec': fastMemorySeekMaxRangeSec,
        'autoDetectInterlaced': autoDetectInterlaced,
        'autoFallbackToSoftwareDecoder': autoFallbackToSoftwareDecoder,
        'audioPassthroughEnabled': audioPassthroughEnabled,
        if (secondaryAudioUrl != null) 'secondaryAudioUrl': secondaryAudioUrl,
        if (formatOptions.isNotEmpty) 'formatOptions': formatOptions,
        if (playerOptions.isNotEmpty) 'playerOptions': playerOptions,
      };
}
