import AppKit
import Carbon
import Foundation

struct ShortcutKeyCap: Identifiable, Equatable {
    let id: String
    let symbol: String
    let label: String
    let compactLabel: String
    let isWide: Bool
}

struct ShortcutBinding: Codable, Equatable {
    var keyCode: Int
    var shift: Bool
    var control: Bool
    var option: Bool
    var command: Bool
    var isModifierOnly: Bool

    static let defaultShiftTab = ShortcutBinding(
        keyCode: Int(kVK_Tab),
        shift: true,
        control: false,
        option: false,
        command: false,
        isModifierOnly: false
    )

    static let rightOption = ShortcutBinding(
        keyCode: Int(kVK_RightOption),
        shift: false,
        control: false,
        option: true,
        command: false,
        isModifierOnly: true
    )

    var displayName: String {
        keyCaps.map { $0.label.capitalized }.joined(separator: " + ")
    }

    var keyCaps: [ShortcutKeyCap] {
        if isModifierOnly {
            switch keyCode {
            case Int(kVK_RightOption):
                return [ShortcutKeyCap(id: "ropt", symbol: "⌥", label: "right option", compactLabel: "R⌥", isWide: true)]
            case Int(kVK_Option):
                return [ShortcutKeyCap(id: "lopt", symbol: "⌥", label: "left option", compactLabel: "L⌥", isWide: true)]
            case Int(kVK_RightCommand):
                return [ShortcutKeyCap(id: "rcmd", symbol: "⌘", label: "right command", compactLabel: "R⌘", isWide: true)]
            case Int(kVK_Command):
                return [ShortcutKeyCap(id: "lcmd", symbol: "⌘", label: "left command", compactLabel: "L⌘", isWide: true)]
            case Int(kVK_RightShift):
                return [ShortcutKeyCap(id: "rshift", symbol: "⇧", label: "right shift", compactLabel: "R⇧", isWide: true)]
            case Int(kVK_Shift):
                return [ShortcutKeyCap(id: "lshift", symbol: "⇧", label: "left shift", compactLabel: "L⇧", isWide: true)]
            case Int(kVK_RightControl), Int(kVK_Control):
                return [ShortcutKeyCap(id: "ctrl", symbol: "⌃", label: "control", compactLabel: "⌃", isWide: true)]
            default:
                return [ShortcutKeyCap(id: "mod", symbol: "⌥", label: "option", compactLabel: "⌥", isWide: true)]
            }
        }

        var caps: [ShortcutKeyCap] = []
        if control { caps.append(ShortcutKeyCap(id: "ctrl", symbol: "⌃", label: "control", compactLabel: "⌃", isWide: false)) }
        if option { caps.append(ShortcutKeyCap(id: "opt", symbol: "⌥", label: "option", compactLabel: "⌥", isWide: false)) }
        if shift { caps.append(ShortcutKeyCap(id: "shift", symbol: "⇧", label: "shift", compactLabel: "⇧", isWide: false)) }
        if command { caps.append(ShortcutKeyCap(id: "cmd", symbol: "⌘", label: "command", compactLabel: "⌘", isWide: false)) }

        let (sym, name, compact) = Self.keyInfo(for: keyCode)
        caps.append(ShortcutKeyCap(id: "key-\(keyCode)", symbol: sym, label: name, compactLabel: compact, isWide: caps.isEmpty))
        return caps
    }

    var systemConflictMessage: String? {
        if !isModifierOnly && command && !control && !option && !shift {
            switch keyCode {
            case Int(kVK_Space): return "macOS uses ⌘ Space for Spotlight.\nChoose another shortcut."
            case Int(kVK_Tab): return "macOS uses ⌘ Tab for App Switcher.\nChoose another shortcut."
            case Int(kVK_ANSI_Q): return "macOS uses ⌘ Q to quit apps.\nChoose another shortcut."
            case Int(kVK_ANSI_W): return "macOS uses ⌘ W to close windows.\nChoose another shortcut."
            case Int(kVK_ANSI_H): return "macOS uses ⌘ H to hide apps.\nChoose another shortcut."
            case Int(kVK_ANSI_C): return "macOS uses ⌘ C for Copy.\nChoose another shortcut."
            case Int(kVK_ANSI_V): return "macOS uses ⌘ V for Paste.\nChoose another shortcut."
            case Int(kVK_ANSI_X): return "macOS uses ⌘ X for Cut.\nChoose another shortcut."
            case Int(kVK_ANSI_Z): return "macOS uses ⌘ Z for Undo.\nChoose another shortcut."
            case Int(kVK_ANSI_A): return "macOS uses ⌘ A for Select All.\nChoose another shortcut."
            default: break
            }
        }
        return nil
    }

