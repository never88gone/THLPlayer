package com.never88gone.thlplayer.flutter.thlplayer;

import android.content.Context;
import android.graphics.Bitmap;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.PixelCopy;
import android.view.Surface;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.never88gone.thlplayer.IMediaPlayer;
import com.never88gone.thlplayer.IjkMediaMeta;
import com.never88gone.thlplayer.IjkMediaPlayer;
import com.never88gone.thlplayer.MediaInfo;
import com.never88gone.thlplayer.THLOptions;
import com.never88gone.thlplayer.THLPlayer;
import com.never88gone.thlplayer.misc.IMediaFormat;
import com.never88gone.thlplayer.misc.ITrackInfo;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.EventChannel;
import io.flutter.view.TextureRegistry;

final class THLPlayerAndroidInstance implements EventChannel.StreamHandler {

    interface SnapshotCallback {
        void onResult(@Nullable byte[] pngBytes);
    }

    private final long playerId;
    private final Context context;
    private final TextureRegistry.SurfaceProducer surfaceProducer;
    private final EventChannel eventChannel;
    private final Handler mainHandler = new Handler(Looper.getMainLooper());

    private THLPlayer player;
    private Surface surface;
    private EventChannel.EventSink eventSink;

    private boolean isDisposed = false;
    private boolean isPrepared = false;
    private boolean autoPlay = false;
    private boolean looping = false;
    private float volume = 1.0f;
    private float speed = 1.0f;
    private int videoWidth = 0;
    private int videoHeight = 0;
    private int videoRotation = 0;
    private int bufferedPercent = 0;
    private String currentState = "idle";

    // A-B range loop state
    private boolean rangeLoopEnabled = false;
    private long rangeLoopStartMs = 0;
    private long rangeLoopEndMs = 0;
    private int rangeLoopCount = 0;
    private long lastRangeLoopTriggerAtMs = 0;

    private final Runnable positionTicker = new Runnable() {
        @Override
        public void run() {
            if (isDisposed || player == null) {
                return;
            }
            if (isPrepared && player.isPlaying()) {
                long posMs = Math.max(0L, player.getCurrentPosition());
                long durMs = Math.max(0L, player.getDuration());
                long bufferedMs = (durMs > 0 && bufferedPercent > 0)
                        ? (durMs * bufferedPercent / 100L)
                        : Math.max(0L, player.getVideoCachedDuration());

                if (rangeLoopEnabled && rangeLoopEndMs > rangeLoopStartMs && posMs >= rangeLoopEndMs) {
                    long now = System.currentTimeMillis();
                    if (now - lastRangeLoopTriggerAtMs >= 120L) {
                        lastRangeLoopTriggerAtMs = now;
                        rangeLoopCount += 1;
                        player.seekToAccurate(rangeLoopStartMs);
                        Map<String, Object> loopEvent = new HashMap<>();
                        loopEvent.put("event", "rangeLoop");
                        loopEvent.put("startMs", (int) rangeLoopStartMs);
                        loopEvent.put("endMs", (int) rangeLoopEndMs);
                        loopEvent.put("loopCount", rangeLoopCount);
                        sendEvent(loopEvent);
                    }
                }

                Map<String, Object> posEvent = new HashMap<>();
                posEvent.put("event", "position");
                posEvent.put("positionMs", (int) posMs);
                posEvent.put("durationMs", (int) durMs);
                posEvent.put("bufferedMs", (int) bufferedMs);
                sendEvent(posEvent);
            }
            long delay = rangeLoopEnabled ? 80L : 250L;
            mainHandler.postDelayed(this, delay);
        }
    };

    THLPlayerAndroidInstance(
            long playerId,
            @NonNull Context context,
            @NonNull Map<String, Object> args,
            @NonNull BinaryMessenger messenger,
            @NonNull TextureRegistry textureRegistry
    ) {
        this.playerId = playerId;
        this.context = context.getApplicationContext();
        this.surfaceProducer = textureRegistry.createSurfaceProducer();
        this.eventChannel = new EventChannel(messenger, "thlplayer/events_" + playerId);
        this.eventChannel.setStreamHandler(this);

        this.surfaceProducer.setCallback(new TextureRegistry.SurfaceProducer.Callback() {
            @Override
            public void onSurfaceAvailable() {
                attachSurface();
            }

            @Override
            public void onSurfaceCleanup() {
                if (player != null) {
                    player.setSurface(null);
                }
                surface = null;
            }
        });

        initPlayer(args);
    }

