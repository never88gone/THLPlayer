/// Playback lifecycle states reported by the native player engine.
enum THLPlaybackState {
  idle,
  preparing,
  prepared,
  playing,
  paused,
  completed,
  stopped,
  error;

  static THLPlaybackState fromWire(String? raw) {
    switch (raw) {
      case 'preparing':
        return THLPlaybackState.preparing;
      case 'prepared':
        return THLPlaybackState.prepared;
      case 'playing':
        return THLPlaybackState.playing;
      case 'paused':
        return THLPlaybackState.paused;
      case 'completed':
        return THLPlaybackState.completed;
      case 'stopped':
        return THLPlaybackState.stopped;
      case 'error':
        return THLPlaybackState.error;
      case 'idle':
      default:
        return THLPlaybackState.idle;
    }
  }
}

/// Deinterlacing algorithm modes.
enum THLDeinterlaceMode {
  auto('auto', 'Auto'),
  off('off', 'Off'),
  bwdif('bwdif', 'BWDIF'),
  yadif('yadif', 'YADIF'),
  field('field', 'Field'),
  hardwareMetal('hardwareMetal', 'Metal HW');

  const THLDeinterlaceMode(this.wireValue, this.label);

  final String wireValue;
  final String label;
}

/// Media stream track categories.
enum THLTrackType {
  video,
  audio,
  subtitle;

  static THLTrackType fromWire(String? raw) {
    switch (raw) {
      case 'video':
        return THLTrackType.video;
      case 'audio':
        return THLTrackType.audio;
      case 'subtitle':
      case 'timedtext':
      default:
        return THLTrackType.subtitle;
    }
  }
}

/// Video scaling and aspect ratio display modes inside [THLVideoView].
enum THLBoxFitMode {
  contain('自适应'),
  cover('裁剪填充'),
  fill('拉伸铺满'),
  ratio16x9('16:9'),
  ratio4x3('4:3');

  const THLBoxFitMode(this.label);

  final String label;
}
