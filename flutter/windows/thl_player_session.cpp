#include "thl_player_session.h"

#include <audioclient.h>
#include <comdef.h>
#include <d3d10.h>
#include <mfidl.h>
#include <mferror.h>
#include <propvarutil.h>
#include <shlwapi.h>
#include <wincodec.h>

#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cmath>
#include <cstring>

namespace thlplayer_flutter {

namespace {

using Microsoft::WRL::ComPtr;

std::string GetStringArg(const flutter::EncodableMap& map,
                         const char* key,
                         const std::string& fallback = "") {
  auto it = map.find(flutter::EncodableValue(key));
  if (it != map.end()) {
    if (const auto* val = std::get_if<std::string>(&it->second)) {
      return *val;
    }
  }
  return fallback;
}

bool GetBoolArg(const flutter::EncodableMap& map,
                const char* key,
                bool fallback = false) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it != map.end()) {
    if (const auto* val = std::get_if<bool>(&it->second)) {
      return *val;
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
    if (const auto* ival = std::get_if<int32_t>(&it->second)) {
      return static_cast<double>(*ival);
    }
    if (const auto* lval = std::get_if<int64_t>(&it->second)) {
      return static_cast<double>(*lval);
    }
  }
  return fallback;
}

struct PixelBufferFrame {
  std::vector<uint8_t> rgba;
  size_t width = 0;
  size_t height = 0;
};

struct PixelBufferReleaseContext {
  std::shared_ptr<PixelBufferFrame> frame;
  FlutterDesktopPixelBuffer descriptor{};
};

void ReleasePixelBufferCallback(void* context) {
  delete static_cast<PixelBufferReleaseContext*>(context);
}

inline uint8_t ClampByte(double v) {
  if (v <= 0.0) return 0;
  if (v >= 255.0) return 255;
  return static_cast<uint8_t>(v + 0.5);
}

std::string MediaEngineErrorMessage(DWORD_PTR err_code) {
  switch (err_code) {
    case MF_MEDIA_ENGINE_ERR_ABORTED:
      return "Media playback aborted";
    case MF_MEDIA_ENGINE_ERR_NETWORK:
      return "Network error while loading media";
    case MF_MEDIA_ENGINE_ERR_DECODE:
      return "Media decoding error";
    case MF_MEDIA_ENGINE_ERR_SRC_NOT_SUPPORTED:
      return "Media source or codec not supported";
    case MF_MEDIA_ENGINE_ERR_ENCRYPTED:
      return "Encrypted media is not supported";
    default:
      return "Unknown Media Foundation playback error";
  }
}

}  // namespace

// COM callback receiver for primary IMFMediaEngine.
class THLPlayerSession::MediaEngineNotify : public IMFMediaEngineNotify {
 public:
  explicit MediaEngineNotify(THLPlayerSession* session) : session_(session) {}

  void Detach() {
    std::lock_guard<std::mutex> lock(mutex_);
    session_ = nullptr;
  }

  STDMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
    if (!ppv) return E_POINTER;
    if (riid == __uuidof(IUnknown) || riid == __uuidof(IMFMediaEngineNotify)) {
      *ppv = static_cast<IMFMediaEngineNotify*>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }

  STDMETHODIMP_(ULONG) AddRef() override {
    return static_cast<ULONG>(ref_count_.fetch_add(1) + 1);
  }

  STDMETHODIMP_(ULONG) Release() override {
    ULONG count = static_cast<ULONG>(ref_count_.fetch_sub(1) - 1);
    if (count == 0) {
      delete this;
    }
    return count;
  }

  STDMETHODIMP EventNotify(DWORD event, DWORD_PTR param1, DWORD param2) override {
    THLPlayerSession* target = nullptr;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      target = session_;
    }
    if (target) {
      target->OnMediaEngineEvent(event, param1, param2);
    }
    return S_OK;
  }

 private:
  ~MediaEngineNotify() = default;
  std::atomic<LONG> ref_count_{1};
  std::mutex mutex_;
  THLPlayerSession* session_;
};

// Lightweight COM callback receiver for optional secondary audio IMFMediaEngine.
class THLPlayerSession::SecondaryAudioNotify : public IMFMediaEngineNotify {
 public:
  SecondaryAudioNotify() = default;

  STDMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
    if (!ppv) return E_POINTER;
    if (riid == __uuidof(IUnknown) || riid == __uuidof(IMFMediaEngineNotify)) {
      *ppv = static_cast<IMFMediaEngineNotify*>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }

  STDMETHODIMP_(ULONG) AddRef() override {
    return static_cast<ULONG>(ref_count_.fetch_add(1) + 1);
  }

  STDMETHODIMP_(ULONG) Release() override {
    ULONG count = static_cast<ULONG>(ref_count_.fetch_sub(1) - 1);
    if (count == 0) {
      delete this;
    }
    return count;
  }

  STDMETHODIMP EventNotify(DWORD /*event*/, DWORD_PTR /*param1*/,
                           DWORD /*param2*/) override {
    return S_OK;
  }

 private:
  ~SecondaryAudioNotify() = default;
  std::atomic<LONG> ref_count_{1};
};

THLPlayerSession::THLPlayerSession(
    int64_t player_id,
    const flutter::EncodableMap& args,
    flutter::BinaryMessenger* messenger,
    flutter::TextureRegistrar* texture_registrar,
    PlatformThreadPoster post_to_platform)
    : player_id_(player_id),
      texture_registrar_(texture_registrar),
      post_to_platform_(std::move(post_to_platform)),
      alive_token_(std::make_shared<std::atomic<bool>>(true)) {
  source_url_ = GetStringArg(args, "url");
  auto_play_ = GetBoolArg(args, "autoPlay", false);
  looping_ = GetBoolArg(args, "looping", false);
  volume_.store(std::clamp(GetDoubleArg(args, "volume", 1.0), 0.0, 1.0));
  speed_.store(std::clamp(GetDoubleArg(args, "speed", 1.0), 0.25, 4.0));

  auto opts_it = args.find(flutter::EncodableValue("options"));
  if (opts_it != args.end()) {
    if (const auto* opts = std::get_if<flutter::EncodableMap>(&opts_it->second)) {
      hardware_decode_requested_ = GetBoolArg(*opts, "hardwareDecode", true);
      accurate_seek_ = GetBoolArg(*opts, "accurateSeek", true);
      deinterlace_mode_ = GetStringArg(*opts, "deinterlaceMode", "auto");
      secondary_audio_url_ = GetStringArg(*opts, "secondaryAudioUrl", "");
    }
  }

  // Register Flutter PixelBufferTexture.
  texture_variant_ = std::make_unique<flutter::TextureVariant>(
      flutter::PixelBufferTexture(
          [this](size_t width, size_t height) -> const FlutterDesktopPixelBuffer* {
            return CopyPixelBuffer(width, height);
          }));
  texture_id_ = texture_registrar_->RegisterTexture(texture_variant_.get());

  // Set up EventChannel: thlplayer/events_<playerId>
  std::string channel_name = "thlplayer/events_" + std::to_string(player_id_);
  event_channel_ = std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
      messenger, channel_name, &flutter::StandardMethodCodec::GetInstance());

  auto handler = std::make_unique<
      flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
      [this](const flutter::EncodableValue* /*arguments*/,
             std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& events)
          -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
        {
          std::lock_guard<std::mutex> lock(sink_mutex_);
          event_sink_ = std::move(events);
        }
        EmitCurrentStateSnapshot();
        return nullptr;
      },
      [this](const flutter::EncodableValue* /*arguments*/)
          -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
        std::lock_guard<std::mutex> lock(sink_mutex_);
        event_sink_.reset();
        return nullptr;
      });
  event_channel_->SetStreamHandler(std::move(handler));

  InitializeD3D11(hardware_decode_requested_);
  InitializeMediaEngine();
}

