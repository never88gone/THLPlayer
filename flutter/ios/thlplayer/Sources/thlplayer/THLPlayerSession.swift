import Flutter
import Foundation
import UIKit
import CoreVideo
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import THLPlayer

final class THLPlayerSession: NSObject, FlutterTexture, FlutterStreamHandler {
    let playerId: Int64
    private(set) var textureId: Int64 = 0

    private let textureRegistry: FlutterTextureRegistry
    private let eventChannel: FlutterEventChannel
    private var eventSink: FlutterEventSink?

    private let renderer: THLTextureRenderer
    private let player: THLPlayer
    private var isDisposed = false
    private var lastReportedWidth = 0
    private var lastReportedHeight = 0
    private var isInBackground = false
    private var wasPlayingBeforeBackground = false
    private var renderedFrameCount: UInt64 = 0
    private var foregroundRecoveryWorkItem: DispatchWorkItem?
    private var lastTimedText = ""
    private static var _globalPcmTapEnabled = false
    private static let globalPcmTapLock = NSLock()

    static var isGlobalPcmTapEnabled: Bool {
        globalPcmTapLock.lock()
        defer { globalPcmTapLock.unlock() }
        return _globalPcmTapEnabled
    }

    static func setGlobalPcmTapEnabled(_ enabled: Bool) {
        globalPcmTapLock.lock()
        _globalPcmTapEnabled = enabled
        globalPcmTapLock.unlock()
    }

    init(
        playerId: Int64,
        args: [String: Any],
        messenger: FlutterBinaryMessenger,
        textureRegistry: FlutterTextureRegistry
    ) {
        self.playerId = playerId
        self.textureRegistry = textureRegistry
        self.eventChannel = FlutterEventChannel(
            name: "thlplayer/events_\(playerId)",
            binaryMessenger: messenger
        )
        self.renderer = THLTextureRenderer(frame: .zero)

        let url = (args["url"] as? String) ?? ""
        let headers = args["headers"] as? [String: String]
        let optionsMap = args["options"] as? [String: Any] ?? [:]
        let options = Self.buildOptions(from: optionsMap, headers: headers)

        self.player = THLPlayer(content: url, options: options, videoRendering: self.renderer)
        super.init()

        if let autoPlay = args["autoPlay"] as? Bool {
            self.player.shouldAutoplay = autoPlay
        }
        if let looping = args["looping"] as? Bool {
            self.player.playbackLoop = looping ? 0 : 1
        }
        if let volume = args["volume"] as? Double {
            self.player.playbackVolume = Float(max(0.0, min(1.0, volume)))
        }
        if let speed = args["speed"] as? Double {
            self.player.playbackRate = Float(max(0.25, min(4.0, speed)))
        }
        if let secondaryAudioUrl = optionsMap["secondaryAudioUrl"] as? String, !secondaryAudioUrl.isEmpty {
            self.player.audioContentURL = URL(string: secondaryAudioUrl)
        }

        self.textureId = textureRegistry.register(self)
        self.eventChannel.setStreamHandler(self)

        self.renderer.onFrameAvailable = { [weak self] rawWidth, rawHeight in
            let width = Int(rawWidth)
            let height = Int(rawHeight)
            DispatchQueue.main.async {
                guard let self = self, !self.isDisposed else { return }
                self.renderedFrameCount &+= 1
                self.textureRegistry.textureFrameAvailable(self.textureId)
                if width > 0 && height > 0 &&
                    (width != self.lastReportedWidth || height != self.lastReportedHeight) {
                    self.lastReportedWidth = width
                    self.lastReportedHeight = height
                    self.emitVideoSize(width: width, height: height)
                }
            }
        }

        self.player.didLoopBlock = { [weak self] startTime, endTime, loopCount in
            guard let self = self, !self.isDisposed else { return }
            self.sendEvent([
                "event": "rangeLoop",
                "startMs": Int(startTime * 1000.0),
                "endMs": Int(endTime * 1000.0),
                "loopCount": loopCount,
            ])
        }

        if Self.isGlobalPcmTapEnabled {
            applyAudioPcmTap(enabled: true)
        }
        registerNotifications()
    }

