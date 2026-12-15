import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controller/thl_player_controller.dart';
import '../models/thl_player_theme.dart';
import 'thl_video_view.dart';

/// Pushes a fullscreen playback route using Flutter UI controls.
Future<void> pushTHLFullscreenPlayer({
  required BuildContext context,
  required THLPlayerController controller,
  String? title,
  THLPlayerTheme? theme,
  Color? accentColor,
  bool showDebugOverlay = false,
  Duration controlsAutoHideDelay = const Duration(seconds: 4),
}) async {
  final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  if (isMobile) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  if (!context.mounted) return;
  await Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: true,
      pageBuilder: (_, _, _) => THLFullscreenPage(
        controller: controller,
        title: title,
        theme: theme,
        accentColor: accentColor,
        showDebugOverlay: showDebugOverlay,
        controlsAutoHideDelay: controlsAutoHideDelay,
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );

  if (isMobile) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }
}

/// Fullscreen route hosting [THLVideoView] with fullscreen state toggled on.
class THLFullscreenPage extends StatelessWidget {
  const THLFullscreenPage({
    super.key,
    required this.controller,
    this.title,
    this.theme,
    this.accentColor,
    this.showDebugOverlay = false,
    this.controlsAutoHideDelay = const Duration(seconds: 4),
  });

  final THLPlayerController controller;
  final String? title;
  final THLPlayerTheme? theme;
  final Color? accentColor;
  final bool showDebugOverlay;
  final Duration controlsAutoHideDelay;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        top: false,
        bottom: false,
        child: THLVideoView(
          controller: controller,
          title: title,
          isFullscreen: true,
          theme: theme,
          accentColor: accentColor,
          showDebugOverlay: showDebugOverlay,
          controlsAutoHideDelay: controlsAutoHideDelay,
          onToggleFullscreen: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }
}
