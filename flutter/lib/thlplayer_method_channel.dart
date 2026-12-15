import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'src/models/thl_media_info.dart';
import 'src/models/thl_player_enums.dart';
import 'src/models/thl_player_options.dart';
import 'src/models/thl_track_info.dart';
import 'thlplayer_platform_interface.dart';

/// MethodChannel & EventChannel implementation of [ThlplayerPlatform].
class MethodChannelThlplayer extends ThlplayerPlatform {
  @visibleForTesting
  final MethodChannel methodChannel = const MethodChannel('thlplayer');

  final Map<int, Stream<Map<Object?, Object?>>> _eventStreams = {};

  @override
  Future<String?> getPlatformVersion() async {
    return methodChannel.invokeMethod<String>('getPlatformVersion');
  }

  @override
  Future<THLPlayerHandle> create({
    required String url,
    Map<String, String>? headers,
    bool autoPlay = false,
    bool looping = false,
    double volume = 1.0,
    double speed = 1.0,
    THLPlayerOptions options = const THLPlayerOptions.defaultOptions(),
  }) async {
    final result = await methodChannel.invokeMapMethod<Object?, Object?>('create', {
      'url': url,
      if (headers != null && headers.isNotEmpty) 'headers': headers,
      'autoPlay': autoPlay,
      'looping': looping,
      'volume': volume,
      'speed': speed,
      'options': options.toMap(),
    });
    if (result == null) {
      throw PlatformException(
        code: 'CREATE_FAILED',
        message: 'Native create() returned null',
      );
    }
    return THLPlayerHandle(
      playerId: (result['playerId'] as num).toInt(),
      textureId: (result['textureId'] as num).toInt(),
    );
  }

  @override
  Stream<Map<Object?, Object?>> eventStream(int playerId) {
    return _eventStreams.putIfAbsent(playerId, () {
      final channel = EventChannel('thlplayer/events_$playerId');
      return channel.receiveBroadcastStream().map((event) {
        if (event is Map) {
          return Map<Object?, Object?>.from(event);
        }
        return <Object?, Object?>{};
      });
    });
  }

  @override
  Future<void> prepare(int playerId) =>
      methodChannel.invokeMethod<void>('prepare', {'playerId': playerId});

  @override
  Future<void> play(int playerId) =>
      methodChannel.invokeMethod<void>('play', {'playerId': playerId});

  @override
  Future<void> pause(int playerId) =>
      methodChannel.invokeMethod<void>('pause', {'playerId': playerId});

  @override
  Future<void> stop(int playerId) =>
      methodChannel.invokeMethod<void>('stop', {'playerId': playerId});

  @override
  Future<void> dispose(int playerId) async {
    _eventStreams.remove(playerId);
    await methodChannel.invokeMethod<void>('dispose', {'playerId': playerId});
  }

  @override
  Future<void> seekTo(int playerId, int positionMs, {bool accurate = true}) =>
      methodChannel.invokeMethod<void>('seekTo', {
        'playerId': playerId,
        'positionMs': positionMs,
        'accurate': accurate,
      });

  @override
  Future<void> setSpeed(int playerId, double speed) =>
      methodChannel.invokeMethod<void>('setSpeed', {
        'playerId': playerId,
        'speed': speed,
      });

  @override
  Future<void> setVolume(int playerId, double volume) =>
      methodChannel.invokeMethod<void>('setVolume', {
        'playerId': playerId,
        'volume': volume,
      });

  @override
  Future<void> setPitch(int playerId, double pitch) =>
      methodChannel.invokeMethod<void>('setPitch', {
        'playerId': playerId,
        'pitch': pitch,
      });

  @override
  Future<void> setLooping(int playerId, bool looping) =>
      methodChannel.invokeMethod<void>('setLooping', {
        'playerId': playerId,
        'looping': looping,
      });

  @override
  Future<int> getPosition(int playerId) async =>
      await methodChannel.invokeMethod<int>('getPosition', {'playerId': playerId}) ?? 0;

  @override
  Future<int> getDuration(int playerId) async =>
      await methodChannel.invokeMethod<int>('getDuration', {'playerId': playerId}) ?? 0;