THLPlayerSession::~THLPlayerSession() {
  Dispose();
}

ComPtr<IMFMediaEngine> THLPlayerSession::GetMediaEngine() {
  std::lock_guard<std::mutex> lock(engine_mutex_);
  return media_engine_;
}

ComPtr<IMFMediaEngineEx> THLPlayerSession::GetMediaEngineEx() {
  std::lock_guard<std::mutex> lock(engine_mutex_);
  return media_engine_ex_;
}

bool THLPlayerSession::InitializeD3D11(bool prefer_hardware) {
  static constexpr D3D_FEATURE_LEVEL kFeatureLevels[] = {
      D3D_FEATURE_LEVEL_11_1,
      D3D_FEATURE_LEVEL_11_0,
      D3D_FEATURE_LEVEL_10_1,
      D3D_FEATURE_LEVEL_10_0,
  };

  HRESULT hr = E_FAIL;
  if (prefer_hardware) {
    UINT flags = D3D11_CREATE_DEVICE_BGRA_SUPPORT | D3D11_CREATE_DEVICE_VIDEO_SUPPORT;
    hr = D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, flags,
                           kFeatureLevels, ARRAYSIZE(kFeatureLevels),
                           D3D11_SDK_VERSION, &d3d_device_, nullptr,
                           &d3d_context_);
    if (FAILED(hr)) {
      flags = D3D11_CREATE_DEVICE_BGRA_SUPPORT;
      hr = D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, flags,
                             kFeatureLevels, ARRAYSIZE(kFeatureLevels),
                             D3D11_SDK_VERSION, &d3d_device_, nullptr,
                             &d3d_context_);
    }
    if (SUCCEEDED(hr)) {
      using_hardware_decode_.store(true);
    }
  }

  if (FAILED(hr)) {
    UINT flags = D3D11_CREATE_DEVICE_BGRA_SUPPORT;
    hr = D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_WARP, nullptr, flags,
                           kFeatureLevels, ARRAYSIZE(kFeatureLevels),
                           D3D11_SDK_VERSION, &d3d_device_, nullptr,
                           &d3d_context_);
    using_hardware_decode_.store(false);
    if (SUCCEEDED(hr) && prefer_hardware) {
      flutter::EncodableMap payload;
      payload[flutter::EncodableValue("event")] =
          flutter::EncodableValue("decoderFallback");
      payload[flutter::EncodableValue("reason")] = flutter::EncodableValue(
          "D3D11 hardware device unavailable; fell back to WARP software renderer");
      SendEvent(std::move(payload));
    }
  }

  if (FAILED(hr) || !d3d_device_) {
    return false;
  }

  ComPtr<ID3D10Multithread> multithread;
  if (SUCCEEDED(d3d_device_.As(&multithread)) && multithread) {
    multithread->SetMultithreadProtected(TRUE);
  }

  hr = MFCreateDXGIDeviceManager(&dxgi_reset_token_, &dxgi_manager_);
  if (SUCCEEDED(hr) && dxgi_manager_) {
    hr = dxgi_manager_->ResetDevice(d3d_device_.Get(), dxgi_reset_token_);
  }
  return SUCCEEDED(hr);
}

bool THLPlayerSession::InitializeMediaEngine() {
  ComPtr<IMFMediaEngineClassFactory> factory;
  HRESULT hr = CoCreateInstance(CLSID_MFMediaEngineClassFactory, nullptr,
                                CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory));
  if (FAILED(hr) || !factory) {
    EmitError(static_cast<int>(hr), "Failed to create IMFMediaEngineClassFactory");
    return false;
  }

  ComPtr<IMFAttributes> attributes;
  hr = MFCreateAttributes(&attributes, 4);
  if (FAILED(hr) || !attributes) {
    EmitError(static_cast<int>(hr), "Failed to create MediaEngine attributes");
    return false;
  }

  media_notify_.Attach(new MediaEngineNotify(this));
  attributes->SetUnknown(MF_MEDIA_ENGINE_CALLBACK, media_notify_.Get());
  attributes->SetUINT32(MF_MEDIA_ENGINE_VIDEO_OUTPUT_FORMAT,
                        DXGI_FORMAT_B8G8R8A8_UNORM);
  attributes->SetUINT32(MF_MEDIA_ENGINE_AUDIO_CATEGORY, AudioCategory_Media);
  if (dxgi_manager_) {
    attributes->SetUnknown(MF_MEDIA_ENGINE_DXGI_MANAGER, dxgi_manager_.Get());
  }

  ComPtr<IMFMediaEngine> engine;
  hr = factory->CreateInstance(0, attributes.Get(), &engine);
  if (FAILED(hr) || !engine) {
    EmitError(static_cast<int>(hr), "Failed to create IMFMediaEngine instance");
    return false;
  }

  ComPtr<IMFMediaEngineEx> engine_ex;
  engine.As(&engine_ex);

  engine->SetAutoPlay(auto_play_ ? TRUE : FALSE);
  engine->SetLoop(looping_ ? TRUE : FALSE);
  engine->SetVolume(volume_.load());
  engine->SetDefaultPlaybackRate(speed_.load());
  engine->SetPlaybackRate(speed_.load());
  engine->SetPreload(MF_MEDIA_ENGINE_PRELOAD_AUTOMATIC);

  {
    std::lock_guard<std::mutex> lock(engine_mutex_);
    media_engine_ = std::move(engine);
    media_engine_ex_ = std::move(engine_ex);
  }
  return true;
}

void THLPlayerSession::Prepare() {
  if (is_disposed_.load()) return;

  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    current_state_ = "preparing";
  }
  EmitPlaybackState("preparing", false);
  EmitLoadingState(true);

  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (!engine) {
    EmitError(-1, "MediaEngine is not initialized");
    return;
  }

  std::wstring wurl = NormalizeMediaSourceUrl(source_url_);
  if (wurl.empty()) {
    EmitError(-2, "Empty media source URL");
    return;
  }

  {
    std::lock_guard<std::mutex> lock(meta_mutex_);
    auto dot = source_url_.find_last_of('.');
    if (dot != std::string::npos && dot + 1 < source_url_.size()) {
      std::string ext = source_url_.substr(dot + 1);
      auto q = ext.find_first_of("?#");
      if (q != std::string::npos) ext = ext.substr(0, q);
      std::transform(ext.begin(), ext.end(), ext.begin(), [](unsigned char c) {
        return static_cast<char>(std::tolower(c));
      });
      format_name_ = ext;
    }
  }

  // Start render & position polling loop before Load() so first frame is captured.
  if (!render_running_.exchange(true)) {
    render_thread_ = std::thread(&THLPlayerSession::RenderLoop, this);
  }

  BSTR bstr_url = SysAllocString(wurl.c_str());
  if (!bstr_url) {
    EmitError(-3, "Out of memory allocating source URL");
    return;
  }

  // Never hold engine_mutex_ across SetSource/Load because MF fires callbacks.
  HRESULT hr = engine->SetSource(bstr_url);
  if (SUCCEEDED(hr)) {
    hr = engine->Load();
  }
  SysFreeString(bstr_url);

  if (FAILED(hr)) {
    EmitError(static_cast<int>(hr), "Failed to load media source: " + source_url_);
  }
}

void THLPlayerSession::Play() {
  if (is_disposed_.load()) return;
  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (engine) {
    is_stopped_.store(false);
    engine->Play();
  }
  SyncSecondaryAudioState();
}

void THLPlayerSession::Pause() {
  if (is_disposed_.load()) return;
  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (engine) {
    engine->Pause();
  }
  SyncSecondaryAudioState();
}