    long getTextureId() {
        return surfaceProducer.id();
    }

    private void initPlayer(@NonNull Map<String, Object> args) {
        player = new THLPlayer();

        Object autoPlayArg = args.get("autoPlay");
        if (autoPlayArg instanceof Boolean) {
            autoPlay = (Boolean) autoPlayArg;
        }
        Object loopingArg = args.get("looping");
        if (loopingArg instanceof Boolean) {
            looping = (Boolean) loopingArg;
        }
        Object volumeArg = args.get("volume");
        if (volumeArg instanceof Number) {
            volume = Math.max(0f, Math.min(1f, ((Number) volumeArg).floatValue()));
        }
        Object speedArg = args.get("speed");
        if (speedArg instanceof Number) {
            speed = Math.max(0.25f, Math.min(4.0f, ((Number) speedArg).floatValue()));
        }

        @SuppressWarnings("unchecked")
        Map<String, Object> optionsMap = args.get("options") instanceof Map
                ? (Map<String, Object>) args.get("options")
                : Collections.emptyMap();

        THLOptions options = buildOptions(optionsMap);
        player.setOptions(options);
        applyExtraOptions(optionsMap);

        player.setOption(IjkMediaPlayer.OPT_CATEGORY_PLAYER, "start-on-prepared", autoPlay ? 1 : 0);
        player.setLooping(looping);
        player.setVolume(volume, volume);
        player.setSpeed(speed);

        Object secondaryAudio = optionsMap.get("secondaryAudioUrl");
        if (secondaryAudio instanceof String && !((String) secondaryAudio).isEmpty()) {
            player.setSecondaryAudio((String) secondaryAudio);
        }

        attachSurface();
        setupListeners();

        String url = args.get("url") instanceof String ? (String) args.get("url") : "";
        @SuppressWarnings("unchecked")
        Map<String, String> headers = args.get("headers") instanceof Map
                ? (Map<String, String>) args.get("headers")
                : null;

        try {
            if (!url.isEmpty()) {
                Uri uri = Uri.parse(url);
                if (uri.getScheme() == null) {
                    File file = new File(url);
                    if (file.exists()) {
                        player.setDataSource(file.getAbsolutePath());
                    } else {
                        player.setDataSource(url);
                    }
                } else if (headers != null && !headers.isEmpty()) {
                    player.setDataSource(context, uri, headers);
                } else {
                    player.setDataSource(context, uri);
                }
            }
        } catch (Throwable t) {
            emitError(-1, "setDataSource failed: " + t.getMessage());
        }

        mainHandler.post(positionTicker);
    }

    private void attachSurface() {
        if (isDisposed || player == null || surfaceProducer == null) {
            return;
        }
        Surface newSurface = surfaceProducer.getSurface();
        if (newSurface != null) {
            surface = newSurface;
            player.setSurface(newSurface);
        }
    }

