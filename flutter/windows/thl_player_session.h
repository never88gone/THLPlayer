#ifndef FLUTTER_PLUGIN_THL_PLAYER_SESSION_H_
#define FLUTTER_PLUGIN_THL_PLAYER_SESSION_H_

#include <windows.h>
#include <d3d11.h>
#include <dxgi.h>
#include <mfapi.h>
#include <mfmediaengine.h>
#include <wrl/client.h>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/texture_registrar.h>

#include <atomic>
#include <chrono>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace thlplayer_flutter {

using PlatformThreadPoster = std::function<void(std::function<void()>)>;

class THLPlayerSession {
 public:
  THLPlayerSession(int64_t player_id,
                   const flutter::EncodableMap& args,
                   flutter::BinaryMessenger* messenger,
                   flutter::TextureRegistrar* texture_registrar,
                   PlatformThreadPoster post_to_platform);
  ~THLPlayerSession();

  THLPlayerSession(const THLPlayerSession&) = delete;
  THLPlayerSession& operator=(const THLPlayerSession&) = delete;

  int64_t player_id() const { return player_id_; }
  int64_t texture_id() const { return texture_id_; }

  // Playback lifecycle & controls
  void Prepare();
  void Play();
  void Pause();
  void Stop();
  void Dispose();

  void SeekTo(int64_t position_ms, bool accurate);
  void SetSpeed(double speed);
  void SetVolume(double volume);
  void SetPitch(double pitch);
  void SetLooping(bool looping);

  int64_t GetPositionMs();
  int64_t GetDurationMs();

  flutter::EncodableList GetTracks();
  void SelectTrack(int32_t track_index);
  void CloseTrack(const std::string& type);

  bool LoadSubtitle(const std::string& url, bool activate);
  void SetSubtitleDelay(double delay_seconds);
  void SetAudioDelay(double delay_seconds);

  bool MountSecondaryAudio(const std::string& url);
  bool UnmountSecondaryAudio();

  void SetDeinterlaceMode(const std::string& mode);
  void SetRangeLoop(bool enabled, int64_t start_ms, int64_t end_ms);
  flutter::EncodableList ExtractEmbeddedFonts();

  flutter::EncodableMap GetStats();
  flutter::EncodableMap GetMediaInfo();
  std::vector<uint8_t> TakeSnapshotPng();

  void SetColorAdjustment(double brightness, double saturation, double contrast);
  void SetRotationDegrees(double degrees);

  // Called by COM MediaEngineNotify callback on MF worker thread.
  void OnMediaEngineEvent(DWORD event, DWORD_PTR param1, DWORD param2);

 private:
  class MediaEngineNotify;
  class SecondaryAudioNotify;

  bool InitializeD3D11(bool prefer_hardware);
  bool InitializeMediaEngine();
  bool EnsureFrameTextures(uint32_t width, uint32_t height);
  void RenderLoop();
  void TransferCurrentFrame();
  const FlutterDesktopPixelBuffer* CopyPixelBuffer(size_t width, size_t height);

  void EmitPrepared();
  void EmitPlaybackState(const std::string& state, bool is_playing);
  void EmitLoadingState(bool is_buffering);
  void EmitVideoSize(int width, int height);
  void EmitPosition();
  void EmitSeekComplete(int64_t position_ms, int error_code);
  void EmitCompleted();
  void EmitTracksChanged();
  void EmitError(int code, const std::string& message);
  void EmitCurrentStateSnapshot();
  void SendEvent(flutter::EncodableMap payload);

  void SyncSecondaryAudioState();

  static std::wstring Utf8ToWide(const std::string& str);
  static std::string WideToUtf8(const std::wstring& wstr);
  static std::wstring NormalizeMediaSourceUrl(const std::string& raw_url);
  static std::string SubtypeToCodecName(const GUID& subtype);

  int64_t player_id_;
  int64_t texture_id_ = -1;

  flutter::TextureRegistrar* texture_registrar_;
  PlatformThreadPoster post_to_platform_;

  std::unique_ptr<flutter::TextureVariant> texture_variant_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> event_channel_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> event_sink_;
  std::mutex sink_mutex_;