    static func keyInfo(for keyCode: Int) -> (symbol: String, label: String, compact: String) {
        switch keyCode {
        case Int(kVK_Tab): return ("⇥", "tab", "Tab")
        case Int(kVK_Space): return ("␣", "space", "Space")
        case Int(kVK_Return): return ("↩", "return", "↩")
        case Int(kVK_Delete): return ("⌫", "delete", "⌫")
        case Int(kVK_Escape): return ("⎋", "esc", "Esc")
        case Int(kVK_ANSI_A): return ("A", "a", "A")
        case Int(kVK_ANSI_B): return ("B", "b", "B")
        case Int(kVK_ANSI_C): return ("C", "c", "C")
        case Int(kVK_ANSI_D): return ("D", "d", "D")
        case Int(kVK_ANSI_E): return ("E", "e", "E")
        case Int(kVK_ANSI_F): return ("F", "f", "F")
        case Int(kVK_ANSI_G): return ("G", "g", "G")
        case Int(kVK_ANSI_H): return ("H", "h", "H")
        case Int(kVK_ANSI_I): return ("I", "i", "I")
        case Int(kVK_ANSI_J): return ("J", "j", "J")
        case Int(kVK_ANSI_K): return ("K", "k", "K")
        case Int(kVK_ANSI_L): return ("L", "l", "L")
        case Int(kVK_ANSI_M): return ("M", "m", "M")
        case Int(kVK_ANSI_N): return ("N", "n", "N")
        case Int(kVK_ANSI_O): return ("O", "o", "O")
        case Int(kVK_ANSI_P): return ("P", "p", "P")
        case Int(kVK_ANSI_Q): return ("Q", "q", "Q")
        case Int(kVK_ANSI_R): return ("R", "r", "R")
        case Int(kVK_ANSI_S): return ("S", "s", "S")
        case Int(kVK_ANSI_T): return ("T", "t", "T")
        case Int(kVK_ANSI_U): return ("U", "u", "U")
        case Int(kVK_ANSI_V): return ("V", "v", "V")
        case Int(kVK_ANSI_W): return ("W", "w", "W")
        case Int(kVK_ANSI_X): return ("X", "x", "X")
        case Int(kVK_ANSI_Y): return ("Y", "y", "Y")
        case Int(kVK_ANSI_Z): return ("Z", "z", "Z")
        case Int(kVK_F1): return ("F1", "f1", "F1")
        case Int(kVK_F2): return ("F2", "f2", "F2")
        case Int(kVK_F3): return ("F3", "f3", "F3")
        case Int(kVK_F4): return ("F4", "f4", "F4")
        case Int(kVK_F5): return ("F5", "f5", "F5")
        case Int(kVK_F6): return ("F6", "f6", "F6")
        case Int(kVK_F7): return ("F7", "f7", "F7")
        case Int(kVK_F8): return ("F8", "f8", "F8")
        case Int(kVK_F9): return ("F9", "f9", "F9")
        case Int(kVK_F10): return ("F10", "f10", "F10")
        case Int(kVK_F11): return ("F11", "f11", "F11")
        case Int(kVK_F12): return ("F12", "f12", "F12")
        case Int(kVK_ANSI_Grave): return ("`", "grave", "`")
        case Int(kVK_ANSI_Backslash): return ("\\", "backslash", "\\")
        default: return ("•", "key \(keyCode)", "#\(keyCode)")
        }
    }
}

final class HotkeyMonitor {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isShortcutHeld: Bool = false
    private var pendingCaptureModifierCode: Int?

