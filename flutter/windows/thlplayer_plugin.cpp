#include "thlplayer_plugin.h"

#include <mfapi.h>
#include <VersionHelpers.h>

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>

#include <sstream>
#include <string>

#include "thl_player_session.h"

namespace thlplayer_flutter {

namespace {

constexpr wchar_t kMessageWindowClassName[] = L"THLPlayerFlutterMsgWindow";

int64_t GetInt64Arg(const flutter::EncodableMap& map,
                    const char* key,
                    int64_t fallback = 0) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it != map.end()) {
    if (const auto* i32 = std::get_if<int32_t>(&it->second)) {
      return static_cast<int64_t>(*i32);
    }
    if (const auto* i64 = std::get_if<int64_t>(&it->second)) {
      return *i64;
    }
    if (const auto* dval = std::get_if<double>(&it->second)) {
      return static_cast<int64_t>(*dval);
    }
  }
  return fallback;
}

double GetDoubleArg(const flutter::EncodableMap& map,
                    const char* key,
                    double fallback = 0.0) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it != map.end()) {
    if (const auto* dval = std::get_if<double>(&it->second)) {
      return *dval;
    }
    if (const auto* i32 = std::get_if<int32_t>(&it->second)) {
      return static_cast<double>(*i32);
    }
    if (const auto* i64 = std::get_if<int64_t>(&it->second)) {
      return static_cast<double>(*i64);
    }
  }
  return fallback;
}

bool GetBoolArg(const flutter::EncodableMap& map,
                const char* key,
                bool fallback = false) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it != map.end()) {
    if (const auto* bval = std::get_if<bool>(&it->second)) {
      return *bval;
    }
  }
  return fallback;
}

std::string GetStringArg(const flutter::EncodableMap& map,
                         const char* key,
                         const std::string& fallback = "") {
  auto it = map.find(flutter::EncodableValue(key));
  if (it != map.end()) {
    if (const auto* sval = std::get_if<std::string>(&it->second)) {
      return *sval;
    }
  }
  return fallback;
}

std::string QueryWindowsVersionString() {
  std::ostringstream oss;
  oss << "Windows ";
  if (IsWindows10OrGreater()) {
    oss << "10+";
  } else if (IsWindows8Point1OrGreater()) {
    oss << "8.1";
  } else if (IsWindows8OrGreater()) {
    oss << "8";
  } else {
    oss << "Desktop";
  }
  oss << " / THLPlayer 0.0.1 (Media Foundation + D3D11)";
  return oss.str();
}

}  // namespace

// static
void ThlplayerPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrarWindows* registrar) {
  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), "thlplayer",
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<ThlplayerPlugin>(registrar);

  channel->SetMethodCallHandler(
      [plugin_pointer = plugin.get()](const auto& call, auto result) {
        plugin_pointer->HandleMethodCall(call, std::move(result));
      });

  registrar->AddPlugin(std::move(plugin));
}

ThlplayerPlugin::ThlplayerPlugin(flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar) {
  if (SUCCEEDED(MFStartup(MF_VERSION))) {
    mf_initialized_ = true;
  }
  CreateMessageWindow();
}

ThlplayerPlugin::~ThlplayerPlugin() {
  for (auto& entry : sessions_) {
    if (entry.second) {
      entry.second->Dispose();
    }
  }
  sessions_.clear();

  DestroyMessageWindow();

  if (mf_initialized_) {
    MFShutdown();
    mf_initialized_ = false;
  }
}

void ThlplayerPlugin::CreateMessageWindow() {
  WNDCLASSEXW wc{};
  wc.cbSize = sizeof(WNDCLASSEXW);
  wc.lpfnWndProc = MessageWndProc;
  wc.hInstance = GetModuleHandleW(nullptr);
  wc.lpszClassName = kMessageWindowClassName;
  RegisterClassExW(&wc);

  message_hwnd_ = CreateWindowExW(
      0, kMessageWindowClassName, L"", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr,
      GetModuleHandleW(nullptr), this);
}