void THLPlayerSession::Stop() {
  if (is_disposed_.load()) return;
  is_stopped_.store(true);
  is_playing_.store(false);
  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (engine) {
    engine->Pause();
    engine->SetCurrentTime(0.0);
  }
  SyncSecondaryAudioState();
  EmitPlaybackState("stopped", false);
}

void THLPlayerSession::Dispose() {
  if (is_disposed_.exchange(true)) return;
  alive_token_->store(false);

  if (media_notify_) {
    media_notify_->Detach();
  }

  render_running_.store(false);
  if (render_thread_.joinable()) {
    render_thread_.join();
  }

  UnmountSecondaryAudio();

  ComPtr<IMFMediaEngine> engine_to_shutdown;
  {
    std::lock_guard<std::mutex> lock(engine_mutex_);
    engine_to_shutdown = std::move(media_engine_);
    media_engine_ex_.Reset();
    media_notify_.Reset();
  }
  if (engine_to_shutdown) {
    engine_to_shutdown->Pause();
    engine_to_shutdown->Shutdown();
    engine_to_shutdown.Reset();
  }

  {
    std::lock_guard<std::mutex> lock(d3d_mutex_);
    rt_texture_.Reset();
    staging_texture_.Reset();
    dxgi_manager_.Reset();
    d3d_context_.Reset();
    d3d_device_.Reset();
  }

  {
    std::lock_guard<std::mutex> lock(sink_mutex_);
    event_sink_.reset();
  }
  if (event_channel_) {
    event_channel_->SetStreamHandler(nullptr);
    event_channel_.reset();
  }

  if (texture_registrar_ && texture_id_ >= 0) {
    texture_registrar_->UnregisterTexture(texture_id_);
    texture_id_ = -1;
  }
  texture_variant_.reset();
}

void THLPlayerSession::SeekTo(int64_t position_ms, bool accurate) {
  if (is_disposed_.load()) return;
  accurate_seek_ = accurate;
  double target_sec = static_cast<double>(std::max<int64_t>(0, position_ms)) / 1000.0;

  ComPtr<IMFMediaEngineEx> engine_ex = GetMediaEngineEx();
  if (engine_ex) {
    engine_ex->SetCurrentTimeEx(
        target_sec,
        accurate ? MF_MEDIA_ENGINE_SEEK_MODE_NORMAL
                 : MF_MEDIA_ENGINE_SEEK_MODE_APPROXIMATE);
  } else {
    ComPtr<IMFMediaEngine> engine = GetMediaEngine();
    if (engine) {
      engine->SetCurrentTime(target_sec);
    }
  }
  force_frame_transfer_.store(true);
  SyncSecondaryAudioState();
}

void THLPlayerSession::SetSpeed(double speed) {
  double clamped = std::clamp(speed, 0.25, 4.0);
  speed_.store(clamped);
  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (engine) {
    engine->SetDefaultPlaybackRate(clamped);
    engine->SetPlaybackRate(clamped);
  }
  SyncSecondaryAudioState();
}

void THLPlayerSession::SetVolume(double volume) {
  double clamped = std::clamp(volume, 0.0, 1.0);
  volume_.store(clamped);
  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (engine) {
    engine->SetVolume(clamped);
  }
  SyncSecondaryAudioState();
}

void THLPlayerSession::SetPitch(double pitch) {
  pitch_.store(std::clamp(pitch, 0.5, 2.0));
}

void THLPlayerSession::SetLooping(bool looping) {
  looping_ = looping;
  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (engine) {
    engine->SetLoop(looping ? TRUE : FALSE);
  }
}

int64_t THLPlayerSession::GetPositionMs() {
  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (!engine) return 0;
  double pos = engine->GetCurrentTime();
  if (!std::isfinite(pos) || pos < 0.0) return 0;
  return static_cast<int64_t>(pos * 1000.0);
}

int64_t THLPlayerSession::GetDurationMs() {
  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (!engine) return 0;
  double dur = engine->GetDuration();
  if (!std::isfinite(dur) || dur < 0.0) return 0;
  return static_cast<int64_t>(dur * 1000.0);
}

flutter::EncodableList THLPlayerSession::GetTracks() {
  flutter::EncodableList result;
  ComPtr<IMFMediaEngineEx> engine_ex = GetMediaEngineEx();
  if (!engine_ex) return result;

  DWORD stream_count = 0;
  if (FAILED(engine_ex->GetNumberOfStreams(&stream_count))) {
    return result;
  }

  for (DWORD i = 0; i < stream_count; ++i) {
    PROPVARIANT var;
    PropVariantInit(&var);

    GUID major_type = GUID_NULL;
    if (SUCCEEDED(engine_ex->GetStreamAttribute(i, MF_MT_MAJOR_TYPE, &var))) {
      if (var.vt == VT_CLSID && var.puuid) {
        major_type = *var.puuid;
      }
      PropVariantClear(&var);
    }

    std::string mapped_type;
    if (major_type == MFMediaType_Video) {
      mapped_type = "video";
    } else if (major_type == MFMediaType_Audio) {
      mapped_type = "audio";
    } else if (major_type == MFMediaType_SAMI || major_type == MFMediaType_Subtitle) {
      mapped_type = "subtitle";
    } else {
      continue;
    }

    std::string codec_name;
    if (SUCCEEDED(engine_ex->GetStreamAttribute(i, MF_MT_SUBTYPE, &var))) {
      if (var.vt == VT_CLSID && var.puuid) {
        codec_name = SubtypeToCodecName(*var.puuid);
      }
      PropVariantClear(&var);
    }

    int32_t width = 0;
    int32_t height = 0;
    if (mapped_type == "video" &&
        SUCCEEDED(engine_ex->GetStreamAttribute(i, MF_MT_FRAME_SIZE, &var))) {
      if (var.vt == VT_UI8) {
        UINT32 w = 0, h = 0;
        Unpack2UINT32AsUINT64(var.uhVal.QuadPart, &w, &h);
        width = static_cast<int32_t>(w);
        height = static_cast<int32_t>(h);
      }
      PropVariantClear(&var);
    }

    if (mapped_type == "video" &&
        SUCCEEDED(engine_ex->GetStreamAttribute(i, MF_MT_FRAME_RATE, &var))) {
      if (var.vt == VT_UI8) {
        UINT32 num = 0, den = 0;
        Unpack2UINT32AsUINT64(var.uhVal.QuadPart, &num, &den);
        if (den > 0) {
          fps_in_meta_.store(static_cast<double>(num) / static_cast<double>(den));
        }
      }
      PropVariantClear(&var);
    }

    int32_t sample_rate = 0;
    if (mapped_type == "audio" &&
        SUCCEEDED(engine_ex->GetStreamAttribute(
            i, MF_MT_AUDIO_SAMPLES_PER_SECOND, &var))) {
      if (var.vt == VT_UI4) {
        sample_rate = static_cast<int32_t>(var.ulVal);
        sample_rate_.store(sample_rate);
      }
      PropVariantClear(&var);
    }

    int64_t stream_bitrate = 0;
    if (SUCCEEDED(engine_ex->GetStreamAttribute(i, MF_MT_AVG_BITRATE, &var))) {
      if (var.vt == VT_UI4) {
        stream_bitrate = static_cast<int64_t>(var.ulVal);
      } else if (var.vt == VT_UI8) {
        stream_bitrate = static_cast<int64_t>(var.uhVal.QuadPart);
      }
      PropVariantClear(&var);
    }

    std::string language;
    if (SUCCEEDED(engine_ex->GetStreamAttribute(i, MF_SD_LANGUAGE, &var))) {
      if (var.vt == VT_LPWSTR && var.pwszVal) {
        language = WideToUtf8(var.pwszVal);
      }
      PropVariantClear(&var);
    }

    std::string title;
    if (SUCCEEDED(engine_ex->GetStreamAttribute(i, MF_SD_STREAM_NAME, &var))) {
      if (var.vt == VT_LPWSTR && var.pwszVal) {
        title = WideToUtf8(var.pwszVal);
      }
      PropVariantClear(&var);
    }

    BOOL selected = FALSE;
    engine_ex->GetStreamSelection(i, &selected);

    {
      std::lock_guard<std::mutex> mlock(meta_mutex_);
      if (mapped_type == "video" && selected) {
        if (!codec_name.empty()) vcodec_ = codec_name;
        if (stream_bitrate > 0) bitrate_.store(stream_bitrate);
      } else if (mapped_type == "audio" && selected) {
        if (!codec_name.empty()) acodec_ = codec_name;
      }
    }

    flutter::EncodableMap track;
    track[flutter::EncodableValue("index")] =
        flutter::EncodableValue(static_cast<int32_t>(i));
    track[flutter::EncodableValue("type")] = flutter::EncodableValue(mapped_type);
    track[flutter::EncodableValue("title")] = flutter::EncodableValue(title);
    track[flutter::EncodableValue("language")] = flutter::EncodableValue(language);
    track[flutter::EncodableValue("codecName")] = flutter::EncodableValue(codec_name);
    track[flutter::EncodableValue("width")] = flutter::EncodableValue(width);
    track[flutter::EncodableValue("height")] = flutter::EncodableValue(height);
    track[flutter::EncodableValue("sampleRate")] = flutter::EncodableValue(sample_rate);
    track[flutter::EncodableValue("bitrate")] = flutter::EncodableValue(stream_bitrate);
    track[flutter::EncodableValue("selected")] =
        flutter::EncodableValue(selected == TRUE);
    result.emplace_back(std::move(track));
  }

  return result;
}

