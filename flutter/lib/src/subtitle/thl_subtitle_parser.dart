import 'dart:convert';
import 'dart:io';

/// Single subtitle cue entry parsed from SRT or WebVTT.
class THLSubtitleCue {
  const THLSubtitleCue({
    required this.start,
    required this.end,
    required this.text,
  });

  final Duration start;
  final Duration end;
  final String text;
}

/// Lightweight SRT / WebVTT parser for Flutter-rendered external subtitles.
class THLSubtitleParser {
  static final RegExp _timeLineRegex = RegExp(
    r'(\d{1,2}:)?\d{2}:\d{2}[.,]\d{1,3}\s*-->\s*(\d{1,2}:)?\d{2}:\d{2}[.,]\d{1,3}',
  );
  static final RegExp _htmlTagRegex = RegExp(r'<[^>]+>');
  static final RegExp _assTagRegex = RegExp(r'\{[^}]+\}');

  static List<THLSubtitleCue> parse(String content) {
    final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final blocks = normalized.split(RegExp(r'\n{2,}'));
    final cues = <THLSubtitleCue>[];

    for (final rawBlock in blocks) {
      final lines = rawBlock
          .split('\n')
          .map((l) => l.trimRight())
          .where((l) => l.isNotEmpty)
          .toList();
      if (lines.isEmpty) continue;

      final timeIdx = lines.indexWhere((line) => _timeLineRegex.hasMatch(line));
      if (timeIdx < 0 || timeIdx + 1 >= lines.length) continue;

      final timeParts = lines[timeIdx].split('-->');
      if (timeParts.length < 2) continue;

      final start = _parseTimestamp(timeParts[0].trim());
      final endRaw = timeParts[1].trim().split(RegExp(r'\s+')).first;
      final end = _parseTimestamp(endRaw);
      if (start == null || end == null || end <= start) continue;

      final body = lines
          .sublist(timeIdx + 1)
          .join('\n')
          .replaceAll(_htmlTagRegex, '')
          .replaceAll(_assTagRegex, '')
          .trim();
      if (body.isNotEmpty) {
        cues.add(THLSubtitleCue(start: start, end: end, text: body));
      }
    }

    cues.sort((a, b) => a.start.compareTo(b.start));
    return cues;
  }

  static Future<List<THLSubtitleCue>> loadFromSource(String source) async {
    final trimmed = source.trim();
    if (trimmed.isEmpty) return const [];

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final client = HttpClient();
      try {
        final request = await client.getUrl(Uri.parse(trimmed));
        final response = await request.close();
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final body = await response.transform(utf8.decoder).join();
          return parse(body);
        }
      } finally {
        client.close();
      }
      return const [];
    }

    final filePath =
        trimmed.startsWith('file://') ? Uri.parse(trimmed).toFilePath() : trimmed;
    final file = File(filePath);
    if (!await file.exists()) return const [];
    final content = await file.readAsString();
    return parse(content);
  }

  static String? findCueText(
    List<THLSubtitleCue> cues,
    Duration position, {
    Duration offset = Duration.zero,
  }) {
    if (cues.isEmpty) return null;
    final target = position - offset;
    int low = 0;
    int high = cues.length - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final cue = cues[mid];
      if (target < cue.start) {
        high = mid - 1;
      } else if (target > cue.end) {
        low = mid + 1;
      } else {
        return cue.text;
      }
    }
    return null;
  }

  static Duration? _parseTimestamp(String raw) {
    final cleaned = raw.replaceAll(',', '.');
    final dotSplit = cleaned.split('.');
    final timePart = dotSplit[0];
    final msPart = dotSplit.length > 1 ? dotSplit[1] : '0';
    final segments = timePart.split(':');

    int hours = 0;
    int minutes = 0;
    int seconds = 0;
    if (segments.length == 3) {
      hours = int.tryParse(segments[0]) ?? 0;
      minutes = int.tryParse(segments[1]) ?? 0;
      seconds = int.tryParse(segments[2]) ?? 0;
    } else if (segments.length == 2) {
      minutes = int.tryParse(segments[0]) ?? 0;
      seconds = int.tryParse(segments[1]) ?? 0;
    } else {
      return null;
    }

    final paddedMs = msPart.padRight(3, '0').substring(0, 3);
    final millis = int.tryParse(paddedMs) ?? 0;
    return Duration(
      hours: hours,
      minutes: minutes,
      seconds: seconds,
      milliseconds: millis,
    );
  }
}
