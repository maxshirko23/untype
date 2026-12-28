import AppKit
import IOKit.pwr_mgt
import SwiftUI

enum TrayIconKind: Equatable {
    case ready
    case recording
    case processing
}

@MainActor
final class TrayIconState: ObservableObject {
    @Published var kind: TrayIconKind = .ready
}

enum TrayIconRenderer {
    static func image(for kind: TrayIconKind, isDarkMenuBar: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let isRecording = (kind == .recording)
        let isProcessing = (kind == .processing)

        let img = NSImage(size: size, flipped: true) { _ in
            let inkColor: NSColor
            if isRecording {
                inkColor = isDarkMenuBar
                    ? NSColor(white: 0.96, alpha: 1.0)
                    : NSColor(red: 0.098, green: 0.098, blue: 0.106, alpha: 1.0)
            } else {
                inkColor = NSColor.labelColor
            }

            let s: CGFloat = 0.74
            let ox: CGFloat = (18.0 - 20.0 * s) * 0.5
            let oy: CGFloat = (18.0 - 18.0 * s) * 0.5

            let bars: [(x: CGFloat, y: CGFloat, h: CGFloat)]
            if isRecording {
                bars = [(1, 10, 7), (5, 3, 14), (9, 8, 9), (13, 5, 12)]
            } else if isProcessing {
                bars = [(1, 13, 4), (5, 13, 4), (9, 13, 4), (13, 13, 4)]
            } else {
                bars = [(1, 13, 4), (5, 7, 10), (9, 3, 14), (13, 10, 7)]
            }

            inkColor.setFill()
            for bar in bars {
                let rect = NSRect(x: ox + bar.x * s, y: oy + bar.y * s, width: 2.4 * s, height: bar.h * s)
                NSBezierPath(roundedRect: rect, xRadius: 1.2 * s, yRadius: 1.2 * s).fill()
            }

            let caretColor = isRecording
                ? NSColor(red: 1.0, green: 0.224, blue: 0.173, alpha: 1.0)
                : inkColor
            caretColor.setFill()
            let caretRect = NSRect(x: ox + 17.0 * s, y: oy + 1.0 * s, width: 2.0 * s, height: 16.0 * s)
            NSBezierPath(roundedRect: caretRect, xRadius: 0.4 * s, yRadius: 0.4 * s).fill()

            return true
        }
        img.isTemplate = !isRecording
        return img
    }
}

@MainActor
final class DictationController: ObservableObject {
    let state = AppState()
    let trayState = TrayIconState()
    let updater = UpdateChecker()
    let asr = TinyASRNative()
    let recorder = AudioRecorder()
    let hotkey = HotkeyMonitor()
    let hud = FloatingHUDController()

    private var setupWindow: NSWindow?
    private var shortcutDownAt: Date?
    private var hideHUDTask: Task<Void, Never>?
    private var chunkLoopTask: Task<Void, Never>?
    private var isChunkLoopRunning: Bool = false
    private var activeSessionID: UUID = UUID()
    private var accumulatedChunks: [String] = []
    private var accumulatedSttMs: Int = 0
    private var permissionTimer: Timer?
    private var sleepAssertionID: IOPMAssertionID = 0
    private var sleepObserver: Any?

    private func setPhase(_ newPhase: DictationPhase) {
        if state.phase != newPhase {
            state.phase = newPhase
        }
        let nextTray: TrayIconKind
        if newPhase.isRecording { nextTray = .recording }
        else if newPhase.isBusy { nextTray = .processing }
        else { nextTray = .ready }
        if trayState.kind != nextTray {
            trayState.kind = nextTray
        }
    }