void THLPlayerSession::SelectTrack(int32_t track_index) {
  if (track_index < 0) return;
  ComPtr<IMFMediaEngineEx> engine_ex = GetMediaEngineEx();
  if (!engine_ex) return;

  DWORD stream_count = 0;
  if (FAILED(engine_ex->GetNumberOfStreams(&stream_count)) ||
      static_cast<DWORD>(track_index) >= stream_count) {
    return;
  }

  PROPVARIANT target_var;
  PropVariantInit(&target_var);
  GUID target_major = GUID_NULL;
  if (SUCCEEDED(engine_ex->GetStreamAttribute(
          static_cast<DWORD>(track_index), MF_MT_MAJOR_TYPE, &target_var))) {
    if (target_var.vt == VT_CLSID && target_var.puuid) {
      target_major = *target_var.puuid;
    }
    PropVariantClear(&target_var);
  }

  for (DWORD i = 0; i < stream_count; ++i) {
    PROPVARIANT var;
    PropVariantInit(&var);
    GUID major = GUID_NULL;
    if (SUCCEEDED(engine_ex->GetStreamAttribute(i, MF_MT_MAJOR_TYPE, &var))) {
      if (var.vt == VT_CLSID && var.puuid) {
        major = *var.puuid;
      }
      PropVariantClear(&var);
    }
    if (major == target_major) {
      engine_ex->SetStreamSelection(
          i, i == static_cast<DWORD>(track_index) ? TRUE : FALSE);
    }
  }
  if (SUCCEEDED(engine_ex->ApplyStreamSelections())) {
    EmitTracksChanged();
  }
}

void THLPlayerSession::CloseTrack(const std::string& type) {
  GUID target_major = GUID_NULL;
  if (type == "video") {
    target_major = MFMediaType_Video;
  } else if (type == "audio") {
    target_major = MFMediaType_Audio;
  } else if (type == "subtitle") {
    target_major = MFMediaType_Subtitle;
  } else {
    return;
  }

  ComPtr<IMFMediaEngineEx> engine_ex = GetMediaEngineEx();
  if (!engine_ex) return;

  DWORD stream_count = 0;
  if (FAILED(engine_ex->GetNumberOfStreams(&stream_count))) return;

  for (DWORD i = 0; i < stream_count; ++i) {
    PROPVARIANT var;
    PropVariantInit(&var);
    GUID major = GUID_NULL;
    if (SUCCEEDED(engine_ex->GetStreamAttribute(i, MF_MT_MAJOR_TYPE, &var))) {
      if (var.vt == VT_CLSID && var.puuid) {
        major = *var.puuid;
      }
      PropVariantClear(&var);
    }
    if (major == target_major ||
        (type == "subtitle" && major == MFMediaType_SAMI)) {
      engine_ex->SetStreamSelection(i, FALSE);
    }
  }
  if (SUCCEEDED(engine_ex->ApplyStreamSelections())) {
    EmitTracksChanged();
  }
}

bool THLPlayerSession::LoadSubtitle(const std::string& url, bool /*activate*/) {
  return !url.empty();
}

void THLPlayerSession::SetSubtitleDelay(double delay_seconds) {
  subtitle_delay_.store(delay_seconds);
}

void THLPlayerSession::SetAudioDelay(double delay_seconds) {
  audio_delay_.store(delay_seconds);
}

bool THLPlayerSession::MountSecondaryAudio(const std::string& url) {
  if (url.empty() || is_disposed_.load()) return false;
  UnmountSecondaryAudio();

  ComPtr<IMFMediaEngineClassFactory> factory;
  HRESULT hr = CoCreateInstance(CLSID_MFMediaEngineClassFactory, nullptr,
                                CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory));
  if (FAILED(hr) || !factory) return false;

  ComPtr<IMFAttributes> attributes;
  hr = MFCreateAttributes(&attributes, 2);
  if (FAILED(hr) || !attributes) return false;

  ComPtr<SecondaryAudioNotify> notify;
  notify.Attach(new SecondaryAudioNotify());
  attributes->SetUnknown(MF_MEDIA_ENGINE_CALLBACK, notify.Get());
  attributes->SetUINT32(MF_MEDIA_ENGINE_AUDIO_CATEGORY, AudioCategory_Media);

  ComPtr<IMFMediaEngine> audio_engine;
  hr = factory->CreateInstance(MF_MEDIA_ENGINE_AUDIOONLY, attributes.Get(),
                               &audio_engine);
  if (FAILED(hr) || !audio_engine) return false;

  std::wstring wurl = NormalizeMediaSourceUrl(url);
  BSTR bstr = SysAllocString(wurl.c_str());
  if (!bstr) return false;

  audio_engine->SetVolume(volume_.load());
  audio_engine->SetPlaybackRate(speed_.load());
  audio_engine->SetLoop(looping_ ? TRUE : FALSE);
  hr = audio_engine->SetSource(bstr);
  SysFreeString(bstr);
  if (FAILED(hr)) {
    audio_engine->Shutdown();
    return false;
  }
  audio_engine->Load();

  {
    std::lock_guard<std::mutex> lock(secondary_mutex_);
    secondary_audio_engine_ = audio_engine;
    secondary_notify_ = notify;
    secondary_audio_url_ = url;
  }

  SyncSecondaryAudioState();
  return true;
}

bool THLPlayerSession::UnmountSecondaryAudio() {
  ComPtr<IMFMediaEngine> sec_to_shutdown;
  {
    std::lock_guard<std::mutex> lock(secondary_mutex_);
    sec_to_shutdown = std::move(secondary_audio_engine_);
    secondary_notify_.Reset();
    secondary_audio_url_.clear();
  }
  if (sec_to_shutdown) {
    sec_to_shutdown->Pause();
    sec_to_shutdown->Shutdown();
  }
  return true;
}

