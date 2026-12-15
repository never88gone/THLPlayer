import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:thlplayer_flutter/thlplayer.dart';
import 'package:thlplayer_flutter/thlplayer_method_channel.dart';

class FakeThlplayerPlatform
    with MockPlatformInterfaceMixin
    implements ThlplayerPlatform {
  final List<String> calls = [];
  final StreamController<Map<Object?, Object?>> events =
      StreamController<Map<Object?, Object?>>.broadcast();

  @override
  Future<String?> getPlatformVersion() async => 'THLPlayer-Test';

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
    calls.add('create:$url');
    return const THLPlayerHandle(playerId: 1, textureId: 10);
  }

  @override
  Stream<Map<Object?, Object?>> eventStream(int playerId) => events.stream;

  @override
  Future<void> prepare(int playerId) async {
    calls.add('prepare');
    events.add({
      'event': 'prepared',
      'durationMs': 120000,
      'width': 1920,
      'height': 1080,
      'tracks': [
        {
          'index': 0,
          'type': 'video',
          'title': 'Main Video',
          'language': 'und',
          'codecName': 'hevc',
          'width': 1920,
          'height': 1080,
          'sampleRate': 0,
          'bitrate': 4500000,
          'selected': true,
        },
        {
          'index': 1,
          'type': 'audio',
          'title': 'English',
          'language': 'eng',
          'codecName': 'aac',
          'width': 0,
          'height': 0,
          'sampleRate': 48000,
          'bitrate': 128000,
          'selected': true,
        },
      ],
    });
  }

  @override
  Future<void> play(int playerId) async {
    calls.add('play');
    events.add({'event': 'playbackState', 'state': 'playing', 'isPlaying': true});
  }

  @override
  Future<void> pause(int playerId) async {
    calls.add('pause');
    events.add({'event': 'playbackState', 'state': 'paused', 'isPlaying': false});
  }

  @override
  Future<void> stop(int playerId) async => calls.add('stop');

  @override
  Future<void> dispose(int playerId) async {
    calls.add('dispose');
    unawaited(events.close());
  }

  @override
  Future<void> seekTo(int playerId, int positionMs, {bool accurate = true}) async {
    calls.add('seekTo:$positionMs:$accurate');
  }

  @override
  Future<void> setSpeed(int playerId, double speed) async {
    calls.add('setSpeed:$speed');
  }

  @override
  Future<void> setVolume(int playerId, double volume) async {
    calls.add('setVolume:$volume');
  }

  @override
  Future<void> setPitch(int playerId, double pitch) async {}

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<int> getPosition(int playerId) async => 0;

  @override
  Future<int> getDuration(int playerId) async => 120000;

  @override
  Future<List<THLTrackInfo>> getTracks(int playerId) async => const [];

  @override
  Future<void> selectTrack(int playerId, int trackIndex) async {}

  @override
  Future<void> closeTrack(int playerId, THLTrackType type) async {}

  @override
  Future<bool> loadSubtitle(int playerId, String url, {bool activate = true}) async => true;

  @override
  Future<void> setSubtitleDelay(int playerId, double delaySeconds) async {}

  @override
  Future<void> setAudioDelay(int playerId, double delaySeconds) async {}

  @override
  Future<bool> mountSecondaryAudio(int playerId, String url) async => true;

  @override
  Future<bool> unmountSecondaryAudio(int playerId) async => true;

  @override
  Future<void> setDeinterlaceMode(int playerId, THLDeinterlaceMode mode) async {}

  @override
  Future<void> setRangeLoop(
    int playerId, {
    required bool enabled,
    required int startMs,
    required int endMs,
  }) async {}

  @override
  Future<List<String>> extractEmbeddedFonts(int playerId) async => const ['NotoSans'];

  @override
  Future<THLPlayerStats> getStats(int playerId) async => const THLPlayerStats(
        fpsAtOutput: 60.0,
        isHardwareDecoding: true,
        videoDecoder: 'VideoToolbox',
      );

  @override
  Future<THLMediaInfo> getMediaInfo(int playerId) async => const THLMediaInfo();

  @override
  Future<Uint8List?> takeSnapshot(int playerId) async => null;

  @override
  Future<void> setColorAdjustment(
    int playerId, {
    double brightness = 1.0,
    double saturation = 1.0,
    double contrast = 1.0,
  }) async {}

  @override
  Future<void> setRotationDegrees(int playerId, double degrees) async {}
}