  @override
  Future<List<THLTrackInfo>> getTracks(int playerId) async {
    final list = await methodChannel.invokeListMethod<Object?>(
      'getTracks',
      {'playerId': playerId},
    );
    if (list == null) return const [];
    return list
        .whereType<Map<Object?, Object?>>()
        .map(THLTrackInfo.fromMap)
        .toList(growable: false);
  }

  @override
  Future<void> selectTrack(int playerId, int trackIndex) =>
      methodChannel.invokeMethod<void>('selectTrack', {
        'playerId': playerId,
        'trackIndex': trackIndex,
      });

  @override
  Future<void> closeTrack(int playerId, THLTrackType type) =>
      methodChannel.invokeMethod<void>('closeTrack', {
        'playerId': playerId,
        'type': type.name,
      });

  @override
  Future<bool> loadSubtitle(int playerId, String url, {bool activate = true}) async =>
      await methodChannel.invokeMethod<bool>('loadSubtitle', {
        'playerId': playerId,
        'url': url,
        'activate': activate,
      }) ??
      false;

  @override
  Future<void> setSubtitleDelay(int playerId, double delaySeconds) =>
      methodChannel.invokeMethod<void>('setSubtitleDelay', {
        'playerId': playerId,
        'delaySeconds': delaySeconds,
      });

  @override
  Future<void> setAudioDelay(int playerId, double delaySeconds) =>
      methodChannel.invokeMethod<void>('setAudioDelay', {
        'playerId': playerId,
        'delaySeconds': delaySeconds,
      });

  @override
  Future<bool> mountSecondaryAudio(int playerId, String url) async =>
      await methodChannel.invokeMethod<bool>('mountSecondaryAudio', {
        'playerId': playerId,
        'url': url,
      }) ??
      false;

  @override
  Future<bool> unmountSecondaryAudio(int playerId) async =>
      await methodChannel.invokeMethod<bool>('unmountSecondaryAudio', {
        'playerId': playerId,
      }) ??
      false;

  @override
  Future<void> setDeinterlaceMode(int playerId, THLDeinterlaceMode mode) =>
      methodChannel.invokeMethod<void>('setDeinterlaceMode', {
        'playerId': playerId,
        'mode': mode.wireValue,
      });

  @override
  Future<void> setRangeLoop(
    int playerId, {
    required bool enabled,
    required int startMs,
    required int endMs,
  }) =>
      methodChannel.invokeMethod<void>('setRangeLoop', {
        'playerId': playerId,
        'enabled': enabled,
        'startMs': startMs,
        'endMs': endMs,
      });

  @override
  Future<List<String>> extractEmbeddedFonts(int playerId) async {
    final list = await methodChannel.invokeListMethod<String>(
      'extractEmbeddedFonts',
      {'playerId': playerId},
    );
    return list ?? const [];
  }

  @override
  Future<THLPlayerStats> getStats(int playerId) async {
    final map = await methodChannel.invokeMapMethod<Object?, Object?>(
      'getStats',
      {'playerId': playerId},
    );
    return THLPlayerStats.fromMap(map ?? const {});
  }

  @override
  Future<THLMediaInfo> getMediaInfo(int playerId) async {
    final map = await methodChannel.invokeMapMethod<Object?, Object?>(
      'getMediaInfo',
      {'playerId': playerId},
    );
    return THLMediaInfo.fromMap(map ?? const {});
  }

  @override
  Future<Uint8List?> takeSnapshot(int playerId) =>
      methodChannel.invokeMethod<Uint8List>('takeSnapshot', {'playerId': playerId});

  @override
  Future<void> setColorAdjustment(
    int playerId, {
    double brightness = 1.0,
    double saturation = 1.0,
    double contrast = 1.0,
  }) =>
      methodChannel.invokeMethod<void>('setColorAdjustment', {
        'playerId': playerId,
        'brightness': brightness,
        'saturation': saturation,
        'contrast': contrast,
      });

  @override
  Future<void> setRotationDegrees(int playerId, double degrees) =>
      methodChannel.invokeMethod<void>('setRotationDegrees', {
        'playerId': playerId,
        'degrees': degrees,
      });

  @override
  Future<void> setSuppressSubtitleRendering(int playerId, bool suppress) =>
      methodChannel.invokeMethod<void>('setSuppressSubtitleRendering', {
        'playerId': playerId,
        'suppress': suppress,
      });
}
