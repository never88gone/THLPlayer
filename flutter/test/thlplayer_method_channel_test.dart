import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thlplayer_flutter/thlplayer.dart';
import 'package:thlplayer_flutter/thlplayer_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final MethodChannelThlplayer platform = MethodChannelThlplayer();
  const MethodChannel channel = MethodChannel('thlplayer');
  final List<MethodCall> log = [];

  setUp(() {
    log.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      log.add(methodCall);
      switch (methodCall.method) {
        case 'getPlatformVersion':
          return '42';
        case 'create':
          return {'playerId': 7, 'textureId': 99};
        case 'getPosition':
          return 1250;
        case 'getDuration':
          return 60000;
        case 'getTracks':
          return <Object?>[];
        case 'getStats':
          return <String, Object?>{'fpsAtOutput': 59.9, 'isHardwareDecoding': true};
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('getPlatformVersion', () async {
    expect(await platform.getPlatformVersion(), '42');
  });

  test('create and control calls serialize expected arguments', () async {
    final handle = await platform.create(
      url: 'https://example.com/movie.mp4',
      autoPlay: true,
      options: const THLPlayerOptions(deinterlaceMode: THLDeinterlaceMode.bwdif),
    );
    expect(handle.playerId, 7);
    expect(handle.textureId, 99);

    await platform.seekTo(7, 5000, accurate: true);
    await platform.setDeinterlaceMode(7, THLDeinterlaceMode.hardwareMetal);
    final stats = await platform.getStats(7);
    expect(stats.fpsAtOutput, 59.9);
    expect(stats.isHardwareDecoding, isTrue);

    expect(log.map((c) => c.method).toList(), [
      'create',
      'seekTo',
      'setDeinterlaceMode',
      'getStats',
    ]);
  });
}