void THLPlayerSession::SyncSecondaryAudioState() {
  ComPtr<IMFMediaEngine> sec;
  {
    std::lock_guard<std::mutex> lock(secondary_mutex_);
    sec = secondary_audio_engine_;
  }
  if (!sec) return;

  sec->SetVolume(volume_.load());
  sec->SetPlaybackRate(speed_.load());
  sec->SetLoop(looping_ ? TRUE : FALSE);

  double main_pos = 0.0;
  ComPtr<IMFMediaEngine> main_eng = GetMediaEngine();
  if (main_eng) {
    double pos = main_eng->GetCurrentTime();
    if (std::isfinite(pos) && pos >= 0.0) {
      main_pos = pos;
    }
  }
  double sec_pos = sec->GetCurrentTime();
  if (!std::isfinite(sec_pos) || std::abs(sec_pos - main_pos) > 0.35) {
    sec->SetCurrentTime(main_pos);
  }

  if (is_playing_.load()) {
    sec->Play();
  } else {
    sec->Pause();
  }
}

void THLPlayerSession::SetDeinterlaceMode(const std::string& mode) {
  deinterlace_mode_ = mode;
}

void THLPlayerSession::SetRangeLoop(bool enabled, int64_t start_ms, int64_t end_ms) {
  range_loop_start_ms_.store(std::max<int64_t>(0, start_ms));
  range_loop_end_ms_.store(std::max<int64_t>(0, end_ms));
  range_loop_count_.store(0);
  range_loop_enabled_.store(enabled && end_ms > start_ms);
}

flutter::EncodableList THLPlayerSession::ExtractEmbeddedFonts() {
  return flutter::EncodableList{};
}

flutter::EncodableMap THLPlayerSession::GetStats() {
  std::string vcodec_copy;
  std::string acodec_copy;
  {
    std::lock_guard<std::mutex> lock(meta_mutex_);
    vcodec_copy = vcodec_;
    acodec_copy = acodec_;
  }

  std::string vdecoder = using_hardware_decode_.load()
                             ? "MediaFoundation D3D11"
                             : "MediaFoundation WARP";
  if (!vcodec_copy.empty()) {
    vdecoder += " (" + vcodec_copy + ")";
  }

  flutter::EncodableMap stats;
  stats[flutter::EncodableValue("fpsInMeta")] =
      flutter::EncodableValue(fps_in_meta_.load());
  stats[flutter::EncodableValue("fpsAtOutput")] =
      flutter::EncodableValue(fps_at_output_.load());
  stats[flutter::EncodableValue("dropFrameRate")] = flutter::EncodableValue(0.0);
  stats[flutter::EncodableValue("dropFrameCount")] =
      flutter::EncodableValue(static_cast<int32_t>(0));
  stats[flutter::EncodableValue("bitrate")] =
      flutter::EncodableValue(bitrate_.load());
  stats[flutter::EncodableValue("tcpSpeed")] =
      flutter::EncodableValue(static_cast<int64_t>(0));
  stats[flutter::EncodableValue("trafficBytes")] =
      flutter::EncodableValue(static_cast<int64_t>(0));
  stats[flutter::EncodableValue("isHardwareDecoding")] =
      flutter::EncodableValue(using_hardware_decode_.load());
  stats[flutter::EncodableValue("isInterlacedDetected")] =
      flutter::EncodableValue(false);
  stats[flutter::EncodableValue("videoDecoder")] =
      flutter::EncodableValue(vdecoder);
  stats[flutter::EncodableValue("audioDecoder")] =
      flutter::EncodableValue(acodec_copy.empty() ? std::string("WASAPI")
                                                  : acodec_copy);
  return stats;
}

flutter::EncodableMap THLPlayerSession::GetMediaInfo() {
  std::string fmt;
  std::string vcodec;
  std::string acodec;
  {
    std::lock_guard<std::mutex> lock(meta_mutex_);
    fmt = format_name_;
    vcodec = vcodec_;
    acodec = acodec_;
  }

  flutter::EncodableMap info;
  info[flutter::EncodableValue("format")] = flutter::EncodableValue(fmt);
  info[flutter::EncodableValue("vcodec")] = flutter::EncodableValue(vcodec);
  info[flutter::EncodableValue("acodec")] = flutter::EncodableValue(acodec);
  info[flutter::EncodableValue("width")] =
      flutter::EncodableValue(static_cast<int32_t>(video_width_.load()));
  info[flutter::EncodableValue("height")] =
      flutter::EncodableValue(static_cast<int32_t>(video_height_.load()));
  info[flutter::EncodableValue("durationMs")] =
      flutter::EncodableValue(GetDurationMs());
  info[flutter::EncodableValue("bitrate")] =
      flutter::EncodableValue(bitrate_.load());
  info[flutter::EncodableValue("sampleRate")] =
      flutter::EncodableValue(sample_rate_.load());
  return info;
}

std::vector<uint8_t> THLPlayerSession::TakeSnapshotPng() {
  std::vector<uint8_t> rgba_copy;
  size_t w = 0;
  size_t h = 0;
  {
    std::lock_guard<std::mutex> lock(buffer_mutex_);
    w = front_width_;
    h = front_height_;
    if (w == 0 || h == 0 || rgba_buffers_[front_buffer_index_].empty()) {
      return {};
    }
    rgba_copy = rgba_buffers_[front_buffer_index_];
  }

  const size_t pixel_count = w * h;
  std::vector<uint8_t> bgra(pixel_count * 4);
  for (size_t i = 0; i < pixel_count; ++i) {
    bgra[i * 4 + 0] = rgba_copy[i * 4 + 2];
    bgra[i * 4 + 1] = rgba_copy[i * 4 + 1];
    bgra[i * 4 + 2] = rgba_copy[i * 4 + 0];
    bgra[i * 4 + 3] = rgba_copy[i * 4 + 3];
  }

  ComPtr<IWICImagingFactory> wic_factory;
  HRESULT hr = CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                                CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&wic_factory));
  if (FAILED(hr) || !wic_factory) return {};

  ComPtr<IStream> stream;
  hr = CreateStreamOnHGlobal(nullptr, TRUE, &stream);
  if (FAILED(hr) || !stream) return {};

  ComPtr<IWICBitmapEncoder> encoder;
  hr = wic_factory->CreateEncoder(GUID_ContainerFormatPng, nullptr, &encoder);
  if (FAILED(hr) || !encoder) return {};

  hr = encoder->Initialize(stream.Get(), WICBitmapEncoderNoCache);
  if (FAILED(hr)) return {};

  ComPtr<IWICBitmapFrameEncode> frame;
  hr = encoder->CreateNewFrame(&frame, nullptr);
  if (FAILED(hr) || !frame) return {};

  hr = frame->Initialize(nullptr);
  if (FAILED(hr)) return {};

  hr = frame->SetSize(static_cast<UINT>(w), static_cast<UINT>(h));
  if (FAILED(hr)) return {};

  WICPixelFormatGUID pixel_format = GUID_WICPixelFormat32bppBGRA;
  hr = frame->SetPixelFormat(&pixel_format);
  if (FAILED(hr)) return {};

  const UINT stride = static_cast<UINT>(w * 4);
  hr = frame->WritePixels(static_cast<UINT>(h), stride,
                          static_cast<UINT>(bgra.size()), bgra.data());
  if (FAILED(hr)) return {};

  hr = frame->Commit();
  if (FAILED(hr)) return {};

  hr = encoder->Commit();
  if (FAILED(hr)) return {};

  HGLOBAL hglobal = nullptr;
  hr = GetHGlobalFromStream(stream.Get(), &hglobal);
  if (FAILED(hr) || !hglobal) return {};

  const SIZE_T size = GlobalSize(hglobal);
  void* ptr = GlobalLock(hglobal);
  if (!ptr || size == 0) return {};

  std::vector<uint8_t> png_bytes(size);
  std::memcpy(png_bytes.data(), ptr, size);
  GlobalUnlock(hglobal);
  return png_bytes;
}