  // Configuration from create()
  std::string source_url_;
  bool auto_play_ = false;
  bool looping_ = false;
  bool hardware_decode_requested_ = true;
  bool accurate_seek_ = true;
  std::atomic<bool> using_hardware_decode_{false};
  std::atomic<double> volume_{1.0};
  std::atomic<double> speed_{1.0};
  std::atomic<double> pitch_{1.0};
  std::atomic<double> subtitle_delay_{0.0};
  std::atomic<double> audio_delay_{0.0};
  std::string deinterlace_mode_ = "auto";
  std::string secondary_audio_url_;

  // Color adjustment & rotation
  std::atomic<double> brightness_{1.0};
  std::atomic<double> saturation_{1.0};
  std::atomic<double> contrast_{1.0};
  std::atomic<double> rotation_degrees_{0.0};

  // A-B Range Loop
  std::atomic<bool> range_loop_enabled_{false};
  std::atomic<int64_t> range_loop_start_ms_{0};
  std::atomic<int64_t> range_loop_end_ms_{0};
  std::atomic<int32_t> range_loop_count_{0};

  // Playback state flags
  std::atomic<bool> is_disposed_{false};
  std::atomic<bool> is_prepared_{false};
  std::atomic<bool> is_playing_{false};
  std::atomic<bool> is_stopped_{false};
  std::string current_state_ = "idle";
  std::mutex state_mutex_;

  // Video dimensions & metadata
  std::atomic<int> video_width_{0};
  std::atomic<int> video_height_{0};
  std::atomic<double> fps_in_meta_{0.0};
  std::atomic<double> fps_at_output_{0.0};
  std::atomic<int64_t> bitrate_{0};
  std::atomic<int32_t> sample_rate_{0};
  std::string vcodec_;
  std::string acodec_;
  std::string format_name_;
  std::mutex meta_mutex_;

  // Media Foundation & D3D11 objects
  Microsoft::WRL::ComPtr<ID3D11Device> d3d_device_;
  Microsoft::WRL::ComPtr<ID3D11DeviceContext> d3d_context_;
  Microsoft::WRL::ComPtr<IMFDXGIDeviceManager> dxgi_manager_;
  UINT dxgi_reset_token_ = 0;

  Microsoft::WRL::ComPtr<IMFMediaEngine> media_engine_;
  Microsoft::WRL::ComPtr<IMFMediaEngineEx> media_engine_ex_;
  Microsoft::WRL::ComPtr<MediaEngineNotify> media_notify_;

  // Optional secondary audio engine
  Microsoft::WRL::ComPtr<IMFMediaEngine> secondary_audio_engine_;
  Microsoft::WRL::ComPtr<SecondaryAudioNotify> secondary_notify_;
  std::mutex secondary_mutex_;

  // D3D11 frame transfer textures (render target + CPU readback staging)
  Microsoft::WRL::ComPtr<ID3D11Texture2D> rt_texture_;
  Microsoft::WRL::ComPtr<ID3D11Texture2D> staging_texture_;
  uint32_t tex_width_ = 0;
  uint32_t tex_height_ = 0;

  // Double-buffered RGBA pixel buffer for Flutter PixelBufferTexture
  std::mutex buffer_mutex_;
  std::vector<uint8_t> rgba_buffers_[2];
  int front_buffer_index_ = 0;
  size_t front_width_ = 0;
  size_t front_height_ = 0;
  FlutterDesktopPixelBuffer flutter_pixel_buffer_{};

  // Render & telemetry thread
  std::thread render_thread_;
  std::atomic<bool> render_running_{false};
  std::atomic<bool> force_frame_transfer_{false};
  std::mutex engine_mutex_;
  std::mutex d3d_mutex_;

  Microsoft::WRL::ComPtr<IMFMediaEngine> GetMediaEngine();
  Microsoft::WRL::ComPtr<IMFMediaEngineEx> GetMediaEngineEx();

  // Alive flag shared with platform thread callbacks
  std::shared_ptr<std::atomic<bool>> alive_token_;
};

}  // namespace thlplayer_flutter

#endif  // FLUTTER_PLUGIN_THL_PLAYER_SESSION_H_