void ThlplayerPlugin::DestroyMessageWindow() {
  if (message_hwnd_) {
    DestroyWindow(message_hwnd_);
    message_hwnd_ = nullptr;
  }
  std::lock_guard<std::mutex> lock(task_mutex_);
  while (!pending_tasks_.empty()) {
    pending_tasks_.pop();
  }
}

void ThlplayerPlugin::RunOnPlatformThread(std::function<void()> task) {
  {
    std::lock_guard<std::mutex> lock(task_mutex_);
    pending_tasks_.push(std::move(task));
  }
  if (message_hwnd_) {
    PostMessageW(message_hwnd_, kMsgRunTasks, 0, 0);
  }
}

void ThlplayerPlugin::DrainPlatformTasks() {
  std::queue<std::function<void()>> local_queue;
  {
    std::lock_guard<std::mutex> lock(task_mutex_);
    std::swap(local_queue, pending_tasks_);
  }
  while (!local_queue.empty()) {
    auto fn = std::move(local_queue.front());
    local_queue.pop();
    if (fn) {
      fn();
    }
  }
}

// static
LRESULT CALLBACK ThlplayerPlugin::MessageWndProc(HWND hwnd,
                                                 UINT msg,
                                                 WPARAM wparam,
                                                 LPARAM lparam) {
  if (msg == WM_NCCREATE) {
    auto* cs = reinterpret_cast<CREATESTRUCTW*>(lparam);
    SetWindowLongPtrW(hwnd, GWLP_USERDATA,
                      reinterpret_cast<LONG_PTR>(cs->lpCreateParams));
    return DefWindowProcW(hwnd, msg, wparam, lparam);
  }

  auto* plugin = reinterpret_cast<ThlplayerPlugin*>(
      GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (msg == kMsgRunTasks && plugin) {
    plugin->DrainPlatformTasks();
    return 0;
  }

  return DefWindowProcW(hwnd, msg, wparam, lparam);
}

void ThlplayerPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = method_call.method_name();

  if (method == "getPlatformVersion") {
    result->Success(flutter::EncodableValue(QueryWindowsVersionString()));
    return;
  }

  flutter::EncodableMap args;
  if (const auto* arg_map =
          std::get_if<flutter::EncodableMap>(method_call.arguments())) {
    args = *arg_map;
  }

  if (method == "create") {
    HandleCreate(args, std::move(result));
    return;
  }

  if (method == "dispose") {
    HandleDispose(args, std::move(result));
    return;
  }

  int64_t player_id = GetInt64Arg(args, "playerId", -1);
  auto it = sessions_.find(player_id);
  if (it == sessions_.end() || !it->second) {
    result->Error("INVALID_PLAYER", "Player instance not found");
    return;
  }

  DispatchSessionMethod(method, args, it->second.get(), std::move(result));
}

void ThlplayerPlugin::HandleCreate(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const int64_t player_id = next_player_id_++;
  auto session = std::make_unique<THLPlayerSession>(
      player_id, args, registrar_->messenger(), registrar_->texture_registrar(),
      [this](std::function<void()> task) {
        RunOnPlatformThread(std::move(task));
      });

  const int64_t texture_id = session->texture_id();
  sessions_[player_id] = std::move(session);

  flutter::EncodableMap response;
  response[flutter::EncodableValue("playerId")] =
      flutter::EncodableValue(player_id);
  response[flutter::EncodableValue("textureId")] =
      flutter::EncodableValue(texture_id);
  result->Success(flutter::EncodableValue(std::move(response)));
}

void ThlplayerPlugin::HandleDispose(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const int64_t player_id = GetInt64Arg(args, "playerId", -1);
  auto it = sessions_.find(player_id);
  if (it != sessions_.end()) {
    if (it->second) {
      it->second->Dispose();
    }
    sessions_.erase(it);
  }
  result->Success();
}