void THLPlayerSession::SetColorAdjustment(double brightness,
                                          double saturation,
                                          double contrast) {
  brightness_.store(std::clamp(brightness, 0.0, 2.0));
  saturation_.store(std::clamp(saturation, 0.0, 2.0));
  contrast_.store(std::clamp(contrast, 0.0, 2.0));
  force_frame_transfer_.store(true);
}

void THLPlayerSession::SetRotationDegrees(double degrees) {
  rotation_degrees_.store(degrees);
  int w = video_width_.load();
  int h = video_height_.load();
  if (w > 0 && h > 0) {
    EmitVideoSize(w, h);
  }
}

bool THLPlayerSession::EnsureFrameTextures(uint32_t width, uint32_t height) {
  if (!d3d_device_ || width == 0 || height == 0) return false;
  if (rt_texture_ && staging_texture_ && tex_width_ == width && tex_height_ == height) {
    return true;
  }

  rt_texture_.Reset();
  staging_texture_.Reset();

  D3D11_TEXTURE2D_DESC rt_desc{};
  rt_desc.Width = width;
  rt_desc.Height = height;
  rt_desc.MipLevels = 1;
  rt_desc.ArraySize = 1;
  rt_desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
  rt_desc.SampleDesc.Count = 1;
  rt_desc.Usage = D3D11_USAGE_DEFAULT;
  rt_desc.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;

  HRESULT hr = d3d_device_->CreateTexture2D(&rt_desc, nullptr, &rt_texture_);
  if (FAILED(hr) || !rt_texture_) return false;

  D3D11_TEXTURE2D_DESC staging_desc = rt_desc;
  staging_desc.Usage = D3D11_USAGE_STAGING;
  staging_desc.BindFlags = 0;
  staging_desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;

  hr = d3d_device_->CreateTexture2D(&staging_desc, nullptr, &staging_texture_);
  if (FAILED(hr) || !staging_texture_) {
    rt_texture_.Reset();
    return false;
  }

  tex_width_ = width;
  tex_height_ = height;
  return true;
}

void THLPlayerSession::TransferCurrentFrame() {
  if (is_disposed_.load()) return;

  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (!engine || !engine->HasVideo()) return;

  DWORD dw = 0, dh = 0;
  if (FAILED(engine->GetNativeVideoSize(&dw, &dh)) || dw == 0 || dh == 0) {
    return;
  }
  const uint32_t w = static_cast<uint32_t>(dw);
  const uint32_t h = static_cast<uint32_t>(dh);

  bool transferred = false;
  {
    std::lock_guard<std::mutex> d3d_lock(d3d_mutex_);
    if (!d3d_context_ || !EnsureFrameTextures(w, h)) return;

    MFVideoNormalizedRect src_rect{0.0f, 0.0f, 1.0f, 1.0f};
    RECT dst_rect{0, 0, static_cast<LONG>(w), static_cast<LONG>(h)};
    MFARGB border{0, 0, 0, 255};

    HRESULT hr = engine->TransferVideoFrame(rt_texture_.Get(), &src_rect,
                                            &dst_rect, &border);
    if (FAILED(hr)) return;

    d3d_context_->CopyResource(staging_texture_.Get(), rt_texture_.Get());

    D3D11_MAPPED_SUBRESOURCE mapped{};
    hr = d3d_context_->Map(staging_texture_.Get(), 0, D3D11_MAP_READ, 0, &mapped);
    if (FAILED(hr) || !mapped.pData) return;

    const int back_idx = 1 - front_buffer_index_;
    const size_t required_bytes = static_cast<size_t>(w) * static_cast<size_t>(h) * 4;

    std::vector<uint8_t> staging_rgba(required_bytes);
    const double brightness = brightness_.load();
    const double saturation = saturation_.load();
    const double contrast = contrast_.load();
    const bool adjust_color =
        std::abs(brightness - 1.0) > 0.005 ||
        std::abs(saturation - 1.0) > 0.005 ||
        std::abs(contrast - 1.0) > 0.005;

    const auto* src_base = static_cast<const uint8_t*>(mapped.pData);
    uint8_t* dst_base = staging_rgba.data();

    for (uint32_t y = 0; y < h; ++y) {
      const uint8_t* src_row = src_base + static_cast<size_t>(y) * mapped.RowPitch;
      uint8_t* dst_row = dst_base + static_cast<size_t>(y) * w * 4;
      if (!adjust_color) {
        for (uint32_t x = 0; x < w; ++x) {
          const size_t o = static_cast<size_t>(x) * 4;
          dst_row[o + 0] = src_row[o + 2];  // R <- B
          dst_row[o + 1] = src_row[o + 1];  // G <- G
          dst_row[o + 2] = src_row[o + 0];  // B <- R
          dst_row[o + 3] = 255;             // Opaque alpha
        }
      } else {
        for (uint32_t x = 0; x < w; ++x) {
          const size_t o = static_cast<size_t>(x) * 4;
          double r = static_cast<double>(src_row[o + 2]);
          double g = static_cast<double>(src_row[o + 1]);
          double b = static_cast<double>(src_row[o + 0]);

          r *= brightness;
          g *= brightness;
          b *= brightness;

          r = (r - 128.0) * contrast + 128.0;
          g = (g - 128.0) * contrast + 128.0;
          b = (b - 128.0) * contrast + 128.0;

          double luma = 0.2126 * r + 0.7152 * g + 0.0722 * b;
          r = luma + (r - luma) * saturation;
          g = luma + (g - luma) * saturation;
          b = luma + (b - luma) * saturation;

          dst_row[o + 0] = ClampByte(r);
          dst_row[o + 1] = ClampByte(g);
          dst_row[o + 2] = ClampByte(b);
          dst_row[o + 3] = 255;
        }
      }
    }

    d3d_context_->Unmap(staging_texture_.Get(), 0);

    {
      std::lock_guard<std::mutex> buf_lock(buffer_mutex_);
      rgba_buffers_[back_idx] = std::move(staging_rgba);
      front_buffer_index_ = back_idx;
      front_width_ = w;
      front_height_ = h;
    }
    transferred = true;
  }

  if (transferred && !is_disposed_.load()) {
    int prev_w = video_width_.exchange(static_cast<int>(w));
    int prev_h = video_height_.exchange(static_cast<int>(h));
    if (prev_w != static_cast<int>(w) || prev_h != static_cast<int>(h)) {
      EmitVideoSize(static_cast<int>(w), static_cast<int>(h));
    }
    if (texture_registrar_ && texture_id_ >= 0) {
      texture_registrar_->MarkTextureFrameAvailable(texture_id_);
    }
  }
}

const FlutterDesktopPixelBuffer* THLPlayerSession::CopyPixelBuffer(
    size_t /*width*/,
    size_t /*height*/) {
  if (is_disposed_.load()) return nullptr;

  auto frame = std::make_shared<PixelBufferFrame>();
  {
    std::lock_guard<std::mutex> lock(buffer_mutex_);
    if (front_width_ == 0 || front_height_ == 0 ||
        rgba_buffers_[front_buffer_index_].empty()) {
      return nullptr;
    }
    frame->width = front_width_;
    frame->height = front_height_;
    frame->rgba = rgba_buffers_[front_buffer_index_];
  }

  auto* ctx = new PixelBufferReleaseContext();
  ctx->frame = std::move(frame);
  ctx->descriptor.buffer = ctx->frame->rgba.data();
  ctx->descriptor.width = ctx->frame->width;
  ctx->descriptor.height = ctx->frame->height;
  ctx->descriptor.release_callback = ReleasePixelBufferCallback;
  ctx->descriptor.release_context = ctx;
  return &ctx->descriptor;
}