    deinit {
        dispose()
    }

    // MARK: - FlutterTexture

    func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
        if isDisposed {
            return nil
        }
        guard let pb = renderer.copyLatestPixelBuffer() else {
            return nil
        }
        return Unmanaged.passRetained(pb)
    }

    // MARK: - FlutterStreamHandler

    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        self.eventSink = events
        emitCurrentStateSnapshot()
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        self.eventSink = nil
        return nil
    }

    // MARK: - Playback Controls

    func prepare() {
        player.prepareToPlay()
    }

    func play() {
        player.play()
    }

    func pause() {
        player.pause()
    }

    func stop() {
        player.stop()
    }

    func seekTo(positionMs: Int, accurate: Bool) {
        player.enableAccurateSeek(accurate)
        player.currentPlaybackTime = Double(max(0, positionMs)) / 1000.0
    }

    func setSpeed(_ speed: Double) {
        player.playbackRate = Float(max(0.25, min(4.0, speed)))
    }

    func setVolume(_ volume: Double) {
        player.playbackVolume = Float(max(0.0, min(1.0, volume)))
    }

    func setPitch(_ pitch: Double) {
        player.playbackPitch = Float(max(0.5, min(2.0, pitch)))
    }

    func setLooping(_ looping: Bool) {
        player.playbackLoop = looping ? 0 : 1
    }

    func currentPositionMs() -> Int {
        let pos = player.currentPlaybackTime
        return pos.isFinite && pos >= 0 ? Int(pos * 1000.0) : 0
    }

    func durationMs() -> Int {
        let dur = player.duration
        return dur.isFinite && dur >= 0 ? Int(dur * 1000.0) : 0
    }

    func selectTrack(_ index: Int32) {
        player.exchangeSelectedStream(index)
        lastTimedText = ""
        emitTimedTextIfChanged()
    }

    func closeTrack(type: String) {
        let nativeType: String
        switch type {
        case "video":
            nativeType = THL_VAL_TYPE__VIDEO
        case "audio":
            nativeType = THL_VAL_TYPE__AUDIO
        case "subtitle":
            nativeType = THL_VAL_TYPE__SUBTITLE
        default:
            return
        }
        player.closeCurrentStream(nativeType)
        if type == "subtitle" {
            lastTimedText = ""
            sendEvent(["event": "timedText", "text": ""])
        }
    }

    func setSuppressSubtitleRendering(_ suppress: Bool) {
        player.setSuppressSubtitleRendering(suppress)
    }

    func loadSubtitle(urlString: String, activate: Bool, completion: @escaping (Bool) -> Void) {
        guard let url = parseMediaURL(urlString) else {
            completion(false)
            return
        }
        if activate {
            player.loadThenActiveSubtitle(url) { success in
                completion(success)
            }
        } else {
            let ok = player.loadSubtitleOnly(url)
            completion(ok)
        }
    }

    func setSubtitleDelay(_ delaySeconds: Double) {
        player.setCurrentSubtitleExtraDelay(Float(delaySeconds))
    }

    func setAudioDelay(_ delaySeconds: Double) {
        player.setCurrentAudioExtraDelay(Float(delaySeconds))
    }

    func mountSecondaryAudio(urlString: String, completion: @escaping (Bool) -> Void) {
        guard let url = parseMediaURL(urlString) else {
            completion(false)
            return
        }
        player.mountSecondaryAudioURL(url) { success in
            completion(success)
        }
    }

    func unmountSecondaryAudio(completion: @escaping (Bool) -> Void) {
        player.unmountSecondaryAudio { success in
            completion(success)
        }
    }

    func setDeinterlaceMode(_ modeString: String) {
        if let mode = Self.mapDeinterlaceMode(modeString) {
            player.deinterlaceMode = mode
        }
    }

    func setRangeLoop(enabled: Bool, startMs: Int, endMs: Int) {
        if enabled && endMs > startMs {
            player.setLoopRangeStartTime(Double(startMs) / 1000.0, endTime: Double(endMs) / 1000.0)
        } else {
            player.enableRangeLoop = false
        }
    }

    func extractEmbeddedFonts(completion: @escaping ([String]) -> Void) {
        player.extractEmbeddedFonts { fontFamilies, _ in
            completion(fontFamilies)
        }
    }

    func setColorAdjustment(brightness: Double, saturation: Double, contrast: Double) {
        renderer.colorPreference = THLColorConvertPreference(
            brightness: Float(brightness),
            saturation: Float(saturation),
            contrast: Float(contrast)
        )
    }

    func setRotationDegrees(_ degrees: Double) {
        renderer.zRotateDegrees = Float(degrees)
    }

    private static func parseMetaInt(_ raw: Any?, defaultValue: Int = -1) -> Int {
        if let num = raw as? NSNumber { return num.intValue }
        if let str = raw as? String, let val = Int(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return val
        }
        return defaultValue
    }

    private static func parseMetaInt64(_ raw: Any?, defaultValue: Int64 = 0) -> Int64 {
        if let num = raw as? NSNumber { return num.int64Value }
        if let str = raw as? String, let val = Int64(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return val
        }
        return defaultValue
    }

    func getTracks() -> [[String: Any]] {
        let mediaMeta = player.monitor.mediaMeta as? [AnyHashable: Any]
        guard let rawStreams = mediaMeta?[THL_KEY_STREAMS] as? [Any] else {
            return []
        }
        let streams = rawStreams.compactMap { $0 as? [AnyHashable: Any] }
        let videoMeta = player.monitor.videoMeta as? [AnyHashable: Any]
        let audioMeta = player.monitor.audioMeta as? [AnyHashable: Any]
        let subtitleMeta = player.monitor.subtitleMeta as? [AnyHashable: Any]
        let selectedVideo = Self.parseMetaInt(videoMeta?[THL_KEY_STREAM_IDX])
        let selectedAudio = Self.parseMetaInt(audioMeta?[THL_KEY_STREAM_IDX])
        let selectedSub = Self.parseMetaInt(subtitleMeta?[THL_KEY_STREAM_IDX])

        var result: [[String: Any]] = []
        for stream in streams {
            guard let rawType = stream[THL_KEY_STREAM_TYPE] as? String else { continue }
            let mappedType: String
            let selectedIdx: Int
            if rawType == THL_VAL_TYPE__VIDEO {
                mappedType = "video"
                selectedIdx = selectedVideo
            } else if rawType == THL_VAL_TYPE__AUDIO {
                mappedType = "audio"
                selectedIdx = selectedAudio
            } else if rawType == THL_VAL_TYPE__SUBTITLE || rawType == "timedtext" || rawType == "subtitle" {
                mappedType = "subtitle"
                selectedIdx = selectedSub
            } else {
                continue
            }

            let streamIdx = Self.parseMetaInt(stream[THL_KEY_STREAM_IDX])
            if streamIdx < 0 { continue }

            result.append([
                "index": streamIdx,
                "type": mappedType,
                "title": (stream[THL_KEY_TITLE] as? String) ?? "",
                "language": (stream[THL_KEY_LANGUAGE] as? String) ?? "",
                "codecName": (stream[THL_KEY_CODEC_NAME] as? String) ?? "",
                "width": Self.parseMetaInt(stream[THL_KEY_WIDTH], defaultValue: 0),
                "height": Self.parseMetaInt(stream[THL_KEY_HEIGHT], defaultValue: 0),
                "sampleRate": Self.parseMetaInt(stream[THL_KEY_SAMPLE_RATE], defaultValue: 0),
                "bitrate": Self.parseMetaInt64(stream[THL_KEY_BITRATE], defaultValue: 0),
                "selected": streamIdx == selectedIdx,
            ])
        }
        return result
    }

    func getStats() -> [String: Any] {
        let monitor = player.monitor
        return [
            "fpsInMeta": Double(player.fpsInMeta),
            "fpsAtOutput": Double(player.fpsAtOutput),
            "dropFrameRate": Double(player.dropFrameRate()),
            "dropFrameCount": Int(player.dropFrameCount()),
            "bitrate": Int(monitor.bitrate),
            "tcpSpeed": Int(player.currentDownloadSpeed()),
            "trafficBytes": Int(player.trafficStatistic()),
            "isHardwareDecoding": player.isHardwareDecoding(),
            "isInterlacedDetected": player.isInterlacedSourceDetected,
            "videoDecoder": monitor.vdecoder ?? "",
            "audioDecoder": monitor.acodec ?? "",
        ]
    }

    func getMediaInfo() -> [String: Any] {
        let monitor = player.monitor
        let mediaMeta = monitor.mediaMeta as? [AnyHashable: Any]
        return [
            "format": (mediaMeta?[THL_KEY_FORMAT] as? String) ?? "",
            "vcodec": monitor.vcodec ?? "",
            "acodec": monitor.acodec ?? "",
            "width": Int(monitor.width),
            "height": Int(monitor.height),
            "durationMs": durationMs(),
            "bitrate": Int(monitor.bitrate),
            "sampleRate": Int(monitor.sampleRate),
        ]
    }

    func takeSnapshot() -> Data? {
        guard let pb = renderer.copyLatestPixelBuffer() else {
            return nil
        }
        let ciImage = CIImage(cvPixelBuffer: pb)
        let context = CIContext()
        let rect = CGRect(
            x: 0,
            y: 0,
            width: CVPixelBufferGetWidth(pb),
            height: CVPixelBufferGetHeight(pb)
        )
        guard let cgImage = context.createCGImage(ciImage, from: rect) else {
            return nil
        }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            data,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else {
            return nil
        }
        return data as Data
    }

    func dispose() {
        if isDisposed { return }
        isDisposed = true

        foregroundRecoveryWorkItem?.cancel()
        foregroundRecoveryWorkItem = nil
        NotificationCenter.default.removeObserver(self)
        eventChannel.setStreamHandler(nil)
        eventSink = nil

        player.audioSamplesCallback = nil
        player.didLoopBlock = nil
        player.stop()
        player.shutdown()
        renderer.invalidate()
        textureRegistry.unregisterTexture(textureId)
    }

    // MARK: - Notifications & Events

    private func registerNotifications() {
        let center = NotificationCenter.default
        let pairs: [(Notification.Name, Selector)] = [
            (.THLPlayerIsPreparedToPlay, #selector(onPrepared(_:))),
            (.THLPlayerPlaybackStateDidChange, #selector(onPlaybackStateChanged(_:))),
            (.THLPlayerLoadStateDidChange, #selector(onLoadStateChanged(_:))),
            (.THLPlayerNaturalSizeAvailable, #selector(onVideoSizeAvailable(_:))),
            (.THLPlayerZRotateAvailable, #selector(onVideoSizeAvailable(_:))),
            (.THLPlayerDidSeekComplete, #selector(onSeekComplete(_:))),
            (.THLPlayerCurrentPlaybackTimeDidChange, #selector(onPlaybackTimeTick(_:))),
            (.THLPlayerDidFinish, #selector(onPlaybackFinished(_:))),
            (.THLPlayerSelectedStreamDidChange, #selector(onStreamChanged(_:))),
            (.THLPlayerVideoDecoderFallback, #selector(onDecoderFallback(_:))),
        ]
        for (name, selector) in pairs {
            center.addObserver(self, selector: selector, name: name, object: player)
        }
        center.addObserver(
            self,
            selector: #selector(onAppDidEnterBackground(_:)),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(onAppWillEnterForeground(_:)),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(onAppDidBecomeActive(_:)),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(onGlobalPcmTapToggled(_:)),
            name: Notification.Name("THLPlayerSetAudioPcmTapEnabled"),
            object: nil
        )
    }

    @objc private func onGlobalPcmTapToggled(_ note: Notification) {
        guard !isDisposed else { return }
        let enabled = (note.userInfo?["enabled"] as? Bool) ?? false
        Self.setGlobalPcmTapEnabled(enabled)
        applyAudioPcmTap(enabled: enabled)
    }

    private func applyAudioPcmTap(enabled: Bool) {
        if !enabled {
            player.audioSamplesCallback = nil
            return
        }
        player.audioSamplesCallback = { [weak self] samples, sampleSize, sampleRate, channels in
            guard let self = self, !self.isDisposed else { return }
            if sampleSize < 0 || samples == nil {
                NotificationCenter.default.post(
                    name: Notification.Name("THLPlayerAudioPcmSamples"),
                    object: nil,
                    userInfo: [
                        "reset": true,
                        "sampleRate": Int(sampleRate),
                        "channels": Int(channels),
                    ]
                )
                return
            }
            guard let ptr = samples, sampleSize > 0, sampleRate > 0, channels > 0 else { return }
            let pcmData = Data(bytes: ptr, count: Int(sampleSize))
            NotificationCenter.default.post(
                name: Notification.Name("THLPlayerAudioPcmSamples"),
                object: nil,
                userInfo: [
                    "data": pcmData,
                    "sampleRate": Int(sampleRate),
                    "channels": Int(channels),
                ]
            )
        }
    }

    @objc private func onAppDidEnterBackground(_ note: Notification) {
        guard !isDisposed else { return }
        isInBackground = true
        foregroundRecoveryWorkItem?.cancel()
        foregroundRecoveryWorkItem = nil

        let isPreparingWithAutoPlay = (player.playbackSchedule.rawValue == 2 && player.shouldAutoplay)
        if player.isPlaying() || isPreparingWithAutoPlay {
            wasPlayingBeforeBackground = true
            if isPreparingWithAutoPlay {
                player.shouldAutoplay = false
            }
            player.pause()
        }
    }

    @objc private func onAppWillEnterForeground(_ note: Notification) {
        guard !isDisposed else { return }
        isInBackground = false
        renderer.handleApplicationDidBecomeActive()
    }

    @objc private func onAppDidBecomeActive(_ note: Notification) {
        guard !isDisposed else { return }
        let returningFromBackground = isInBackground || wasPlayingBeforeBackground
        isInBackground = false
        renderer.handleApplicationDidBecomeActive()

        if wasPlayingBeforeBackground {
            wasPlayingBeforeBackground = false
            if player.playbackSchedule.rawValue == 2 {
                player.shouldAutoplay = true
            } else {
                player.play()
            }
            scheduleForegroundStallGuard()
        } else if returningFromBackground && player.isPlaying() {
            scheduleForegroundStallGuard()
        }
    }

    private func scheduleForegroundStallGuard() {
        foregroundRecoveryWorkItem?.cancel()
        let baselineFrames = renderedFrameCount
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, !self.isDisposed, !self.isInBackground else { return }
            self.renderer.handleApplicationDidBecomeActive()
            let stillNoNewFrame = (self.renderedFrameCount == baselineFrames)
            let isBuffering = self.player.loadState.contains(.stalled)
            if stillNoNewFrame && !isBuffering && self.player.isPreparedToPlay && self.player.isPlaying() {
                let useHW = self.player.isHardwareDecoding()
                if self.player.switchVideoDecoder(useHW) {
                    self.player.play()
                    self.renderer.handleApplicationDidBecomeActive()
                }
            }
        }
        foregroundRecoveryWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: work)
    }

    @objc private func onPrepared(_ note: Notification) {
        if Self.isGlobalPcmTapEnabled {
            applyAudioPcmTap(enabled: true)
        }
        let durMs = durationMs()
        let size = player.naturalSize
        let width = Int(size.width)
        let height = Int(size.height)
        if width > 0 && height > 0 {
            lastReportedWidth = width
            lastReportedHeight = height
        }
        sendEvent([
            "event": "prepared",
            "durationMs": durMs,
            "width": width,
            "height": height,
            "tracks": getTracks(),
        ])
        emitPlaybackState()
    }

    @objc private func onPlaybackStateChanged(_ note: Notification) {
        emitPlaybackState()
    }

    @objc private func onLoadStateChanged(_ note: Notification) {
        let loadState = player.loadState
        let isStalled = loadState.contains(.stalled)
        let playableMs = player.playableDuration.isFinite && player.playableDuration >= 0
            ? Int(player.playableDuration * 1000.0)
            : 0
        sendEvent([
            "event": "loadingState",
            "isBuffering": isStalled,
            "bufferingProgress": Int(player.bufferingProgress),
            "playableDurationMs": playableMs,
        ])
    }

    @objc private func onVideoSizeAvailable(_ note: Notification) {
        let size = player.naturalSize
        let width = Int(size.width)
        let height = Int(size.height)
        if width > 0 && height > 0 {
            emitVideoSize(width: width, height: height)
        }
    }

    @objc private func onSeekComplete(_ note: Notification) {
        let errorCode = (note.userInfo?[THLPlayerDidSeekCompleteErrorKey] as? NSNumber)?.intValue ?? 0
        sendEvent([
            "event": "seekComplete",
            "positionMs": currentPositionMs(),
            "error": errorCode,
        ])
        emitTimedTextIfChanged()
    }

    @objc private func onPlaybackTimeTick(_ note: Notification) {
        let playableMs = player.playableDuration.isFinite && player.playableDuration >= 0
            ? Int(player.playableDuration * 1000.0)
            : 0
        sendEvent([
            "event": "position",
            "positionMs": currentPositionMs(),
            "durationMs": durationMs(),
            "bufferedMs": playableMs,
        ])
        emitTimedTextIfChanged()
    }

    private func emitTimedTextIfChanged() {
        let current = (player.currentSubtitleText() ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if current != lastTimedText {
            lastTimedText = current
            sendEvent([
                "event": "timedText",
                "text": current,
            ])
        }
    }

    @objc private func onPlaybackFinished(_ note: Notification) {
        let rawReason = (note.userInfo?[THLPlayerDidFinishReasonUserInfoKey] as? NSNumber)?.intValue ?? 0
        if rawReason == 1 {
            sendEvent([
                "event": "error",
                "code": -1,
                "message": "Playback error occurred",
            ])
        } else if rawReason == 0 {
            sendEvent(["event": "completed"])
        }
        emitPlaybackState()
    }

    @objc private func onStreamChanged(_ note: Notification) {
        sendEvent([
            "event": "tracksChanged",
            "tracks": getTracks(),
        ])
    }

    @objc private func onDecoderFallback(_ note: Notification) {
        let reason = (note.userInfo?["reason"] as? String) ?? "Hardware decoder fallback to software"
        sendEvent([
            "event": "decoderFallback",
            "reason": reason,
        ])
    }

    private func emitPlaybackState() {
        let schedule = player.playbackSchedule
        let stateStr: String
        switch schedule.rawValue {
        case 0, 1:
            stateStr = "idle"
        case 2:
            stateStr = "preparing"
        case 3:
            stateStr = "prepared"
        case 4:
            stateStr = "playing"
        case 5:
            stateStr = "paused"
        case 6:
            stateStr = "completed"
        case 7:
            stateStr = "stopped"
        case 8:
            stateStr = "error"
        default:
            stateStr = "idle"
        }
        sendEvent([
            "event": "playbackState",
            "state": stateStr,
            "isPlaying": player.isPlaying(),
        ])
    }

    private func emitVideoSize(width: Int, height: Int) {
        sendEvent([
            "event": "videoSize",
            "width": width,
            "height": height,
            "sarNum": 1,
            "sarDen": 1,
            // THLTextureRenderer already applies autoZRotate & zRotateDegrees in Metal.
            "rotation": 0,
        ])
    }

    private func emitCurrentStateSnapshot() {
        if player.isPreparedToPlay {
            onPrepared(Notification(name: .THLPlayerIsPreparedToPlay))
        } else {
            emitPlaybackState()
        }
    }

    private func sendEvent(_ payload: [String: Any]) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.isDisposed, let sink = self.eventSink else { return }
            sink(payload)
        }
    }

    // MARK: - Helpers

    private func parseMediaURL(_ urlString: String) -> URL? {
        if let parsed = URL(string: urlString), parsed.scheme != nil {
            return parsed
        }
        return URL(fileURLWithPath: urlString)
    }

    private static func buildOptions(from map: [String: Any], headers: [String: String]?) -> THLOptions {
        let options = THLOptions.byDefault()
        options.showHudView = false
        options.currentPlaybackTimeNotificationInterval = 0.25

        let hwDecode = (map["hardwareDecode"] as? Bool) ?? true
        options.setPlayerOptionIntValue(hwDecode ? 1 : 0, forKey: "videotoolbox_hwaccel")

        if let accurateSeek = map["accurateSeek"] as? Bool {
            options.setPlayerOptionIntValue(accurateSeek ? 1 : 0, forKey: "enable-accurate-seek")
        }
        if let deinterlaceStr = map["deinterlaceMode"] as? String,
           let mode = mapDeinterlaceMode(deinterlaceStr) {
            options.deinterlaceMode = mode
        }
        if let maxBufferSize = map["maxBufferSize"] as? Int, maxBufferSize > 0 {
            options.setPlayerOptionIntValue(Int64(maxBufferSize), forKey: "max-buffer-size")
        }
        if let enableCache = map["enablePlayCache"] as? Bool {
            options.enablePlayCache = enableCache
        }
        if let cacheDir = map["cacheDirectory"] as? String, !cacheDir.isEmpty {
            options.cacheDirectory = cacheDir
        }
        if let fastSeek = map["enableFastMemorySeekCache"] as? Bool {
            options.enableFastMemorySeekCache = fastSeek
        }
        if let fastRange = map["fastMemorySeekMaxRangeSec"] as? Double {
            options.fastMemorySeekMaxRange = fastRange
        }
        if let autoDetect = map["autoDetectInterlaced"] as? Bool {
            options.autoDetectInterlaced = autoDetect
        }
        if let fallback = map["autoFallbackToSoftwareDecoder"] as? Bool {
            options.autoFallbackToSoftwareDecoder = fallback
        }
        if let passthrough = map["audioPassthroughEnabled"] as? Bool {
            options.audioPassthroughEnabled = passthrough
        }

        if let headers = headers, !headers.isEmpty {
            let headerLines = headers.map { "\($0.key): \($0.value)" }.joined(separator: "\r\n")
            options.setFormatOptionValue(headerLines, forKey: "headers")
            if let ua = headers["User-Agent"] ?? headers["user-agent"] {
                options.setFormatOptionValue(ua, forKey: "user_agent")
            }
        }

        if let fmtOpts = map["formatOptions"] as? [String: Any] {
            for (k, v) in fmtOpts {
                if let intVal = v as? Int {
                    options.setFormatOptionIntValue(Int64(intVal), forKey: k)
                } else {
                    options.setFormatOptionValue("\(v)", forKey: k)
                }
            }
        }
        if let playerOpts = map["playerOptions"] as? [String: Any] {
            for (k, v) in playerOpts {
                if let intVal = v as? Int {
                    options.setPlayerOptionIntValue(Int64(intVal), forKey: k)
                } else {
                    options.setPlayerOptionValue("\(v)", forKey: k)
                }
            }
        }

        return options
    }

    private static func mapDeinterlaceMode(_ modeString: String) -> THLDeinterlaceMode? {
        switch modeString {
        case "auto":
            return THLDeinterlaceMode(rawValue: 0)
        case "off":
            return THLDeinterlaceMode(rawValue: 1)
        case "bwdif":
            return THLDeinterlaceMode(rawValue: 2)
        case "yadif":
            return THLDeinterlaceMode(rawValue: 3)
        case "field":
            return THLDeinterlaceMode(rawValue: 4)
        case "hardwareMetal":
            return THLDeinterlaceMode(rawValue: 5)
        default:
            return nil
        }
    }
}
