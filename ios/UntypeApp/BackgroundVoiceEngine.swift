import AVFoundation
import Combine
import Foundation
import UIKit

struct HistoryEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let text: String
    let date: Date
    let sttMs: Int
}

@MainActor
final class BackgroundVoiceEngine: ObservableObject {
    static let shared = BackgroundVoiceEngine()

    @Published var isSessionActive: Bool = false
    @Published var isRecording: Bool = false
    @Published var isProcessing: Bool = false
    @Published var isModelLoaded: Bool = false
    @Published var statusMessage: String = ""
    @Published var audioLevel: Float = 0
    @Published var sessionAliveUntil: Date?
    @Published var remainingText: String = ""
    @Published var history: [HistoryEntry] = []

    @Published var dictionary: [String] {
        didSet { UntypeShared.dictionary = dictionary }
    }

    @Published var pauseOnBluetooth: Bool {
        didSet { UntypeShared.pauseOnBluetooth = pauseOnBluetooth }
    }

    @Published var selectedLanguage: String {
        didSet { UntypeShared.language = selectedLanguage }
    }

    @Published var sessionMinutes: Int {
        didSet {
            UntypeShared.sessionMinutes = sessionMinutes
            if isSessionActive {
                extendSessionDeadline()
            }
        }
    }

    private var audioEngine: AVAudioEngine?
    nonisolated(unsafe) private var converter: AVAudioConverter?
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!

    private let sampleLock = NSLock()
    nonisolated(unsafe) private var recordedSamples: [Float] = []
    nonisolated(unsafe) private var capturingAudio: Bool = false
    nonisolated(unsafe) private var lastLevelSentAt: CFTimeInterval = 0
    nonisolated(unsafe) private var silenceDurationSec: Double = 0
    nonisolated(unsafe) private var flushedChunks: [[Float]] = []      // cut on pauses, waiting for the main actor

    // Streaming chunk state (allows 40+ min / unlimited dictation with <2 MB RAM)
    private var inFlightChunks: Int = 0
    private var pendingFinalize: Bool = false
    private var currentUtteranceParts: [String] = []
    private var currentUtteranceMs: Int = 0
    private var lastTranscription: Task<Void, Never>?                  // chunks are transcribed strictly in order
    private var lastSpeechAt = Date()
    private static let silenceLimit: TimeInterval = 180                // a forgotten recording stops by itself

    private var heartbeatTimer: Timer?
    private var routeRecoveryTask: Task<Void, Never>?
    private var observersRegistered = false

    private init() {
        self.selectedLanguage = UntypeShared.language
        self.sessionMinutes = UntypeShared.sessionMinutes
        self.dictionary = UntypeShared.dictionary
        self.pauseOnBluetooth = UntypeShared.pauseOnBluetooth
        self.history = Self.loadHistory()
        registerDarwinObservers()
        registerAudioInterruptionObserver()
        registerRouteChangeObserver()
        registerEngineConfigurationObserver()
        Task { await preloadModel() }
    }

    func addDictionaryWord(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !dictionary.contains(trimmed) else { return }
        dictionary.insert(trimmed, at: 0)
    }

    func removeDictionaryWord(_ word: String) {
        dictionary.removeAll { $0 == word }
    }

    func preloadModel() async {
        guard !isModelLoaded else { return }
        do {
            try await TinyASRBridge.shared.loadAsync()
            isModelLoaded = true
            statusMessage = ""
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func activateSession(autoStartRecording: Bool = false) {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self = self else { return }
                guard granted else {
                    self.statusMessage = NSLocalizedString("No microphone access", comment: "")
                    UntypeShared.phase = "error"
                    return
                }
                self.startBackgroundAudioEngine()
                if autoStartRecording {
                    self.startRecording()
                }
            }
        }
    }

