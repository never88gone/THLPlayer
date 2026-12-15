/// Static container and codec metadata of the loaded media.
class THLMediaInfo {
  const THLMediaInfo({
    this.format = '',
    this.vcodec = '',
    this.acodec = '',
    this.width = 0,
    this.height = 0,
    this.duration = Duration.zero,
    this.bitrate = 0,
    this.sampleRate = 0,
  });

  factory THLMediaInfo.fromMap(Map<Object?, Object?> map) {
    return THLMediaInfo(
      format: (map['format'] as String?) ?? '',
      vcodec: (map['vcodec'] as String?) ?? '',
      acodec: (map['acodec'] as String?) ?? '',
      width: (map['width'] as num?)?.toInt() ?? 0,
      height: (map['height'] as num?)?.toInt() ?? 0,
      duration: Duration(milliseconds: (map['durationMs'] as num?)?.toInt() ?? 0),
      bitrate: (map['bitrate'] as num?)?.toInt() ?? 0,
      sampleRate: (map['sampleRate'] as num?)?.toInt() ?? 0,
    );
  }

  final String format;
  final String vcodec;
  final String acodec;
  final int width;
  final int height;
  final Duration duration;
  final int bitrate;
  final int sampleRate;
}

/// Real-time playback performance and decoder statistics.
class THLPlayerStats {
  const THLPlayerStats({
    this.fpsInMeta = 0.0,
    this.fpsAtOutput = 0.0,
    this.dropFrameRate = 0.0,
    this.dropFrameCount = 0,
    this.bitrate = 0,
    this.tcpSpeed = 0,
    this.trafficBytes = 0,
    this.isHardwareDecoding = false,
    this.isInterlacedDetected = false,
    this.videoDecoder = '',
    this.audioDecoder = '',
  });

  factory THLPlayerStats.fromMap(Map<Object?, Object?> map) {
    return THLPlayerStats(
      fpsInMeta: (map['fpsInMeta'] as num?)?.toDouble() ?? 0.0,
      fpsAtOutput: (map['fpsAtOutput'] as num?)?.toDouble() ?? 0.0,
      dropFrameRate: (map['dropFrameRate'] as num?)?.toDouble() ?? 0.0,
      dropFrameCount: (map['dropFrameCount'] as num?)?.toInt() ?? 0,
      bitrate: (map['bitrate'] as num?)?.toInt() ?? 0,
      tcpSpeed: (map['tcpSpeed'] as num?)?.toInt() ?? 0,
      trafficBytes: (map['trafficBytes'] as num?)?.toInt() ?? 0,
      isHardwareDecoding: (map['isHardwareDecoding'] as bool?) ?? false,
      isInterlacedDetected: (map['isInterlacedDetected'] as bool?) ?? false,
      videoDecoder: (map['videoDecoder'] as String?) ?? '',
      audioDecoder: (map['audioDecoder'] as String?) ?? '',
    );
  }

  final double fpsInMeta;
  final double fpsAtOutput;
  final double dropFrameRate;
  final int dropFrameCount;
  final int bitrate;
  final int tcpSpeed;
  final int trafficBytes;
  final bool isHardwareDecoding;
  final bool isInterlacedDetected;
  final String videoDecoder;
  final String audioDecoder;
}
