import 'thl_player_enums.dart';

/// Describes a video, audio, or subtitle stream track reported by the engine.
class THLTrackInfo {
  const THLTrackInfo({
    required this.index,
    required this.type,
    required this.title,
    required this.language,
    required this.codecName,
    required this.width,
    required this.height,
    required this.sampleRate,
    required this.bitrate,
    required this.selected,
  });

  factory THLTrackInfo.fromMap(Map<Object?, Object?> map) {
    return THLTrackInfo(
      index: (map['index'] as num?)?.toInt() ?? -1,
      type: THLTrackType.fromWire(map['type'] as String?),
      title: (map['title'] as String?) ?? '',
      language: (map['language'] as String?) ?? '',
      codecName: (map['codecName'] as String?) ?? '',
      width: (map['width'] as num?)?.toInt() ?? 0,
      height: (map['height'] as num?)?.toInt() ?? 0,
      sampleRate: (map['sampleRate'] as num?)?.toInt() ?? 0,
      bitrate: (map['bitrate'] as num?)?.toInt() ?? 0,
      selected: (map['selected'] as bool?) ?? false,
    );
  }

  final int index;
  final THLTrackType type;
  final String title;
  final String language;
  final String codecName;
  final int width;
  final int height;
  final int sampleRate;
  final int bitrate;
  final bool selected;

  String get displayLabel {
    final parts = <String>[];
    if (title.isNotEmpty) {
      parts.add(title);
    }
    if (language.isNotEmpty && language != 'und') {
      parts.add(language.toUpperCase());
    }
    if (codecName.isNotEmpty) {
      parts.add(codecName.toUpperCase());
    }
    if (type == THLTrackType.video && width > 0 && height > 0) {
      parts.add('${width}x$height');
    } else if (type == THLTrackType.audio && sampleRate > 0) {
      parts.add('${(sampleRate / 1000).toStringAsFixed(1)}kHz');
    }
    if (parts.isEmpty) {
      return '轨道 #$index';
    }
    return parts.join(' · ');
  }

  THLTrackInfo copyWith({bool? selected}) {
    return THLTrackInfo(
      index: index,
      type: type,
      title: title,
      language: language,
      codecName: codecName,
      width: width,
      height: height,
      sampleRate: sampleRate,
      bitrate: bitrate,
      selected: selected ?? this.selected,
    );
  }
}
