import 'dart:typed_data';

import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'src/models/thl_media_info.dart';
import 'src/models/thl_player_enums.dart';
import 'src/models/thl_player_options.dart';
import 'src/models/thl_track_info.dart';
import 'thlplayer_method_channel.dart';

/// Handle returned when creating a native player instance.
class THLPlayerHandle {
  const THLPlayerHandle({
    required this.playerId,
    required this.textureId,
  });

  final int playerId;
  final int textureId;
}

/// Abstract platform interface for THLPlayer native bindings.
abstract class ThlplayerPlatform extends PlatformInterface {
  ThlplayerPlatform() : super(token: _token);

  static final Object _token = Object();

  static ThlplayerPlatform _instance = MethodChannelThlplayer();

  static ThlplayerPlatform get instance => _instance;

  static set instance(ThlplayerPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('getPlatformVersion() has not been implemented.');
  }

  Future<THLPlayerHandle> create({
    required String url,
    Map<String, String>? headers,
    bool autoPlay = false,
    bool looping = false,
    double volume = 1.0,
    double speed = 1.0,
    THLPlayerOptions options = const THLPlayerOptions.defaultOptions(),
  });

  Stream<Map<Object?, Object?>> eventStream(int playerId);

  Future<void> prepare(int playerId);
  Future<void> play(int playerId);
  Future<void> pause(int playerId);
  Future<void> stop(int playerId);
  Future<void> dispose(int playerId);

  Future<void> seekTo(int playerId, int positionMs, {bool accurate = true});
  Future<void> setSpeed(int playerId, double speed);
  Future<void> setVolume(int playerId, double volume);
  Future<void> setPitch(int playerId, double pitch);
  Future<void> setLooping(int playerId, bool looping);

  Future<int> getPosition(int playerId);
  Future<int> getDuration(int playerId);

  Future<List<THLTrackInfo>> getTracks(int playerId);
  Future<void> selectTrack(int playerId, int trackIndex);
  Future<void> closeTrack(int playerId, THLTrackType type);

  Future<bool> loadSubtitle(int playerId, String url, {bool activate = true});
  Future<void> setSubtitleDelay(int playerId, double delaySeconds);
  Future<void> setAudioDelay(int playerId, double delaySeconds);

  Future<bool> mountSecondaryAudio(int playerId, String url);
  Future<bool> unmountSecondaryAudio(int playerId);

  Future<void> setDeinterlaceMode(int playerId, THLDeinterlaceMode mode);
  Future<void> setRangeLoop(
    int playerId, {
    required bool enabled,
    required int startMs,
    required int endMs,
  });

  Future<List<String>> extractEmbeddedFonts(int playerId);
  Future<THLPlayerStats> getStats(int playerId);
  Future<THLMediaInfo> getMediaInfo(int playerId);
  Future<Uint8List?> takeSnapshot(int playerId);
  Future<void> setColorAdjustment(
    int playerId, {
    double brightness = 1.0,
    double saturation = 1.0,
    double contrast = 1.0,
  });
  Future<void> setRotationDegrees(int playerId, double degrees);

  Future<void> setSuppressSubtitleRendering(int playerId, bool suppress) async {}
}