    var binding: ShortcutBinding = .rightOption
    var isCapturing: Bool = false {
        didSet {
            captureTimeoutWork?.cancel()
            captureTimeoutWork = nil
            if isCapturing {
                let work = DispatchWorkItem { [weak self] in
                    guard let self = self, self.isCapturing else { return }
                    self.isCapturing = false
                    self.onCancelCapture?()
                }
                captureTimeoutWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 30.0, execute: work)
            }
        }
    }
    private var captureTimeoutWork: DispatchWorkItem?
    var isRecordingProvider: (() -> Bool)?
    var onShortcutDown: (() -> Void)?
    var onShortcutUp: (() -> Void)?
    var onCancelRecording: (() -> Void)?
    var onCapturedShortcut: ((ShortcutBinding) -> Void)?
    var onCancelCapture: (() -> Void)?

    static func hasAccessibilityPermission(prompt: Bool = false) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    @discardableResult
    func start() -> Bool {
        stop()

        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon = refcon else {
                    return Unmanaged.passUnretained(event)
                }
                let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
                return monitor.handleEvent(type: type, event: event)
            },
            userInfo: refcon
        ) else {
            return false
        }

        self.eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isShortcutHeld = false
        pendingCaptureModifierCode = nil
    }

    private func isModifierKeyCode(_ code: Int) -> Bool {
        switch code {
        case Int(kVK_Shift), Int(kVK_RightShift),
             Int(kVK_Option), Int(kVK_RightOption),
             Int(kVK_Command), Int(kVK_RightCommand),
             Int(kVK_Control), Int(kVK_RightControl):
            return true
        default:
            return false
        }
    }

    private func modifierFlagActive(for keyCode: Int, flags: CGEventFlags) -> Bool {
        switch keyCode {
        case Int(kVK_Shift), Int(kVK_RightShift): return flags.contains(.maskShift)
        case Int(kVK_Option), Int(kVK_RightOption): return flags.contains(.maskAlternate)
        case Int(kVK_Command), Int(kVK_RightCommand): return flags.contains(.maskCommand)
        case Int(kVK_Control), Int(kVK_RightControl): return flags.contains(.maskControl)
        default: return false
        }
    }

    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        let isAutoRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0

        // Capture mode for Settings -> Shortcut
        if isCapturing {
            if type == .flagsChanged && isModifierKeyCode(keyCode) {
                if modifierFlagActive(for: keyCode, flags: flags) {
                    pendingCaptureModifierCode = keyCode
                } else if pendingCaptureModifierCode == keyCode {
                    pendingCaptureModifierCode = nil
                    let captured = ShortcutBinding(
                        keyCode: keyCode,
                        shift: keyCode == Int(kVK_Shift) || keyCode == Int(kVK_RightShift),
                        control: keyCode == Int(kVK_Control) || keyCode == Int(kVK_RightControl),
                        option: keyCode == Int(kVK_Option) || keyCode == Int(kVK_RightOption),
                        command: keyCode == Int(kVK_Command) || keyCode == Int(kVK_RightCommand),
                        isModifierOnly: true
                    )
                    DispatchQueue.main.async { [weak self] in
                        self?.onCapturedShortcut?(captured)
                    }
                }
                return nil
            }

            if type == .keyDown {
                pendingCaptureModifierCode = nil
                if keyCode == Int(kVK_Escape) {
                    isCapturing = false
                    DispatchQueue.main.async { [weak self] in
                        self?.onCancelCapture?()
                    }
                    return nil
                }
                let hasShift = flags.contains(.maskShift)
                let hasCtrl = flags.contains(.maskControl)
                let hasOpt = flags.contains(.maskAlternate)
                let hasCmd = flags.contains(.maskCommand)
                let isFnKey = (keyCode >= Int(kVK_F1) && keyCode <= Int(kVK_F12))
                guard hasShift || hasCtrl || hasOpt || hasCmd || isFnKey else {
                    return nil
                }
                let captured = ShortcutBinding(
                    keyCode: keyCode,
                    shift: hasShift,
                    control: hasCtrl,
                    option: hasOpt,
                    command: hasCmd,
                    isModifierOnly: false
                )
                DispatchQueue.main.async { [weak self] in
                    self?.onCapturedShortcut?(captured)
                }
                return nil
            }
            return nil
        }

        // Escape cancels active recording
        if type == .keyDown && keyCode == Int(kVK_Escape) && (isRecordingProvider?() == true) {
            isShortcutHeld = false
            DispatchQueue.main.async { [weak self] in
                self?.onCancelRecording?()
            }
            return nil
        }

        // Modifier-only shortcut (e.g. Right Option)
        if binding.isModifierOnly {
            if type == .flagsChanged && keyCode == binding.keyCode {
                let active = modifierFlagActive(for: keyCode, flags: flags)
                if active && !isShortcutHeld {
                    isShortcutHeld = true
                    DispatchQueue.main.async { [weak self] in
                        self?.onShortcutDown?()
                    }
                } else if !active && isShortcutHeld {
                    isShortcutHeld = false
                    DispatchQueue.main.async { [weak self] in
                        self?.onShortcutUp?()
                    }
                }
            }
            return Unmanaged.passUnretained(event)
        }

        // Key + Modifiers shortcut (e.g. Shift + Tab)
        let matchesMods =
            flags.contains(.maskShift) == binding.shift &&
            flags.contains(.maskControl) == binding.control &&
            flags.contains(.maskAlternate) == binding.option &&
            flags.contains(.maskCommand) == binding.command

        if type == .keyDown && keyCode == binding.keyCode && matchesMods {
            if isAutoRepeat { return nil }
            if !isShortcutHeld {
                isShortcutHeld = true
                DispatchQueue.main.async { [weak self] in
                    self?.onShortcutDown?()
                }
            }
            return nil
        }

        if type == .keyUp && keyCode == binding.keyCode && isShortcutHeld {
            isShortcutHeld = false
            DispatchQueue.main.async { [weak self] in
                self?.onShortcutUp?()
            }
            return nil
        }

        if type == .flagsChanged && isShortcutHeld && !matchesMods {
            isShortcutHeld = false
            DispatchQueue.main.async { [weak self] in
                self?.onShortcutUp?()
            }
            return Unmanaged.passUnretained(event)
        }

        return Unmanaged.passUnretained(event)
    }
}