void THLPlayerSession::RenderLoop() {
  CoInitializeEx(nullptr, COINIT_MULTITHREADED);

  auto last_pos_emit = std::chrono::steady_clock::now();
  auto fps_window_start = std::chrono::steady_clock::now();
  int frames_in_window = 0;

  while (render_running_.load() && !is_disposed_.load()) {
    bool has_new_frame = force_frame_transfer_.exchange(false);
    ComPtr<IMFMediaEngine> engine = GetMediaEngine();
    if (engine && engine->HasVideo()) {
      LONGLONG pts = 0;
      if (engine->OnVideoStreamTick(&pts) == S_OK) {
        has_new_frame = true;
      }
    }

    if (has_new_frame) {
      TransferCurrentFrame();
      ++frames_in_window;
    }

    auto now = std::chrono::steady_clock::now();
    auto fps_elapsed_ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                              now - fps_window_start)
                              .count();
    if (fps_elapsed_ms >= 1000) {
      double fps = static_cast<double>(frames_in_window) * 1000.0 /
                   static_cast<double>(fps_elapsed_ms);
      fps_at_output_.store(fps);
      frames_in_window = 0;
      fps_window_start = now;
    }

    auto pos_elapsed_ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                              now - last_pos_emit)
                              .count();
    if (pos_elapsed_ms >= 250 && is_prepared_.load()) {
      last_pos_emit = now;
      if (is_playing_.load()) {
        int64_t pos_ms = GetPositionMs();

        if (range_loop_enabled_.load()) {
          int64_t start_ms = range_loop_start_ms_.load();
          int64_t end_ms = range_loop_end_ms_.load();
          if (end_ms > start_ms && pos_ms >= end_ms) {
            SeekTo(start_ms, accurate_seek_);
            int32_t count = range_loop_count_.fetch_add(1) + 1;
            flutter::EncodableMap loop_event;
            loop_event[flutter::EncodableValue("event")] =
                flutter::EncodableValue("rangeLoop");
            loop_event[flutter::EncodableValue("startMs")] =
                flutter::EncodableValue(start_ms);
            loop_event[flutter::EncodableValue("endMs")] =
                flutter::EncodableValue(end_ms);
            loop_event[flutter::EncodableValue("loopCount")] =
                flutter::EncodableValue(count);
            SendEvent(std::move(loop_event));
          }
        }

        EmitPosition();
      }
    }

    std::this_thread::sleep_for(
        is_playing_.load() ? std::chrono::milliseconds(8)
                           : std::chrono::milliseconds(25));
  }

  CoUninitialize();
}

void THLPlayerSession::OnMediaEngineEvent(DWORD event,
                                          DWORD_PTR param1,
                                          DWORD /*param2*/) {
  if (is_disposed_.load()) return;

  switch (event) {
    case MF_MEDIA_ENGINE_EVENT_LOADEDMETADATA:
    case MF_MEDIA_ENGINE_EVENT_CANPLAY: {
      DWORD w = 0, h = 0;
      ComPtr<IMFMediaEngine> engine = GetMediaEngine();
      if (engine && engine->HasVideo()) {
        engine->GetNativeVideoSize(&w, &h);
      }
      if (w > 0 && h > 0) {
        video_width_.store(static_cast<int>(w));
        video_height_.store(static_cast<int>(h));
      }

      if (!is_prepared_.exchange(true)) {
        EmitPrepared();
        EmitLoadingState(false);
        force_frame_transfer_.store(true);
        if (!secondary_audio_url_.empty()) {
          std::string sec_url = secondary_audio_url_;
          auto alive = alive_token_;
          post_to_platform_([this, alive, sec_url]() {
            if (!alive->load() || is_disposed_.load()) return;
            MountSecondaryAudio(sec_url);
          });
        }
        if (auto_play_) {
          Play();
        }
      } else {
        EmitLoadingState(false);
      }
      break;
    }

    case MF_MEDIA_ENGINE_EVENT_FIRSTFRAMEREADY: {
      force_frame_transfer_.store(true);
      break;
    }

    case MF_MEDIA_ENGINE_EVENT_PLAYING: {
      is_playing_.store(true);
      is_stopped_.store(false);
      EmitLoadingState(false);
      EmitPlaybackState("playing", true);
      SyncSecondaryAudioState();
      break;
    }

    case MF_MEDIA_ENGINE_EVENT_PAUSE: {
      is_playing_.store(false);
      EmitPlaybackState(is_stopped_.load() ? "stopped" : "paused", false);
      SyncSecondaryAudioState();
      break;
    }

    case MF_MEDIA_ENGINE_EVENT_WAITING:
    case MF_MEDIA_ENGINE_EVENT_STALLED: {
      EmitLoadingState(true);
      break;
    }

    case MF_MEDIA_ENGINE_EVENT_CANPLAYTHROUGH: {
      EmitLoadingState(false);
      break;
    }

    case MF_MEDIA_ENGINE_EVENT_SEEKED: {
      force_frame_transfer_.store(true);
      EmitSeekComplete(GetPositionMs(), 0);
      SyncSecondaryAudioState();
      break;
    }

    case MF_MEDIA_ENGINE_EVENT_ENDED: {
      if (!looping_) {
        is_playing_.store(false);
        EmitCompleted();
        EmitPlaybackState("completed", false);
        SyncSecondaryAudioState();
      }
      break;
    }

    case MF_MEDIA_ENGINE_EVENT_FORMATCHANGE: {
      DWORD w = 0, h = 0;
      ComPtr<IMFMediaEngine> engine = GetMediaEngine();
      if (engine) {
        engine->GetNativeVideoSize(&w, &h);
      }
      if (w > 0 && h > 0) {
        video_width_.store(static_cast<int>(w));
        video_height_.store(static_cast<int>(h));
        EmitVideoSize(static_cast<int>(w), static_cast<int>(h));
      }
      break;
    }

    case MF_MEDIA_ENGINE_EVENT_ERROR: {
      is_playing_.store(false);
      EmitError(static_cast<int>(param1), MediaEngineErrorMessage(param1));
      EmitPlaybackState("error", false);
      break;
    }

    default:
      break;
  }
}

void THLPlayerSession::EmitPrepared() {
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    current_state_ = "prepared";
  }
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("event")] = flutter::EncodableValue("prepared");
  payload[flutter::EncodableValue("durationMs")] =
      flutter::EncodableValue(GetDurationMs());
  payload[flutter::EncodableValue("width")] =
      flutter::EncodableValue(static_cast<int32_t>(video_width_.load()));
  payload[flutter::EncodableValue("height")] =
      flutter::EncodableValue(static_cast<int32_t>(video_height_.load()));
  payload[flutter::EncodableValue("tracks")] = flutter::EncodableValue(GetTracks());
  SendEvent(std::move(payload));
}

void THLPlayerSession::EmitPlaybackState(const std::string& state, bool is_playing) {
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    current_state_ = state;
  }
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("event")] =
      flutter::EncodableValue("playbackState");
  payload[flutter::EncodableValue("state")] = flutter::EncodableValue(state);
  payload[flutter::EncodableValue("isPlaying")] = flutter::EncodableValue(is_playing);
  SendEvent(std::move(payload));
}