    private void setupListeners() {
        player.setOnPreparedListener(mp -> {
            if (isDisposed) return;
            isPrepared = true;
            videoWidth = mp.getVideoWidth();
            videoHeight = mp.getVideoHeight();
            updateSurfaceProducerSize();

            Map<String, Object> ev = new HashMap<>();
            ev.put("event", "prepared");
            ev.put("durationMs", (int) Math.max(0L, mp.getDuration()));
            ev.put("width", videoWidth);
            ev.put("height", videoHeight);
            ev.put("tracks", getTracks());
            sendEvent(ev);

            emitPlaybackState(autoPlay ? "playing" : "prepared", mp.isPlaying());
        });

        player.setOnVideoSizeChangedListener((mp, width, height, sarNum, sarDen) -> {
            if (isDisposed) return;
            if (width > 0 && height > 0) {
                videoWidth = width;
                videoHeight = height;
                updateSurfaceProducerSize();

                Map<String, Object> ev = new HashMap<>();
                ev.put("event", "videoSize");
                ev.put("width", width);
                ev.put("height", height);
                ev.put("sarNum", sarNum);
                ev.put("sarDen", sarDen);
                ev.put("rotation", videoRotation);
                sendEvent(ev);
            }
        });

        player.setOnBufferingUpdateListener((mp, percent) -> {
            if (isDisposed) return;
            bufferedPercent = Math.max(0, Math.min(100, percent));
            long dur = Math.max(0L, mp.getDuration());
            Map<String, Object> ev = new HashMap<>();
            ev.put("event", "loadingState");
            ev.put("isBuffering", false);
            ev.put("bufferingProgress", bufferedPercent);
            ev.put("playableDurationMs", (int) (dur * bufferedPercent / 100L));
            sendEvent(ev);
        });

        player.setOnInfoListener((mp, what, extra) -> {
            if (isDisposed) return false;
            if (what == IMediaPlayer.MEDIA_INFO_BUFFERING_START) {
                Map<String, Object> ev = new HashMap<>();
                ev.put("event", "loadingState");
                ev.put("isBuffering", true);
                ev.put("bufferingProgress", bufferedPercent);
                ev.put("playableDurationMs", 0);
                sendEvent(ev);
            } else if (what == IMediaPlayer.MEDIA_INFO_BUFFERING_END
                    || what == IMediaPlayer.MEDIA_INFO_VIDEO_RENDERING_START) {
                Map<String, Object> ev = new HashMap<>();
                ev.put("event", "loadingState");
                ev.put("isBuffering", false);
                ev.put("bufferingProgress", bufferedPercent);
                ev.put("playableDurationMs", 0);
                sendEvent(ev);
                if (what == IMediaPlayer.MEDIA_INFO_VIDEO_RENDERING_START) {
                    emitPlaybackState("playing", mp.isPlaying());
                }
            } else if (what == IMediaPlayer.MEDIA_INFO_VIDEO_ROTATION_CHANGED) {
                videoRotation = extra;
                Map<String, Object> ev = new HashMap<>();
                ev.put("event", "videoSize");
                ev.put("width", videoWidth);
                ev.put("height", videoHeight);
                ev.put("sarNum", mp.getVideoSarNum());
                ev.put("sarDen", mp.getVideoSarDen());
                ev.put("rotation", videoRotation);
                sendEvent(ev);
            }
            return false;
        });

        player.setOnSeekCompleteListener(mp -> {
            if (isDisposed) return;
            Map<String, Object> ev = new HashMap<>();
            ev.put("event", "seekComplete");
            ev.put("positionMs", (int) Math.max(0L, mp.getCurrentPosition()));
            ev.put("error", 0);
            sendEvent(ev);
        });

        player.setOnCompletionListener(mp -> {
            if (isDisposed) return;
            sendEvent(Collections.singletonMap("event", "completed"));
            emitPlaybackState("completed", false);
        });

        player.setOnErrorListener((mp, what, extra) -> {
            if (isDisposed) return true;
            emitError(what, "MediaPlayer error (" + what + ", " + extra + ")");
            return true;
        });

        player.setOnTimedTextListener((mp, text) -> {
            if (isDisposed) return;
            Map<String, Object> ev = new HashMap<>();
            ev.put("event", "timedText");
            ev.put("text", text != null && text.getText() != null ? text.getText() : "");
            sendEvent(ev);
        });
    }

    private void updateSurfaceProducerSize() {
        if (videoWidth > 0 && videoHeight > 0 && surfaceProducer != null) {
            surfaceProducer.setSize(videoWidth, videoHeight);
        }
    }

    // MARK: - Playback Controls

    void prepare() {
        if (player == null) return;
        emitPlaybackState("preparing", false);
        player.prepareAsync();
    }

    void play() {
        if (player == null) return;
        player.start();
        emitPlaybackState("playing", true);
    }

    void pause() {
        if (player == null) return;
        player.pause();
        emitPlaybackState("paused", false);
    }

    void stop() {
        if (player == null) return;
        player.stop();
        emitPlaybackState("stopped", false);
    }

    void seekTo(long positionMs, boolean accurate) {
        if (player == null) return;
        if (accurate) {
            player.seekToAccurate(Math.max(0L, positionMs));
        } else {
            player.setOption(IjkMediaPlayer.OPT_CATEGORY_PLAYER, "enable-accurate-seek", 0);
            player.seekTo(Math.max(0L, positionMs));
        }
    }

    void setSpeed(float newSpeed) {
        this.speed = Math.max(0.25f, Math.min(4.0f, newSpeed));
        if (player != null) {
            player.setSpeed(this.speed);
        }
    }