void main() {
  final ThlplayerPlatform initialPlatform = ThlplayerPlatform.instance;

  test('MethodChannelThlplayer is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelThlplayer>());
  });

  test('THLPlayerController lifecycle and controls', () async {
    final fake = FakeThlplayerPlatform();
    ThlplayerPlatform.instance = fake;

    expect(await const Thlplayer().getPlatformVersion(), 'THLPlayer-Test');

    final controller = THLPlayerController.network('https://example.com/v.mp4');
    await controller.initialize();
    await Future<void>.delayed(Duration.zero);

    expect(controller.value.isInitialized, isTrue);
    expect(controller.value.textureId, 10);
    expect(controller.value.duration, const Duration(minutes: 2));
    expect(controller.value.videoWidth, 1920);
    expect(controller.value.audioTracks.length, 1);

    await controller.play();
    await Future<void>.delayed(Duration.zero);
    expect(controller.value.isPlaying, isTrue);

    await controller.setSpeed(1.5);
    expect(controller.value.speed, 1.5);

    await controller.seekTo(const Duration(seconds: 30));
    expect(controller.value.position, const Duration(seconds: 30));

    await controller.mountSecondaryAudio('https://example.com/a2.aac');
    expect(controller.value.secondaryAudioUrl, 'https://example.com/a2.aac');

    await controller.dispose();
    expect(fake.calls, contains('dispose'));
  });

  test('THLSubtitleParser parses SRT and VTT cues accurately', () {
    const srt = '''
1
00:00:01,000 --> 00:00:03,500
Hello <b>THLPlayer</b>

2
00:00:05,000 --> 00:00:08,000
{\\an8}Second line
''';
    final cues = THLSubtitleParser.parse(srt);
    expect(cues.length, 2);
    expect(cues[0].text, 'Hello THLPlayer');
    expect(cues[1].text, 'Second line');

    expect(
      THLSubtitleParser.findCueText(cues, const Duration(seconds: 2)),
      'Hello THLPlayer',
    );
    expect(
      THLSubtitleParser.findCueText(cues, const Duration(seconds: 4)),
      isNull,
    );
  });

  testWidgets('THLVideoView renders Flutter controls overlay', (tester) async {
    final fake = FakeThlplayerPlatform();
    ThlplayerPlatform.instance = fake;

    final controller = THLPlayerController.network('https://example.com/v.mp4');
    await tester.runAsync(() => controller.initialize());
    await tester.pump();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 225,
            child: THLVideoView(
              controller: controller,
              title: 'Demo Video',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Demo Video'), findsOneWidget);
    expect(find.text('1080p'), findsOneWidget);
    expect(find.text('1.0x'), findsOneWidget);
    expect(find.text('轨道'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(() => controller.dispose());
  });

  testWidgets(
      'THLVideoView toggles Liquid Glass debug overlay and resolves accentColor',
      (tester) async {
    final fake = FakeThlplayerPlatform();
    ThlplayerPlatform.instance = fake;

    const customAccent = Color(0xFF10B981);
    final controller = THLPlayerController.network('https://example.com/v.mp4');
    await tester.runAsync(() => controller.initialize());
    await tester.pump();

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(primary: Color(0xFF3B82F6)),
        ),
        home: Scaffold(
          body: SizedBox(
            width: 520,
            height: 300,
            child: THLVideoView(
              controller: controller,
              title: 'Liquid Glass Demo',
              accentColor: customAccent,
              theme: const THLPlayerTheme(
                enableLiquidGlass: true,
                glassBlurSigma: 20.0,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Accent color applies to Slider active track
    final sliderTheme = tester.widget<SliderTheme>(find.byType(SliderTheme));
    expect(sliderTheme.data.activeTrackColor, customAccent);

    // Debug overlay initially hidden, then opened by tapping top bar icon
    expect(find.text('调试监视器'), findsNothing);
    await tester.tap(find.byTooltip('调试监视器'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(find.text('调试监视器'), findsOneWidget);
    expect(find.text('HW'), findsOneWidget);
    expect(find.text('VideoToolbox'), findsOneWidget);

    // Close debug overlay from HUD close button
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(find.text('调试监视器'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(() => controller.dispose());
  });
}
