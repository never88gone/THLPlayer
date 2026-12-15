#include "include/thlplayer_flutter/thlplayer_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "thlplayer_plugin.h"

void ThlplayerPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  thlplayer_flutter::ThlplayerPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