    private func beginPreventSleep() {
        guard sleepAssertionID == 0 else { return }
        _ = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Untype voice dictation in progress" as CFString,
            &sleepAssertionID
        )
    }

    private func endPreventSleep() {
        if sleepAssertionID != 0 {
            IOPMAssertionRelease(sleepAssertionID)
            sleepAssertionID = 0
        }
    }

    func bootstrap() {
        hud.bind(to: state)
        hotkey.binding = state.shortcut

        recorder.onLevel = { [weak self] rms in
            Task { @MainActor in
                self?.state.pushLevel(rms)
            }
        }

        hotkey.isRecordingProvider = { [weak self] in
            self?.state.phase.isRecording ?? false
        }
        hotkey.onShortcutDown = { [weak self] in
            Task { @MainActor in self?.handleShortcutDown() }
        }
        hotkey.onShortcutUp = { [weak self] in
            Task { @MainActor in self?.handleShortcutUp() }
        }
        hotkey.onCancelRecording = { [weak self] in
            Task { @MainActor in self?.cancelRecording() }
        }
        hotkey.onCapturedShortcut = { [weak self] captured in
            Task { @MainActor in self?.handleCapturedShortcut(captured) }
        }
        hotkey.onCancelCapture = { [weak self] in
            Task { @MainActor in self?.cancelShortcutCapture() }
        }

        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                if self.state.phase.isRecording {
                    self.finishRecordingAndTranscribe()
                }
            }
        }

        refreshPermissions(promptAccessibility: false)
        if state.hasAccessibility {
            hotkey.start()
        }
        if !state.hasMicrophone || !state.hasAccessibility {
            showSetupWindow()
        }

        // Load embedded TinyASR natively in-process (~95 ms, zero Python)
        Task {
            do {
                try await asr.loadAsync()
                state.engineReady = true
                state.engineStatus = "Ready"
            } catch {
                state.engineReady = false
                state.engineStatus = error.localizedDescription
                NSLog("[Untype] Native TinyASR load error: %@", error.localizedDescription)
            }
        }

        startPermissionPolling()
        updater.checkIfDue()
    }

    func shutdown() {
        permissionTimer?.invalidate()
        if let obs = sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            sleepObserver = nil
        }
        isChunkLoopRunning = false
        chunkLoopTask?.cancel()
        endPreventSleep()
        hotkey.stop()
        recorder.stopAndDiscard()
        asr.shutdown()
    }

    func showSetupWindow() {
        if let win = setupWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let view = makeMenuBarView()
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(x: 0, y: 0, width: 320, height: 410)
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = 24
        hosting.layer?.masksToBounds = true

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 410),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.standardWindowButton(.closeButton)?.isHidden = true
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = true
        win.isMovableByWindowBackground = true
        win.level = .floating
        win.isReleasedWhenClosed = false
        win.contentView = hosting
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.setupWindow = win
    }

    private func closeSetupWindowIfReady() {
        guard state.hasMicrophone && state.hasAccessibility else { return }
        if let win = setupWindow {
            win.orderOut(nil)
            setupWindow = nil
        }
    }

    func makeMenuBarView() -> MenuBarView {
        MenuBarView(
            state: state,
            updater: updater,
            onToggleRecording: { [weak self] in self?.toggleFromMenu() },
            onCancelRecording: { [weak self] in self?.cancelRecording() },
            onOpenAccessibility: { [weak self] in self?.openAccessibilitySettings() },
            onRequestMicrophone: { [weak self] in self?.requestMicrophone() },
            onOpenMissingPermission: { [weak self] in self?.openMissingPermissionSettings() },
            onBeginShortcutCapture: { [weak self] in self?.beginShortcutCapture() },
            onRetryShortcutCapture: { [weak self] in self?.retryShortcutCapture() },
            onCancelShortcutCapture: { [weak self] in self?.cancelShortcutCapture() },
            onSaveShortcut: { [weak self] in self?.saveCapturedShortcut() },
            onToggleLaunchAtLogin: { [weak self] in self?.toggleLaunchAtLogin() },
            onQuit: { [weak self] in
                self?.shutdown()
                NSApp.terminate(nil)
            }
        )
    }

    func refreshPermissions(promptAccessibility: Bool = false) {
        let ax = HotkeyMonitor.hasAccessibilityPermission(prompt: promptAccessibility)
        let mic = AudioRecorder.hasPermission()
        let wasAX = state.hasAccessibility
        if state.hasAccessibility != ax { state.hasAccessibility = ax }
        if state.hasMicrophone != mic { state.hasMicrophone = mic }
        if ax && !wasAX { hotkey.start() }
        closeSetupWindowIfReady()
    }

    func openAccessibilitySettings() {
        _ = HotkeyMonitor.hasAccessibilityPermission(prompt: true)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func requestMicrophone() {
        Task {
            let ok = await AudioRecorder.requestPermission()
            if state.hasMicrophone != ok { state.hasMicrophone = ok }
            if !ok, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                NSWorkspace.shared.open(url)
            }
            if !state.hasMicrophone || !state.hasAccessibility {
                showSetupWindow()
            } else {
                closeSetupWindowIfReady()
            }
        }
    }

    func openMissingPermissionSettings() {
        if !state.hasMicrophone { requestMicrophone() }
        else if !state.hasAccessibility { openAccessibilitySettings() }
    }

    // MARK: - Shortcut capture

    func beginShortcutCapture() {
        state.shortcutCapture = .waiting
        state.activeScreen = .shortcut
        hotkey.isCapturing = true
    }

    func retryShortcutCapture() {
        state.shortcutCapture = .waiting
        hotkey.isCapturing = true
    }

    func cancelShortcutCapture() {
        hotkey.isCapturing = false
        state.shortcutCapture = .waiting
        if state.activeScreen == .shortcut {
            state.activeScreen = .ready
        }
    }

    func saveCapturedShortcut() {
        if case .confirm(let newBinding) = state.shortcutCapture {
            state.shortcut = newBinding
            hotkey.binding = newBinding
        }
        hotkey.isCapturing = false
        state.shortcutCapture = .waiting
        state.activeScreen = .ready
    }

    private func handleCapturedShortcut(_ binding: ShortcutBinding) {
        hotkey.isCapturing = false
        if let conflict = binding.systemConflictMessage {
            state.shortcutCapture = .conflict(binding, conflict)
        } else {
            state.shortcutCapture = .confirm(binding)
        }
    }

    // MARK: - Launch at Login

    func toggleLaunchAtLogin() {
        let next = !state.launchAtLogin
        let plistURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/me.maxshirko.untype.plist")
        let execPath = Bundle.main.executablePath ?? "/Applications/Untype.app/Contents/MacOS/Untype"
        if next {
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>me.maxshirko.untype</string>
                <key>ProgramArguments</key>
                <array>
                    <string>\(execPath)</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
                <key>KeepAlive</key>
                <false/>
            </dict>
            </plist>
            """
            try? FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? plist.write(to: plistURL, atomically: true, encoding: .utf8)
            state.launchAtLogin = true
        } else {
            try? FileManager.default.removeItem(at: plistURL)
            state.launchAtLogin = false
        }
    }

    // MARK: - Dictation Control

    func toggleFromMenu() {
        if state.phase.isRecording { finishRecordingAndTranscribe() }
        else if !state.phase.isBusy { startRecording(lockedToggle: true) }
    }

    func cancelRecording() {
        guard state.phase.isRecording else { return }
        activeSessionID = UUID()
        isChunkLoopRunning = false
        chunkLoopTask?.cancel()
        chunkLoopTask = nil
        accumulatedChunks = []
        accumulatedSttMs = 0
        endPreventSleep()
        recorder.stopAndDiscard()
        state.recordingStartedAt = nil
        state.resetLevels()
        setPhase(.idle)
        hud.hide()
    }

    // MARK: - Hotkey State Machine

    private func handleShortcutDown() {
        if state.phase.isBusy { return }
        if state.phase.isRecording {
            finishRecordingAndTranscribe()
            return
        }
        shortcutDownAt = Date()
        let isToggle = (state.hotkeyMode == .toggle)
        startRecording(lockedToggle: isToggle)
    }

    private func handleShortcutUp() {
        guard case .recording(let isLockedToggle) = state.phase else { return }
        if isLockedToggle { return }

        let held = Date().timeIntervalSince(shortcutDownAt ?? Date())
        if state.hotkeyMode == .smart && held < 0.35 {
            setPhase(.recording(isLockedToggle: true))
            return
        }
        finishRecordingAndTranscribe()
    }

    private func startRecording(lockedToggle: Bool) {
        if !state.hasMicrophone {
            requestMicrophone()
            return
        }
        if !state.engineReady {
            showTransientError("Engine loading...")
            return
        }

        hideHUDTask?.cancel()
        isChunkLoopRunning = false
        chunkLoopTask?.cancel()
        activeSessionID = UUID()
        accumulatedChunks = []
        accumulatedSttMs = 0

        do {
            try recorder.startRecording(deviceUID: state.selectedMicUID)
            beginPreventSleep()
            state.recordingStartedAt = Date()
            setPhase(.recording(isLockedToggle: lockedToggle))
            hud.show()
            startBackgroundChunkLoop(sessionID: activeSessionID)
        } catch {
            endPreventSleep()
            showTransientError("Microphone error")
        }
    }

    private func startBackgroundChunkLoop(sessionID: UUID) {
        isChunkLoopRunning = true
        let dictionary = state.dictionary
        let language = state.language

        chunkLoopTask = Task { [weak self] in
            while let self = self, self.isChunkLoopRunning, !Task.isCancelled, self.activeSessionID == sessionID {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard self.isChunkLoopRunning, !Task.isCancelled, self.activeSessionID == sessionID else { break }

                if let chunkSamples = self.recorder.popReadyChunkSamples() {
                    do {
                        let resp = try await self.asr.transcribe(
                            samples: chunkSamples,
                            language: language,
                            dictionary: dictionary
                        )
                        guard self.activeSessionID == sessionID else { break }
                        let text = resp.text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !text.isEmpty {
                            self.accumulatedChunks.append(text)
                            self.accumulatedSttMs += resp.sttMs
                        }
                    } catch {
                        NSLog("[Untype] Background chunk failed: %@", error.localizedDescription)
                    }
                }
            }
        }
    }

    private func finishRecordingAndTranscribe() {
        let sessionID = activeSessionID
        isChunkLoopRunning = false
        let activeChunkTask = chunkLoopTask
        chunkLoopTask = nil
        endPreventSleep()

        let tailSamples = recorder.stopAndExportTailSamples()
        state.recordingStartedAt = nil
        state.resetLevels()

        if tailSamples == nil && accumulatedChunks.isEmpty && activeChunkTask == nil {
            setPhase(.idle)
            hud.hide()
            return
        }

        setPhase(.transcribing)
        hud.show()

        let dictionary = state.dictionary
        let language = state.language

        Task {
            if let t = activeChunkTask {
                await t.value
            }
            guard self.activeSessionID == sessionID else { return }

            var tailText = ""
            var tailMs = 0
            if let samples = tailSamples {
                do {
                    let resp = try await asr.transcribe(
                        samples: samples,
                        language: language,
                        dictionary: dictionary
                    )
                    tailText = resp.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    tailMs = resp.sttMs
                } catch {
                    NSLog("[Untype] Tail transcription failed: %@", error.localizedDescription)
                }
            }
            guard self.activeSessionID == sessionID else { return }

            var parts = accumulatedChunks
            if !tailText.isEmpty { parts.append(tailText) }
            let totalMs = tailMs > 0 ? tailMs : accumulatedSttMs
            accumulatedChunks = []
            accumulatedSttMs = 0

            let finalText = parts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if finalText.isEmpty {
                setPhase(.idle)
                hud.hide()
                return
            }

            PasteManager.paste(finalText)

            let entry = DictationEntry(text: finalText, sttMs: totalMs, model: "TinyASR")
            state.addHistory(entry)
            setPhase(.done(totalMs: totalMs))

            hideHUDTask?.cancel()
            hideHUDTask = Task {
                try? await Task.sleep(nanoseconds: 550_000_000)
                guard !Task.isCancelled else { return }
                if case .done = state.phase {
                    setPhase(.idle)
                    hud.hide()
                }
            }
        }
    }

    private func showTransientError(_ msg: String) {
        setPhase(.error(msg))
        hud.show()
        hideHUDTask?.cancel()
        hideHUDTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            setPhase(.idle)
            hud.hide()
        }
    }

    private func startPermissionPolling() {
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            Task { @MainActor in
                self.refreshPermissions(promptAccessibility: false)
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = DictationController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        controller.bootstrap()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }
}

struct MenuBarTrayIcon: View {
    @ObservedObject var trayState: TrayIconState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let img = TrayIconRenderer.image(for: trayState.kind, isDarkMenuBar: colorScheme == .dark)
        Image(nsImage: img)
    }
}

@main
struct UntypeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        MenuBarExtra {
            delegate.controller.makeMenuBarView()
        } label: {
            MenuBarTrayIcon(trayState: delegate.controller.trayState)
        }
        .menuBarExtraStyle(.window)
    }
}