    void setVolume(float newVolume) {
        this.volume = Math.max(0.0f, Math.min(1.0f, newVolume));
        if (player != null) {
            player.setVolume(this.volume, this.volume);
        }
    }

    void setLooping(boolean looping) {
        this.looping = looping;
        if (player != null) {
            player.setLooping(looping);
        }
    }

    long getPositionMs() {
        return player != null ? Math.max(0L, player.getCurrentPosition()) : 0L;
    }

    long getDurationMs() {
        return player != null ? Math.max(0L, player.getDuration()) : 0L;
    }

    void selectTrack(int trackIndex) {
        if (player != null && trackIndex >= 0) {
            player.selectTrack(trackIndex);
            Map<String, Object> ev = new HashMap<>();
            ev.put("event", "tracksChanged");
            ev.put("tracks", getTracks());
            sendEvent(ev);
        }
    }

    void closeTrack(@NonNull String type) {
        if (player == null) return;
        int trackType;
        switch (type) {
            case "video":
                trackType = ITrackInfo.MEDIA_TRACK_TYPE_VIDEO;
                break;
            case "audio":
                trackType = ITrackInfo.MEDIA_TRACK_TYPE_AUDIO;
                break;
            case "subtitle":
                trackType = ITrackInfo.MEDIA_TRACK_TYPE_TIMEDTEXT;
                break;
            default:
                return;
        }
        int current = player.getSelectedTrack(trackType);
        if (current >= 0) {
            player.deselectTrack(current);
            Map<String, Object> ev = new HashMap<>();
            ev.put("event", "tracksChanged");
            ev.put("tracks", getTracks());
            sendEvent(ev);
        }
    }

    void mountSecondaryAudio(@NonNull String url) {
        if (player != null) {
            player.setSecondaryAudio(url);
        }
    }

    void unmountSecondaryAudio() {
        if (player != null) {
            player.unloadSecondaryAudio();
        }
    }

    void setDeinterlaceMode(@NonNull String mode) {
        if (player != null) {
            player.setDeinterlace(mapDeinterlaceMode(mode));
        }
    }

    void setRangeLoop(boolean enabled, long startMs, long endMs) {
        this.rangeLoopEnabled = enabled && endMs > startMs;
        this.rangeLoopStartMs = Math.max(0L, startMs);
        this.rangeLoopEndMs = Math.max(0L, endMs);
        this.rangeLoopCount = 0;
        this.lastRangeLoopTriggerAtMs = 0L;
    }

    @NonNull
    List<Map<String, Object>> getTracks() {
        if (player == null) return Collections.emptyList();
        ITrackInfo[] tracks = player.getTrackInfo();
        if (tracks == null || tracks.length == 0) {
            return Collections.emptyList();
        }

        int selectedVideo = player.getSelectedTrack(ITrackInfo.MEDIA_TRACK_TYPE_VIDEO);
        int selectedAudio = player.getSelectedTrack(ITrackInfo.MEDIA_TRACK_TYPE_AUDIO);
        int selectedSub = player.getSelectedTrack(ITrackInfo.MEDIA_TRACK_TYPE_TIMEDTEXT);

        List<Map<String, Object>> list = new ArrayList<>();
        for (int i = 0; i < tracks.length; i++) {
            ITrackInfo info = tracks[i];
            if (info == null) continue;
            int rawType = info.getTrackType();
            String type;
            int selectedIdx;
            if (rawType == ITrackInfo.MEDIA_TRACK_TYPE_VIDEO) {
                type = "video";
                selectedIdx = selectedVideo;
            } else if (rawType == ITrackInfo.MEDIA_TRACK_TYPE_AUDIO) {
                type = "audio";
                selectedIdx = selectedAudio;
            } else if (rawType == ITrackInfo.MEDIA_TRACK_TYPE_TIMEDTEXT
                    || rawType == ITrackInfo.MEDIA_TRACK_TYPE_SUBTITLE) {
                type = "subtitle";
                selectedIdx = selectedSub;
            } else {
                continue;
            }

            IMediaFormat fmt = info.getFormat();
            String codecName = fmt != null ? safeString(fmt.getString(IjkMediaMeta.IJKM_KEY_CODEC_NAME)) : "";
            int width = fmt != null ? fmt.getInteger(IjkMediaMeta.IJKM_KEY_WIDTH) : 0;
            int height = fmt != null ? fmt.getInteger(IjkMediaMeta.IJKM_KEY_HEIGHT) : 0;
            int sampleRate = fmt != null ? fmt.getInteger(IjkMediaMeta.IJKM_KEY_SAMPLE_RATE) : 0;
            int bitrate = fmt != null ? fmt.getInteger(IjkMediaMeta.IJKM_KEY_BITRATE) : 0;

            Map<String, Object> item = new HashMap<>();
            item.put("index", i);
            item.put("type", type);
            item.put("title", info.getInfoInline() != null ? info.getInfoInline() : "");
            item.put("language", info.getLanguage() != null ? info.getLanguage() : "");
            item.put("codecName", codecName);
            item.put("width", width);
            item.put("height", height);
            item.put("sampleRate", sampleRate);
            item.put("bitrate", bitrate);
            item.put("selected", i == selectedIdx);
            list.add(item);
        }
        return list;
    }