    func stopSession() {
        routeRecoveryTask?.cancel()
        routeRecoveryTask = nil
        stopAudioEngine()
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        isSessionActive = false
        isRecording = false
        isProcessing = false
        pendingFinalize = false
        inFlightChunks = 0
        currentUtteranceParts.removeAll()
        currentUtteranceMs = 0
        sessionAliveUntil = nil
        remainingText = ""
        UntypeShared.clearHeartbeat()
        UntypeShared.phase = "idle"
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func extendSessionDeadline() {
        let deadline = Date().addingTimeInterval(TimeInterval(sessionMinutes * 60))
        sessionAliveUntil = deadline
        UntypeShared.writeHeartbeat(aliveUntil: deadline.timeIntervalSince1970)
        updateRemainingText()
    }

    private func startEngine() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP]
        )
        // Always prefer the iPhone's built-in microphone (never car Bluetooth HFP mic)
        if let builtInMic = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try? session.setPreferredInput(builtInMic)
        }
        try session.setActive(true)

        if audioEngine == nil {
            let engine = AVAudioEngine()
            let input = engine.inputNode
            let inputFormat = input.outputFormat(forBus: 0)
            guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
                throw NSError(domain: "UntypeAudio", code: 1, userInfo: [NSLocalizedDescriptionKey: NSLocalizedString("No microphone access", comment: "")])
            }
            let conv = AVAudioConverter(from: inputFormat, to: targetFormat)
            self.converter = conv

            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
                self?.processInputBuffer(buffer)
            }

            engine.prepare()
            try engine.start()
            self.audioEngine = engine
        } else if audioEngine?.isRunning == false {
            try audioEngine?.start()
        }
    }

    private func startBackgroundAudioEngine() {
        do {
            try startEngine()

            isSessionActive = true
            statusMessage = ""
            extendSessionDeadline()
            UntypeShared.phase = "idle"
            startHeartbeatTimer()

            if !isModelLoaded {
                Task { await preloadModel() }
            }
        } catch {
            statusMessage = String(format: NSLocalizedString("Audio error: %@", comment: ""), error.localizedDescription)
            UntypeShared.phase = "error"
        }
    }

    private func stopAudioEngine() {
        sampleLock.lock()
        flushedChunks.removeAll()
        capturingAudio = false
        recordedSamples.removeAll(keepingCapacity: false)
        silenceDurationSec = 0
        sampleLock.unlock()

        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        audioEngine = nil
        converter = nil
    }

    private func startHeartbeatTimer() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.isSessionActive else { return }
                guard let until = self.sessionAliveUntil else { return }
                if self.isRecording && Date().timeIntervalSince(self.lastSpeechAt) > Self.silenceLimit {
                    self.stopRecordingAndTranscribe()
                }
                if Date() >= until && !self.isRecording && !self.isProcessing && self.inFlightChunks == 0 {
                    self.stopSession()
                    return
                }
                UntypeShared.writeHeartbeat(aliveUntil: until.timeIntervalSince1970)
                self.updateRemainingText()
            }
        }
    }

    private func updateRemainingText() {
        guard let until = sessionAliveUntil else {
            remainingText = ""
            return
        }
        let sec = max(0, Int(until.timeIntervalSinceNow))
        let h = sec / 3600
        let m = (sec % 3600) / 60
        if h > 0 {
            remainingText = String(format: NSLocalizedString("%dh %dm", comment: ""), h, m)
        } else {
            remainingText = String(format: NSLocalizedString("%dm", comment: ""), max(1, m))
        }
    }

    // MARK: - Recording Control (Streaming Chunks every 10-25s)

    func startRecording() {
        if !isSessionActive {
            activateSession(autoStartRecording: true)
            return
        }
        guard !isRecording, !isProcessing else { return }

        if audioEngine?.isRunning != true {
            // Never show a red key over a dead microphone (after a call, for example).
            do { try restartEngine() } catch { endSession(with: error); return }
        }

        sampleLock.lock()
        flushedChunks.removeAll()
        recordedSamples.removeAll(keepingCapacity: true)
        recordedSamples.reserveCapacity(16000 * 26)
        silenceDurationSec = 0
        capturingAudio = true
        sampleLock.unlock()

        pendingFinalize = false
        currentUtteranceParts.removeAll()
        currentUtteranceMs = 0
        lastSpeechAt = Date()

        extendSessionDeadline()
        isRecording = true
        audioLevel = 0
        UntypeShared.phase = "recording"
    }

    func cancelRecording() {
        sampleLock.lock()
        flushedChunks.removeAll()
        capturingAudio = false
        recordedSamples.removeAll(keepingCapacity: false)
        silenceDurationSec = 0
        sampleLock.unlock()

        isRecording = false
        isProcessing = false
        pendingFinalize = false
        currentUtteranceParts.removeAll()
        currentUtteranceMs = 0
        audioLevel = 0
        UntypeShared.phase = "idle"
    }

    func stopRecordingAndTranscribe() {
        guard isRecording else { return }

        sampleLock.lock()
        capturingAudio = false
        let tailSamples = recordedSamples
        let waiting = flushedChunks
        flushedChunks.removeAll()
        recordedSamples.removeAll(keepingCapacity: false)
        silenceDurationSec = 0
        sampleLock.unlock()

        isRecording = false
        audioLevel = 0
        pendingFinalize = true
        for chunk in waiting { enqueueChunkForTranscription(samples: chunk, isFinal: false) }

        if tailSamples.count >= 2400 {
            isProcessing = true
            UntypeShared.phase = "processing"
            enqueueChunkForTranscription(samples: tailSamples, isFinal: true)
        } else if inFlightChunks > 0 {
            isProcessing = true
            UntypeShared.phase = "processing"
        } else {
            finishUtterance()
        }
    }

    private func enqueueChunkForTranscription(samples: [Float], isFinal: Bool) {
        inFlightChunks += 1
        let lang = selectedLanguage
        let dict = dictionary

        let previous = lastTranscription
        lastTranscription = Task {
            await previous?.value
            do {
                let result = try await TinyASRBridge.shared.transcribe(samples: samples, language: lang, dictionary: dict)
                await MainActor.run {
                    self.inFlightChunks = max(0, self.inFlightChunks - 1)
                    if !result.text.isEmpty {
                        self.currentUtteranceParts.append(result.text)
                        self.currentUtteranceMs += result.sttMs
                        self.lastSpeechAt = Date()
                        if self.isSessionActive { self.extendSessionDeadline() }      // silence must not keep the session alive
                        UntypeShared.publishTranscribedText(result.text)
                    }
                    if (isFinal || self.pendingFinalize) && self.inFlightChunks == 0 && !self.isRecording {
                        self.finishUtterance()
                    }
                }
            } catch {
                await MainActor.run {
                    self.inFlightChunks = max(0, self.inFlightChunks - 1)
                    self.statusMessage = error.localizedDescription
                    if (isFinal || self.pendingFinalize) && self.inFlightChunks == 0 && !self.isRecording {
                        self.finishUtterance()
                    }
                }
            }
        }
    }

    private func sendFlushedChunks() {
        sampleLock.lock()
        let waiting = flushedChunks
        flushedChunks.removeAll()
        sampleLock.unlock()
        for chunk in waiting { enqueueChunkForTranscription(samples: chunk, isFinal: false) }
    }

    private func finishUtterance() {
        pendingFinalize = false
        isProcessing = false
        let fullText = currentUtteranceParts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if !fullText.isEmpty {
            addHistory(text: fullText, sttMs: currentUtteranceMs)
        }
        currentUtteranceParts.removeAll()
        currentUtteranceMs = 0
        UntypeShared.phase = "idle"
    }

    private nonisolated func processInputBuffer(_ buffer: AVAudioPCMBuffer) {
        sampleLock.lock()
        let active = capturingAudio
        sampleLock.unlock()
        guard active else { return }

        let pcmFloats: [Float]
        if buffer.format.sampleRate == 16000 && buffer.format.channelCount == 1 && buffer.format.commonFormat == .pcmFormatFloat32,
           let ptr = buffer.floatChannelData?[0] {
            pcmFloats = Array(UnsafeBufferPointer(start: ptr, count: Int(buffer.frameLength)))
        } else if let conv = converter {
            let ratio = 16000.0 / buffer.format.sampleRate
            let outCapacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
            guard let outBuf = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outCapacity) else { return }
            var provided = false
            var err: NSError?
            conv.convert(to: outBuf, error: &err) { _, outStatus in
                if provided {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                provided = true
                outStatus.pointee = .haveData
                return buffer
            }
            guard err == nil, let ptr = outBuf.floatChannelData?[0], outBuf.frameLength > 0 else { return }
            pcmFloats = Array(UnsafeBufferPointer(start: ptr, count: Int(outBuf.frameLength)))
        } else {
            return
        }

        // Compute RMS for voice level + pause detection
        var sumSq: Float = 0
        for s in pcmFloats { sumSq += s * s }
        let rms = sqrt(sumSq / Float(max(1, pcmFloats.count)))
        let norm = min(1.0, max(0.0, rms * 9.0))
        let bufDurSec = Double(pcmFloats.count) / 16000.0

        var didFlush = false

        sampleLock.lock()
        if capturingAudio {
            recordedSamples.append(contentsOf: pcmFloats)
            if rms < 0.008 {
                silenceDurationSec += bufDurSec
            } else {
                silenceDurationSec = 0
            }

            let durSec = Double(recordedSamples.count) / 16000.0
            let shouldFlush =
                (durSec >= 10.0 && silenceDurationSec >= 0.55) ||
                (durSec >= 22.0 && silenceDurationSec >= 0.25) ||
                (durSec >= 25.0)

            if shouldFlush {
                flushedChunks.append(recordedSamples)
                didFlush = true
                recordedSamples.removeAll(keepingCapacity: true)
                silenceDurationSec = 0
            }
        }
        let now = CACurrentMediaTime()
        let shouldSendLevel = (now - lastLevelSentAt) > 0.08
        if shouldSendLevel { lastLevelSentAt = now }
        sampleLock.unlock()

        if didFlush {
            Task { @MainActor [weak self] in self?.sendFlushedChunks() }
        }

        if shouldSendLevel {
            UntypeShared.defaults.set(norm, forKey: UntypeShared.Key.lastLevel)
            UntypeShared.post(UntypeShared.Notify.evtLevel)
            Task { @MainActor [weak self] in
                self?.audioLevel = norm
            }
        }
    }

    // MARK: - Darwin Notifications (from UntypeKeyboard)

    private func registerDarwinObservers() {
        guard !observersRegistered else { return }
        observersRegistered = true

        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let cb: CFNotificationCallback = { _, observer, name, _, _ in
            guard let observer = observer, let name = name?.rawValue as String? else { return }
            let engine = Unmanaged<BackgroundVoiceEngine>.fromOpaque(observer).takeUnretainedValue()
            Task { @MainActor in
                switch name {
                case String(UntypeShared.Notify.cmdStart):
                    engine.startRecording()
                case String(UntypeShared.Notify.cmdStop):
                    engine.stopRecordingAndTranscribe()
                case String(UntypeShared.Notify.cmdCancel):
                    engine.cancelRecording()
                default:
                    break
                }
            }
        }

        CFNotificationCenterAddObserver(center, selfPtr, cb, UntypeShared.Notify.cmdStart, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(center, selfPtr, cb, UntypeShared.Notify.cmdStop, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(center, selfPtr, cb, UntypeShared.Notify.cmdCancel, nil, .deliverImmediately)
    }

    private func registerAudioInterruptionObserver() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            guard let self = self,
                  let info = note.userInfo,
                  let typeVal = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeVal) else { return }
            Task { @MainActor in
                if type == .began {
                    if self.isRecording {
                        self.stopRecordingAndTranscribe()
                    }
                } else if type == .ended && self.isSessionActive {
                    try? self.restartEngine()      // if it fails, startRecording() tries again and reports
                }
            }
        }
    }

    private func registerRouteChangeObserver() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            // Only real devices coming and going: our own setCategory / setPreferredInput also post this notification.
            guard let self = self,
                  let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                  reason == .newDeviceAvailable || reason == .oldDeviceUnavailable else { return }
            Task { @MainActor in
                if reason == .newDeviceAvailable && self.pauseOnBluetooth && self.isSessionActive && !self.isRecording && !self.isProcessing {
                    let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
                    let hasBluetoothOrCar = outputs.contains { port in
                        port.portType == .bluetoothA2DP || port.portType == .bluetoothHFP || port.portType == .bluetoothLE || port.portType == .carAudio
                    }
                    if hasBluetoothOrCar {
                        self.stopSession()
                        self.statusMessage = NSLocalizedString("Paused for Bluetooth audio. Tap Start session to dictate.", comment: "")
                        return
                    }
                }
                self.rebuildEngineAfterRouteChange()
            }
        }
    }

    /// Back to the iPhone's own microphone after Bluetooth / CarPlay / headphones; speech recorded so far is kept.
    /// Uses debounced retries because car Bluetooth handshakes take 0.4–1.8s and briefly reject immediate engine restarts.
    private func rebuildEngineAfterRouteChange() {
        guard isSessionActive else { return }
        routeRecoveryTask?.cancel()
        routeRecoveryTask = Task { @MainActor [weak self] in
            let delaysNs: [UInt64] = [450_000_000, 900_000_000, 1_800_000_000]
            for (idx, delay) in delaysNs.enumerated() {
                try? await Task.sleep(nanoseconds: delay)
                guard !Task.isCancelled, let self = self, self.isSessionActive else { return }
                if idx == 0 {
                    self.statusMessage = NSLocalizedString("Reconnecting audio…", comment: "")
                }
                do {
                    try self.restartEngine()
                    self.statusMessage = ""
                    return
                } catch {
                    if idx == delaysNs.count - 1 {
                        self.stopSession()
                        self.statusMessage = NSLocalizedString("Audio device changed. Tap Start session to continue.", comment: "")
                    }
                }
            }
        }
    }

    /// iOS stops the engine by itself when the audio hardware changes: bring it back, or the app gets suspended.
    private func registerEngineConfigurationObserver() {
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            Task { @MainActor in
                guard self.isSessionActive, self.audioEngine?.isRunning != true else { return }
                self.rebuildEngineAfterRouteChange()
            }
        }
    }

    private func restartEngine() throws {
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        audioEngine = nil
        converter = nil
        try startEngine()
    }

    private func endSession(with error: Error) {
        stopSession()
        statusMessage = NSLocalizedString("Audio interrupted. Tap Start session to continue.", comment: "")
    }

    // MARK: - History

    private func addHistory(text: String, sttMs: Int) {
        let entry = HistoryEntry(id: UUID(), text: text, date: Date(), sttMs: sttMs)
        history.insert(entry, at: 0)
        if history.count > 50 { history = Array(history.prefix(50)) }
        if let data = try? JSONEncoder().encode(history) {
            UntypeShared.defaults.set(data, forKey: UntypeShared.Key.history)
        }
    }

    private static func loadHistory() -> [HistoryEntry] {
        guard let data = UntypeShared.defaults.data(forKey: UntypeShared.Key.history),
              let items = try? JSONDecoder().decode([HistoryEntry].self, from: data) else {
            return []
        }
        return items
    }
}
