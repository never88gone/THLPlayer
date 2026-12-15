#ifndef FLUTTER_PLUGIN_THLPLAYER_PLUGIN_H_
#define FLUTTER_PLUGIN_THLPLAYER_PLUGIN_H_

#include <windows.h>

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <queue>
#include <unordered_map>

namespace thlplayer_flutter {

class THLPlayerSession;

class ThlplayerPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* registrar);

  explicit ThlplayerPlugin(flutter::PluginRegistrarWindows* registrar);
  virtual ~ThlplayerPlugin();

  ThlplayerPlugin(const ThlplayerPlugin&) = delete;
  ThlplayerPlugin& operator=(const ThlplayerPlugin&) = delete;

  // Marshals a callback to run safely on the Flutter Windows platform/UI thread.
  void RunOnPlatformThread(std::function<void()> task);

 private:
  static constexpr UINT kMsgRunTasks = WM_APP + 101;

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleCreate(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleDispose(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void DispatchSessionMethod(
      const std::string& method,
      const flutter::EncodableMap& args,
      THLPlayerSession* session,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void CreateMessageWindow();
  void DestroyMessageWindow();
  void DrainPlatformTasks();
  static LRESULT CALLBACK MessageWndProc(HWND hwnd, UINT msg, WPARAM wparam,
                                         LPARAM lparam);

  flutter::PluginRegistrarWindows* registrar_;
  std::unordered_map<int64_t, std::unique_ptr<THLPlayerSession>> sessions_;
  int64_t next_player_id_ = 1;

  HWND message_hwnd_ = nullptr;
  std::mutex task_mutex_;
  std::queue<std::function<void()>> pending_tasks_;
  bool mf_initialized_ = false;
};

}  // namespace thlplayer_flutter

#endif  // FLUTTER_PLUGIN_THLPLAYER_PLUGIN_H_
