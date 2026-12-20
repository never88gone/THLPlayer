import Cocoa
import FlutterMacOS
import THLPlayer

public class ThlplayerPlugin: NSObject, FlutterPlugin {
    private let registrar: FlutterPluginRegistrar
    private var sessions: [Int64: THLPlayerSession] = [:]
    private var nextPlayerId: Int64 = 1
    private var pcmTapObserver: NSObjectProtocol?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "thlplayer", binaryMessenger: registrar.messenger)
        let instance = ThlplayerPlugin(registrar: registrar)
        registrar.addMethodCallDelegate(instance, channel: channel)
    }

    init(registrar: FlutterPluginRegistrar) {
        self.registrar = registrar
        super.init()
        pcmTapObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("THLPlayerSetAudioPcmTapEnabled"),
            object: nil,
            queue: nil
        ) { note in
            let enabled = (note.userInfo?["enabled"] as? Bool) ?? false
            THLPlayerSession.setGlobalPcmTapEnabled(enabled)
        }
    }

    deinit {
        if let obs = pcmTapObserver {
            NotificationCenter.default.removeObserver(obs)
            pcmTapObserver = nil
        }
        for session in sessions.values {
            session.dispose()
        }
        sessions.removeAll()
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]

        switch call.method {
        case "getPlatformVersion":
            result("macOS \(ProcessInfo.processInfo.operatingSystemVersionString) / THLPlayer \(THLPlayer.playerVersion())")
        case "create":
            handleCreate(args: args, result: result)
        case "dispose":
            handleDispose(args: args, result: result)
        default:
            guard let playerId = (args["playerId"] as? NSNumber)?.int64Value,
                  let session = sessions[playerId] else {
                result(FlutterError(code: "INVALID_PLAYER", message: "Player instance not found", details: nil))
                return
            }
            dispatchSessionMethod(call.method, args: args, session: session, result: result)
        }
    }

    private func handleCreate(args: [String: Any], result: @escaping FlutterResult) {
        let playerId = nextPlayerId
        nextPlayerId += 1
        let session = THLPlayerSession(
            playerId: playerId,
            args: args,
            messenger: registrar.messenger,
            textureRegistry: registrar.textures
        )
        sessions[playerId] = session
        result([
            "playerId": playerId,
            "textureId": session.textureId,
        ])
    }

    private func handleDispose(args: [String: Any], result: @escaping FlutterResult) {
        if let playerId = (args["playerId"] as? NSNumber)?.int64Value,
           let session = sessions.removeValue(forKey: playerId) {
            session.dispose()
        }
        result(nil)
    }

    private func dispatchSessionMethod(
        _ method: String,
        args: [String: Any],
        session: THLPlayerSession,
        result: @escaping FlutterResult
    ) {
        switch method {
        case "prepare":
            session.prepare()
            result(nil)
        case "play":
            session.play()
            result(nil)
        case "pause":
            session.pause()
            result(nil)
        case "stop":
            session.stop()
            result(nil)
        case "seekTo":
            let pos = (args["positionMs"] as? NSNumber)?.intValue ?? 0
            let accurate = (args["accurate"] as? Bool) ?? true
            session.seekTo(positionMs: pos, accurate: accurate)
            result(nil)
        case "setSpeed":
            session.setSpeed((args["speed"] as? NSNumber)?.doubleValue ?? 1.0)
            result(nil)
        case "setVolume":
            session.setVolume((args["volume"] as? NSNumber)?.doubleValue ?? 1.0)
            result(nil)
        case "setPitch":
            session.setPitch((args["pitch"] as? NSNumber)?.doubleValue ?? 1.0)
            result(nil)
        case "setLooping":
            session.setLooping((args["looping"] as? Bool) ?? false)
            result(nil)
        case "getPosition":
            result(session.currentPositionMs())
        case "getDuration":
            result(session.durationMs())
        case "getTracks":
            result(session.getTracks())
        case "selectTrack":
            let index = (args["trackIndex"] as? NSNumber)?.int32Value ?? -1
            session.selectTrack(index)
            result(nil)
        case "closeTrack":
            let type = (args["type"] as? String) ?? ""
            session.closeTrack(type: type)
            result(nil)
        case "loadSubtitle":
            let url = (args["url"] as? String) ?? ""
            let activate = (args["activate"] as? Bool) ?? true
            session.loadSubtitle(urlString: url, activate: activate) { ok in
                result(ok)
            }
        case "setSubtitleDelay":
            session.setSubtitleDelay((args["delaySeconds"] as? NSNumber)?.doubleValue ?? 0.0)
            result(nil)
        case "setAudioDelay":
            session.setAudioDelay((args["delaySeconds"] as? NSNumber)?.doubleValue ?? 0.0)
            result(nil)
        case "mountSecondaryAudio":
            let url = (args["url"] as? String) ?? ""
            session.mountSecondaryAudio(urlString: url) { ok in
                result(ok)
            }
        case "unmountSecondaryAudio":
            session.unmountSecondaryAudio { ok in
                result(ok)
            }
        case "setDeinterlaceMode":
            let mode = (args["mode"] as? String) ?? "auto"
            session.setDeinterlaceMode(mode)
            result(nil)
        case "setRangeLoop":
            let enabled = (args["enabled"] as? Bool) ?? false
            let startMs = (args["startMs"] as? NSNumber)?.intValue ?? 0
            let endMs = (args["endMs"] as? NSNumber)?.intValue ?? 0
            session.setRangeLoop(enabled: enabled, startMs: startMs, endMs: endMs)
            result(nil)
        case "extractEmbeddedFonts":
            session.extractEmbeddedFonts { fonts in
                result(fonts)
            }
        case "getStats":
            result(session.getStats())
        case "getMediaInfo":
            result(session.getMediaInfo())
        case "takeSnapshot":
            if let pngData = session.takeSnapshot() {
                result(FlutterStandardTypedData(bytes: pngData))
            } else {
                result(nil)
            }
        case "setColorAdjustment":
            let brightness = (args["brightness"] as? NSNumber)?.doubleValue ?? 1.0
            let saturation = (args["saturation"] as? NSNumber)?.doubleValue ?? 1.0
            let contrast = (args["contrast"] as? NSNumber)?.doubleValue ?? 1.0
            session.setColorAdjustment(brightness: brightness, saturation: saturation, contrast: contrast)
            result(nil)
        case "setRotationDegrees":
            let degrees = (args["degrees"] as? NSNumber)?.doubleValue ?? 0.0
            session.setRotationDegrees(degrees)
            result(nil)
        case "setSuppressSubtitleRendering":
            let suppress = (args["suppress"] as? Bool) ?? false
            session.setSuppressSubtitleRendering(suppress)
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }
}