void THLPlayerSession::EmitLoadingState(bool is_buffering) {
  int64_t buffered_ms = 0;
  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (engine) {
    ComPtr<IMFMediaTimeRange> range;
    if (SUCCEEDED(engine->GetBuffered(&range)) && range) {
      DWORD count = range->GetLength();
      if (count > 0) {
        double end_sec = 0.0;
        if (SUCCEEDED(range->GetEnd(count - 1, &end_sec)) &&
            std::isfinite(end_sec) && end_sec > 0.0) {
          buffered_ms = static_cast<int64_t>(end_sec * 1000.0);
        }
      }
    }
  }

  int32_t progress = is_buffering ? 50 : 100;
  int64_t dur = GetDurationMs();
  if (dur > 0 && buffered_ms > 0) {
    progress = static_cast<int32_t>(
        std::clamp<int64_t>((buffered_ms * 100) / dur, 0, 100));
  }

  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("event")] =
      flutter::EncodableValue("loadingState");
  payload[flutter::EncodableValue("isBuffering")] =
      flutter::EncodableValue(is_buffering);
  payload[flutter::EncodableValue("bufferingProgress")] =
      flutter::EncodableValue(progress);
  payload[flutter::EncodableValue("playableDurationMs")] =
      flutter::EncodableValue(buffered_ms);
  SendEvent(std::move(payload));
}

void THLPlayerSession::EmitVideoSize(int width, int height) {
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("event")] = flutter::EncodableValue("videoSize");
  payload[flutter::EncodableValue("width")] =
      flutter::EncodableValue(static_cast<int32_t>(width));
  payload[flutter::EncodableValue("height")] =
      flutter::EncodableValue(static_cast<int32_t>(height));
  payload[flutter::EncodableValue("sarNum")] =
      flutter::EncodableValue(static_cast<int32_t>(1));
  payload[flutter::EncodableValue("sarDen")] =
      flutter::EncodableValue(static_cast<int32_t>(1));
  payload[flutter::EncodableValue("rotation")] =
      flutter::EncodableValue(static_cast<int32_t>(rotation_degrees_.load()));
  SendEvent(std::move(payload));
}

void THLPlayerSession::EmitPosition() {
  int64_t buffered_ms = 0;
  ComPtr<IMFMediaEngine> engine = GetMediaEngine();
  if (engine) {
    ComPtr<IMFMediaTimeRange> range;
    if (SUCCEEDED(engine->GetBuffered(&range)) && range) {
      DWORD count = range->GetLength();
      if (count > 0) {
        double end_sec = 0.0;
        if (SUCCEEDED(range->GetEnd(count - 1, &end_sec)) &&
            std::isfinite(end_sec) && end_sec > 0.0) {
          buffered_ms = static_cast<int64_t>(end_sec * 1000.0);
        }
      }
    }
  }

  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("event")] = flutter::EncodableValue("position");
  payload[flutter::EncodableValue("positionMs")] =
      flutter::EncodableValue(GetPositionMs());
  payload[flutter::EncodableValue("durationMs")] =
      flutter::EncodableValue(GetDurationMs());
  payload[flutter::EncodableValue("bufferedMs")] =
      flutter::EncodableValue(buffered_ms);
  SendEvent(std::move(payload));
}

void THLPlayerSession::EmitSeekComplete(int64_t position_ms, int error_code) {
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("event")] =
      flutter::EncodableValue("seekComplete");
  payload[flutter::EncodableValue("positionMs")] =
      flutter::EncodableValue(position_ms);
  payload[flutter::EncodableValue("error")] =
      flutter::EncodableValue(static_cast<int32_t>(error_code));
  SendEvent(std::move(payload));
}

void THLPlayerSession::EmitCompleted() {
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("event")] = flutter::EncodableValue("completed");
  SendEvent(std::move(payload));
}

void THLPlayerSession::EmitTracksChanged() {
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("event")] =
      flutter::EncodableValue("tracksChanged");
  payload[flutter::EncodableValue("tracks")] = flutter::EncodableValue(GetTracks());
  SendEvent(std::move(payload));
}

void THLPlayerSession::EmitError(int code, const std::string& message) {
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("event")] = flutter::EncodableValue("error");
  payload[flutter::EncodableValue("code")] =
      flutter::EncodableValue(static_cast<int32_t>(code));
  payload[flutter::EncodableValue("message")] = flutter::EncodableValue(message);
  SendEvent(std::move(payload));
}

void THLPlayerSession::EmitCurrentStateSnapshot() {
  if (is_prepared_.load()) {
    EmitPrepared();
  }
  std::string state;
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    state = current_state_;
  }
  EmitPlaybackState(state, is_playing_.load());
}

void THLPlayerSession::SendEvent(flutter::EncodableMap payload) {
  if (is_disposed_.load() || !post_to_platform_) return;
  auto alive = alive_token_;
  auto value = std::make_shared<flutter::EncodableValue>(std::move(payload));
  post_to_platform_([this, alive, value]() {
    if (!alive->load() || is_disposed_.load()) return;
    std::lock_guard<std::mutex> lock(sink_mutex_);
    if (event_sink_) {
      event_sink_->Success(*value);
    }
  });
}

// --- Static Helpers ---

std::wstring THLPlayerSession::Utf8ToWide(const std::string& str) {
  if (str.empty()) return L"";
  int needed = MultiByteToWideChar(CP_UTF8, 0, str.data(),
                                   static_cast<int>(str.size()), nullptr, 0);
  if (needed <= 0) return L"";
  std::wstring out(static_cast<size_t>(needed), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, str.data(), static_cast<int>(str.size()),
                      out.data(), needed);
  return out;
}

std::string THLPlayerSession::WideToUtf8(const std::wstring& wstr) {
  if (wstr.empty()) return "";
  int needed = WideCharToMultiByte(CP_UTF8, 0, wstr.data(),
                                   static_cast<int>(wstr.size()), nullptr, 0,
                                   nullptr, nullptr);
  if (needed <= 0) return "";
  std::string out(static_cast<size_t>(needed), '\0');
  WideCharToMultiByte(CP_UTF8, 0, wstr.data(), static_cast<int>(wstr.size()),
                      out.data(), needed, nullptr, nullptr);
  return out;
}

std::wstring THLPlayerSession::NormalizeMediaSourceUrl(const std::string& raw_url) {
  if (raw_url.empty()) return L"";

  if (raw_url.find("://") != std::string::npos) {
    return Utf8ToWide(raw_url);
  }

  std::wstring wpath = Utf8ToWide(raw_url);
  std::replace(wpath.begin(), wpath.end(), L'/', L'\\');

  constexpr DWORD kMaxUrlLength = 4096;
  wchar_t url_buf[kMaxUrlLength] = {0};
  DWORD url_len = kMaxUrlLength;
  if (SUCCEEDED(UrlCreateFromPathW(wpath.c_str(), url_buf, &url_len, 0))) {
    return std::wstring(url_buf);
  }
  return wpath;
}

std::string THLPlayerSession::SubtypeToCodecName(const GUID& subtype) {
  if (subtype == MFVideoFormat_H264 || subtype == MFVideoFormat_H264_ES) {
    return "h264";
  }
  if (subtype == MFVideoFormat_HEVC || subtype == MFVideoFormat_HEVC_ES) {
    return "hevc";
  }
  if (subtype == MFVideoFormat_VP90) return "vp9";
  if (subtype == MFVideoFormat_VP80) return "vp8";
  if (subtype == MFVideoFormat_AV1) return "av1";
  if (subtype == MFVideoFormat_MP4V) return "mpeg4";
  if (subtype == MFVideoFormat_MPEG2) return "mpeg2";
  if (subtype == MFAudioFormat_AAC) return "aac";
  if (subtype == MFAudioFormat_MP3) return "mp3";
  if (subtype == MFAudioFormat_Opus) return "opus";
  if (subtype == MFAudioFormat_FLAC) return "flac";
  if (subtype == MFAudioFormat_Dolby_AC3) return "ac3";
  if (subtype == MFAudioFormat_Dolby_DDPlus) return "eac3";
  if (subtype == MFAudioFormat_PCM) return "pcm";
  if (subtype == MFAudioFormat_Float) return "pcm_f32";
  return "";
}

}  // namespace thlplayer_flutter