    @NonNull
    Map<String, Object> getStats() {
        Map<String, Object> stats = new HashMap<>();
        if (player == null) return stats;

        int vdec = player.getVideoDecoder();
        boolean isHw = vdec == IjkMediaPlayer.FFP_PROPV_DECODER_MEDIACODEC;
        MediaInfo info = player.getMediaInfo();

        stats.put("fpsInMeta", 0.0);
        stats.put("fpsAtOutput", (double) player.getVideoOutputFramesPerSecond());
        stats.put("dropFrameRate", (double) player.getDropFrameRate());
        stats.put("dropFrameCount", 0);
        stats.put("bitrate", (int) player.getBitRate());
        stats.put("tcpSpeed", (int) player.getTcpSpeed());
        stats.put("trafficBytes", (int) player.getTrafficStatisticByteCount());
        stats.put("isHardwareDecoding", isHw);
        stats.put("isInterlacedDetected", false);
        stats.put("videoDecoder", info != null ? safeString(info.mVideoDecoder) : "");
        stats.put("audioDecoder", info != null ? safeString(info.mAudioDecoder) : "");
        return stats;
    }

    @NonNull
    Map<String, Object> getMediaInfo() {
        Map<String, Object> map = new HashMap<>();
        if (player == null) return map;

        MediaInfo info = player.getMediaInfo();
        String format = (info != null && info.mMeta != null) ? safeString(info.mMeta.mFormat) : "";
        int sampleRate = (info != null && info.mMeta != null && info.mMeta.mAudioStream != null)
                ? info.mMeta.mAudioStream.mSampleRate : 0;

        map.put("format", format);
        map.put("vcodec", info != null ? safeString(info.mVideoDecoder) : "");
        map.put("acodec", info != null ? safeString(info.mAudioDecoder) : "");
        map.put("width", videoWidth);
        map.put("height", videoHeight);
        map.put("durationMs", (int) getDurationMs());
        map.put("bitrate", (int) player.getBitRate());
        map.put("sampleRate", sampleRate);
        return map;
    }

