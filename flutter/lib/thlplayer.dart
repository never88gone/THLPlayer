export 'src/controller/thl_player_controller.dart';
export 'src/models/thl_media_info.dart';
export 'src/models/thl_player_enums.dart';
export 'src/models/thl_player_options.dart';
export 'src/models/thl_player_state.dart';
export 'src/models/thl_player_theme.dart';
export 'src/models/thl_track_info.dart';
export 'src/subtitle/thl_subtitle_parser.dart';
export 'src/widgets/thl_control_sheets.dart';
export 'src/widgets/thl_debug_overlay.dart';
export 'src/widgets/thl_formatters.dart';
export 'src/widgets/thl_fullscreen_page.dart';
export 'src/widgets/thl_liquid_glass.dart';
export 'src/widgets/thl_video_controls.dart';
export 'src/widgets/thl_video_view.dart';
export 'thlplayer_platform_interface.dart';

import 'thlplayer_platform_interface.dart';

/// Top-level helper class for querying native THLPlayer environment metadata.
class Thlplayer {
  const Thlplayer();

  Future<String?> getPlatformVersion() {
    return ThlplayerPlatform.instance.getPlatformVersion();
  }
}