void ThlplayerPlugin::DispatchSessionMethod(
    const std::string& method,
    const flutter::EncodableMap& args,
    THLPlayerSession* session,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (method == "prepare") {
    session->Prepare();
    result->Success();
  } else if (method == "play") {
    session->Play();
    result->Success();
  } else if (method == "pause") {
    session->Pause();
    result->Success();
  } else if (method == "stop") {
    session->Stop();
    result->Success();
  } else if (method == "seekTo") {
    int64_t pos = GetInt64Arg(args, "positionMs", 0);
    bool accurate = GetBoolArg(args, "accurate", true);
    session->SeekTo(pos, accurate);
    result->Success();
  } else if (method == "setSpeed") {
    session->SetSpeed(GetDoubleArg(args, "speed", 1.0));
    result->Success();
  } else if (method == "setVolume") {
    session->SetVolume(GetDoubleArg(args, "volume", 1.0));
    result->Success();
  } else if (method == "setPitch") {
    session->SetPitch(GetDoubleArg(args, "pitch", 1.0));
    result->Success();
  } else if (method == "setLooping") {
    session->SetLooping(GetBoolArg(args, "looping", false));
    result->Success();
  } else if (method == "getPosition") {
    result->Success(flutter::EncodableValue(session->GetPositionMs()));
  } else if (method == "getDuration") {
    result->Success(flutter::EncodableValue(session->GetDurationMs()));
  } else if (method == "getTracks") {
    result->Success(flutter::EncodableValue(session->GetTracks()));
  } else if (method == "selectTrack") {
    int32_t idx = static_cast<int32_t>(GetInt64Arg(args, "trackIndex", -1));
    session->SelectTrack(idx);
    result->Success();
  } else if (method == "closeTrack") {
    session->CloseTrack(GetStringArg(args, "type"));
    result->Success();
  } else if (method == "loadSubtitle") {
    bool ok = session->LoadSubtitle(GetStringArg(args, "url"),
                                    GetBoolArg(args, "activate", true));
    result->Success(flutter::EncodableValue(ok));
  } else if (method == "setSubtitleDelay") {
    session->SetSubtitleDelay(GetDoubleArg(args, "delaySeconds", 0.0));
    result->Success();
  } else if (method == "setAudioDelay") {
    session->SetAudioDelay(GetDoubleArg(args, "delaySeconds", 0.0));
    result->Success();
  } else if (method == "mountSecondaryAudio") {
    bool ok = session->MountSecondaryAudio(GetStringArg(args, "url"));
    result->Success(flutter::EncodableValue(ok));
  } else if (method == "unmountSecondaryAudio") {
    bool ok = session->UnmountSecondaryAudio();
    result->Success(flutter::EncodableValue(ok));
  } else if (method == "setDeinterlaceMode") {
    session->SetDeinterlaceMode(GetStringArg(args, "mode", "auto"));
    result->Success();
  } else if (method == "setRangeLoop") {
    session->SetRangeLoop(GetBoolArg(args, "enabled", false),
                          GetInt64Arg(args, "startMs", 0),
                          GetInt64Arg(args, "endMs", 0));
    result->Success();
  } else if (method == "extractEmbeddedFonts") {
    result->Success(flutter::EncodableValue(session->ExtractEmbeddedFonts()));
  } else if (method == "getStats") {
    result->Success(flutter::EncodableValue(session->GetStats()));
  } else if (method == "getMediaInfo") {
    result->Success(flutter::EncodableValue(session->GetMediaInfo()));
  } else if (method == "takeSnapshot") {
    auto png_bytes = session->TakeSnapshotPng();
    if (png_bytes.empty()) {
      result->Success();
    } else {
      result->Success(flutter::EncodableValue(std::move(png_bytes)));
    }
  } else if (method == "setColorAdjustment") {
    session->SetColorAdjustment(GetDoubleArg(args, "brightness", 1.0),
                                GetDoubleArg(args, "saturation", 1.0),
                                GetDoubleArg(args, "contrast", 1.0));
    result->Success();
  } else if (method == "setRotationDegrees") {
    session->SetRotationDegrees(GetDoubleArg(args, "degrees", 0.0));
    result->Success();
  } else {
    result->NotImplemented();
  }
}

}  // namespace thlplayer_flutter