    void takeSnapshot(@NonNull SnapshotCallback callback) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N || surface == null || !surface.isValid()
                || videoWidth <= 0 || videoHeight <= 0) {
            callback.onResult(null);
            return;
        }
        Bitmap bitmap = Bitmap.createBitmap(videoWidth, videoHeight, Bitmap.Config.ARGB_8888);
        try {
            PixelCopy.request(surface, bitmap, copyResult -> {
                if (copyResult == PixelCopy.SUCCESS) {
                    ByteArrayOutputStream out = new ByteArrayOutputStream();
                    bitmap.compress(Bitmap.CompressFormat.PNG, 100, out);
                    bitmap.recycle();
                    callback.onResult(out.toByteArray());
                } else {
                    bitmap.recycle();
                    callback.onResult(null);
                }
            }, mainHandler);
        } catch (Throwable t) {
            bitmap.recycle();
            callback.onResult(null);
        }
    }

    void dispose() {
        if (isDisposed) return;
        isDisposed = true;
        mainHandler.removeCallbacks(positionTicker);

        eventChannel.setStreamHandler(null);
        eventSink = null;

        if (player != null) {
            try {
                player.setSurface(null);
                player.stop();
            } catch (Throwable ignored) {
            }
            try {
                player.release();
            } catch (Throwable ignored) {
            }
            player = null;
        }

        if (surfaceProducer != null) {
            surfaceProducer.release();
        }
        surface = null;
    }

    // MARK: - EventChannel.StreamHandler

    @Override
    public void onListen(Object arguments, EventChannel.EventSink events) {
        this.eventSink = events;
        if (isPrepared && player != null) {
            emitPlaybackState(currentState, player.isPlaying());
        }
    }

    @Override
    public void onCancel(Object arguments) {
        this.eventSink = null;
    }

    // MARK: - Helpers

    private void emitPlaybackState(@NonNull String state, boolean isPlaying) {
        currentState = state;
        Map<String, Object> ev = new HashMap<>();
        ev.put("event", "playbackState");
        ev.put("state", state);
        ev.put("isPlaying", isPlaying);
        sendEvent(ev);
    }

    private void emitError(int code, @NonNull String message) {
        currentState = "error";
        Map<String, Object> ev = new HashMap<>();
        ev.put("event", "error");
        ev.put("code", code);
        ev.put("message", message);
        sendEvent(ev);
        emitPlaybackState("error", false);
    }

    private void sendEvent(@NonNull Map<String, Object> event) {
        if (isDisposed) return;
        if (Looper.myLooper() == Looper.getMainLooper()) {
            if (eventSink != null) {
                eventSink.success(event);
            }
        } else {
            mainHandler.post(() -> {
                if (!isDisposed && eventSink != null) {
                    eventSink.success(event);
                }
            });
        }
    }

    private static THLOptions buildOptions(@NonNull Map<String, Object> map) {
        THLOptions options = THLOptions.createDefault();
        if (map.get("hardwareDecode") instanceof Boolean) {
            options.setMediaCodecEnabled((Boolean) map.get("hardwareDecode"));
        }
        if (map.get("accurateSeek") instanceof Boolean) {
            options.setAccurateSeekEnabled((Boolean) map.get("accurateSeek"));
        }
        if (map.get("deinterlaceMode") instanceof String) {
            options.setDeinterlaceMode(mapDeinterlaceMode((String) map.get("deinterlaceMode")));
        }
        if (map.get("maxBufferSize") instanceof Number) {
            int maxBuf = ((Number) map.get("maxBufferSize")).intValue();
            if (maxBuf > 0) {
                options.setMaxBufferSize(maxBuf);
            }
        }
        return options;
    }

    @SuppressWarnings("unchecked")
    private void applyExtraOptions(@NonNull Map<String, Object> map) {
        if (player == null) return;
        if (map.get("formatOptions") instanceof Map) {
            Map<String, Object> fmtOpts = (Map<String, Object>) map.get("formatOptions");
            for (Map.Entry<String, Object> e : fmtOpts.entrySet()) {
                if (e.getValue() instanceof Number) {
                    player.setOption(IjkMediaPlayer.OPT_CATEGORY_FORMAT, e.getKey(),
                            ((Number) e.getValue()).longValue());
                } else if (e.getValue() != null) {
                    player.setOption(IjkMediaPlayer.OPT_CATEGORY_FORMAT, e.getKey(),
                            e.getValue().toString());
                }
            }
        }
        if (map.get("playerOptions") instanceof Map) {
            Map<String, Object> playerOpts = (Map<String, Object>) map.get("playerOptions");
            for (Map.Entry<String, Object> e : playerOpts.entrySet()) {
                if (e.getValue() instanceof Number) {
                    player.setOption(IjkMediaPlayer.OPT_CATEGORY_PLAYER, e.getKey(),
                            ((Number) e.getValue()).longValue());
                } else if (e.getValue() != null) {
                    player.setOption(IjkMediaPlayer.OPT_CATEGORY_PLAYER, e.getKey(),
                            e.getValue().toString());
                }
            }
        }
    }

    private static int mapDeinterlaceMode(@NonNull String mode) {
        switch (mode) {
            case "off":
                return THLOptions.DEINTERLACE_OFF;
            case "bwdif":
                return THLOptions.DEINTERLACE_BWDIF;
            case "yadif":
            case "field":
            case "hardwareMetal":
                return THLOptions.DEINTERLACE_YADIF;
            case "auto":
            default:
                return THLOptions.DEINTERLACE_AUTO;
        }
    }

    private static String safeString(@Nullable String s) {
        return s != null ? s : "";
    }
}
