/// Formatting utilities shared across Flutter playback control widgets.
class THLFormatters {
  const THLFormatters._();

  static String formatDuration(Duration duration) {
    final totalSeconds = duration.inSeconds.clamp(0, 359999);
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      final hh = hours.toString().padLeft(2, '0');
      return '$hh:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static String formatBytesPerSec(int bytesPerSec) {
    if (bytesPerSec <= 0) return '0 KB/s';
    if (bytesPerSec < 1024) return '$bytesPerSec B/s';
    if (bytesPerSec < 1024 * 1024) {
      return '${(bytesPerSec / 1024).toStringAsFixed(1)} KB/s';
    }
    return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(2)} MB/s';
  }

  static String formatBitrate(int bps) {
    if (bps <= 0) return 'N/A';
    if (bps < 1000) return '$bps bps';
    if (bps < 1000 * 1000) {
      return '${(bps / 1000).toStringAsFixed(0)} Kbps';
    }
    return '${(bps / (1000 * 1000)).toStringAsFixed(2)} Mbps';
  }
}
