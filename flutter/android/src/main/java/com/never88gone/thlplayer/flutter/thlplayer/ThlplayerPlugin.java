package com.never88gone.thlplayer.flutter.thlplayer;

import android.content.Context;
import android.os.Build;

import androidx.annotation.NonNull;

import java.util.Collections;
import java.util.HashMap;
import java.util.Map;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.MethodChannel.MethodCallHandler;
import io.flutter.plugin.common.MethodChannel.Result;
import io.flutter.view.TextureRegistry;

public class ThlplayerPlugin implements FlutterPlugin, MethodCallHandler {

    private MethodChannel channel;
    private Context applicationContext;
    private BinaryMessenger binaryMessenger;
    private TextureRegistry textureRegistry;

    private final Map<Long, THLPlayerAndroidInstance> instances = new HashMap<>();
    private long nextPlayerId = 1L;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        applicationContext = binding.getApplicationContext();
        binaryMessenger = binding.getBinaryMessenger();
        textureRegistry = binding.getTextureRegistry();

        channel = new MethodChannel(binaryMessenger, "thlplayer");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull Result result) {
        @SuppressWarnings("unchecked")
        Map<String, Object> args = call.arguments instanceof Map
                ? (Map<String, Object>) call.arguments
                : Collections.emptyMap();

        switch (call.method) {
            case "getPlatformVersion":
                result.success("Android " + Build.VERSION.RELEASE + " / THLPlayer 0.0.1");
                return;
            case "create":
                handleCreate(args, result);
                return;
            case "dispose":
                handleDispose(args, result);
                return;
            default:
                break;
        }

        Object rawId = args.get("playerId");
        if (!(rawId instanceof Number)) {
            result.error("INVALID_PLAYER", "Missing playerId", null);
            return;
        }
        long playerId = ((Number) rawId).longValue();
        THLPlayerAndroidInstance instance = instances.get(playerId);
        if (instance == null) {
            result.error("INVALID_PLAYER", "Player instance not found: " + playerId, null);
            return;
        }

        dispatchInstanceMethod(call.method, args, instance, result);
    }

    private void handleCreate(@NonNull Map<String, Object> args, @NonNull Result result) {
        long playerId = nextPlayerId++;
        THLPlayerAndroidInstance instance = new THLPlayerAndroidInstance(
                playerId,
                applicationContext,
                args,
                binaryMessenger,
                textureRegistry
        );
        instances.put(playerId, instance);

        Map<String, Object> resp = new HashMap<>();
        resp.put("playerId", playerId);
        resp.put("textureId", instance.getTextureId());
        result.success(resp);
    }

    private void handleDispose(@NonNull Map<String, Object> args, @NonNull Result result) {
        Object rawId = args.get("playerId");
        if (rawId instanceof Number) {
            long playerId = ((Number) rawId).longValue();
            THLPlayerAndroidInstance instance = instances.remove(playerId);
            if (instance != null) {
                instance.dispose();
            }
        }
        result.success(null);
    }

    private void dispatchInstanceMethod(
            @NonNull String method,
            @NonNull Map<String, Object> args,
            @NonNull THLPlayerAndroidInstance instance,
            @NonNull Result result
    ) {
        switch (method) {
            case "prepare":
                instance.prepare();
                result.success(null);
                break;
            case "play":
                instance.play();
                result.success(null);
                break;
            case "pause":
                instance.pause();
                result.success(null);
                break;
            case "stop":
                instance.stop();
                result.success(null);
                break;
            case "seekTo": {
                long posMs = args.get("positionMs") instanceof Number
                        ? ((Number) args.get("positionMs")).longValue() : 0L;
                boolean accurate = !(args.get("accurate") instanceof Boolean)
                        || (Boolean) args.get("accurate");
                instance.seekTo(posMs, accurate);
                result.success(null);
                break;
            }
            case "setSpeed": {
                float speed = args.get("speed") instanceof Number
                        ? ((Number) args.get("speed")).floatValue() : 1.0f;
                instance.setSpeed(speed);
                result.success(null);
                break;
            }
            case "setVolume": {
                float volume = args.get("volume") instanceof Number
                        ? ((Number) args.get("volume")).floatValue() : 1.0f;
                instance.setVolume(volume);
                result.success(null);
                break;
            }
            case "setPitch":
                // Pitch adjustment without tempo change is handled natively on Apple; no-op on Android.
                result.success(null);
                break;
            case "setLooping": {
                boolean looping = args.get("looping") instanceof Boolean
                        && (Boolean) args.get("looping");
                instance.setLooping(looping);
                result.success(null);
                break;
            }
            case "getPosition":
                result.success((int) instance.getPositionMs());
                break;
            case "getDuration":
                result.success((int) instance.getDurationMs());
                break;
            case "getTracks":
                result.success(instance.getTracks());
                break;
            case "selectTrack": {
                int idx = args.get("trackIndex") instanceof Number
                        ? ((Number) args.get("trackIndex")).intValue() : -1;
                instance.selectTrack(idx);
                result.success(null);
                break;
            }
            case "closeTrack": {
                String type = args.get("type") instanceof String ? (String) args.get("type") : "";
                instance.closeTrack(type);
                result.success(null);
                break;
            }
            case "loadSubtitle":
                // External SRT/VTT/ASS subtitle files on Android are parsed and rendered in Flutter.
                result.success(true);
                break;
            case "setSubtitleDelay":
            case "setAudioDelay":
            case "setColorAdjustment":
            case "setRotationDegrees":
                result.success(null);
                break;
            case "mountSecondaryAudio": {
                String url = args.get("url") instanceof String ? (String) args.get("url") : "";
                instance.mountSecondaryAudio(url);
                result.success(!url.isEmpty());
                break;
            }
            case "unmountSecondaryAudio":
                instance.unmountSecondaryAudio();
                result.success(true);
                break;
            case "setDeinterlaceMode": {
                String mode = args.get("mode") instanceof String ? (String) args.get("mode") : "auto";
                instance.setDeinterlaceMode(mode);
                result.success(null);
                break;
            }
            case "setRangeLoop": {
                boolean enabled = args.get("enabled") instanceof Boolean && (Boolean) args.get("enabled");
                long startMs = args.get("startMs") instanceof Number ? ((Number) args.get("startMs")).longValue() : 0L;
                long endMs = args.get("endMs") instanceof Number ? ((Number) args.get("endMs")).longValue() : 0L;
                instance.setRangeLoop(enabled, startMs, endMs);
                result.success(null);
                break;
            }
            case "extractEmbeddedFonts":
                result.success(Collections.emptyList());
                break;
            case "getStats":
                result.success(instance.getStats());
                break;
            case "getMediaInfo":
                result.success(instance.getMediaInfo());
                break;
            case "takeSnapshot":
                instance.takeSnapshot(result::success);
                break;
            default:
                result.notImplemented();
                break;
        }
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        if (channel != null) {
            channel.setMethodCallHandler(null);
            channel = null;
        }
        for (THLPlayerAndroidInstance instance : instances.values()) {
            instance.dispose();
        }
        instances.clear();
    }
}
