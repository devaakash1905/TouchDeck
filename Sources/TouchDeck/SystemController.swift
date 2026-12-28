import Foundation
import AppKit
import CoreGraphics
import CoreAudio
import AudioToolbox
import Carbon
import Darwin

// MARK: - System Controller (Brightness, Volume, Mute, Media Keys, Actions)

public final class SystemController {
    private typealias DSGetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias DSSetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private var dsGetBrightness: DSGetBrightnessFn?
    private var dsSetBrightness: DSSetBrightnessFn?

    public init() {
        if let ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY) {
            if let g = dlsym(ds, "DisplayServicesGetBrightness") {
                dsGetBrightness = unsafeBitCast(g, to: DSGetBrightnessFn.self)
            }
            if let s = dlsym(ds, "DisplayServicesSetBrightness") {
                dsSetBrightness = unsafeBitCast(s, to: DSSetBrightnessFn.self)
            }
        }
    }

    // MARK: - Brightness

    public func getBrightness() -> Float {
        if let dsGetBrightness {
            var val: Float = 0.7
            if dsGetBrightness(CGMainDisplayID(), &val) == 0, val >= 0, val <= 1 {
                return val
            }
        }
        return 0.7
    }

    @discardableResult
    public func setBrightness(_ value: Float) -> Bool {
        let clamped = max(0.0, min(1.0, value))
        if let dsSetBrightness {
            if dsSetBrightness(CGMainDisplayID(), clamped) == 0 {
                return true
            }
        }
        return false
    }

    // MARK: - Audio Volume & Mute (CoreAudio)

    private func defaultOutputDevice() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let err = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &addr, 0, nil, &size, &deviceID
        )
        guard err == noErr, deviceID != 0 else { return nil }
        return deviceID
    }

    public func getVolume() -> Float {
        guard let dev = defaultOutputDevice() else { return 0.5 }
        var vol: Float32 = 0.5
        var size = UInt32(MemoryLayout<Float32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &vol) == noErr {
            return max(0, min(1, vol))
        }
        // Fallback channel 1
        var chAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 1
        )
        if AudioObjectGetPropertyData(dev, &chAddr, 0, nil, &size, &vol) == noErr {
            return max(0, min(1, vol))
        }
        return 0.5
    }

    @discardableResult
    public func setVolume(_ value: Float) -> Bool {
        guard let dev = defaultOutputDevice() else { return false }
        var vol = Float32(max(0.0, min(1.0, value)))
        let size = UInt32(MemoryLayout<Float32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(dev, &addr) {
            if AudioObjectSetPropertyData(dev, &addr, 0, nil, size, &vol) == noErr {
                if vol > 0.01 { setMuted(false) }
                return true
            }
        }
        // Fallback channels 1 & 2
        var ok = false
        for ch: UInt32 in [1, 2] {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: ch
            )
            if AudioObjectSetPropertyData(dev, &chAddr, 0, nil, size, &vol) == noErr {
                ok = true
            }
        }
        return ok
    }

    public func isMuted() -> Bool {
        guard let dev = defaultOutputDevice() else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &muted) == noErr {
            return muted != 0
        }
        return false
    }

    public func setMuted(_ mute: Bool) {
        guard let dev = defaultOutputDevice() else { return }
        var muted: UInt32 = mute ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectSetPropertyData(dev, &addr, 0, nil, size, &muted)
    }

    @discardableResult
    public func toggleMute() -> Bool {
        let next = !isMuted()
        setMuted(next)
        return next
    }

    // MARK: - Scroll Injection

    public func postScroll(deltaY: Int32) {
        guard let event = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 1,
            wheel1: deltaY,
            wheel2: 0,
            wheel3: 0
        ) else { return }
        event.post(tap: .cghidEventTap)
    }

    // MARK: - Media Keys (NX_KEYTYPE)

    public func sendMediaKey(_ keyType: Int32) {
        func send(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0x0a00 : 0x0b00)
            let data1 = Int((keyType << 16) | (down ? 0x0a00 : 0x0b00))
            guard let nsEvent = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ) else { return }
            nsEvent.cgEvent?.post(tap: .cghidEventTap)
        }
        send(down: true)
        send(down: false)
    }

    // MARK: - Execute DeckAction

    public func execute(_ action: DeckAction) {
        switch action.kind {
        case .builtIn:
            executeBuiltIn(action.builtIn)
        case .openApp:
            openApplication(named: action.payload)
        case .openURL:
            openURL(action.payload)
        case .runShortcut:
            runShortcut(named: action.payload)
        case .typeText:
            typeText(action.payload)
        case .keystroke:
            sendKeystroke(combo: action.payload)
        case .shellCommand:
            runShell(action.payload)
        }
    }

    private func executeBuiltIn(_ action: BuiltInAction) {
        switch action {
        case .screenshotSelection:
            runProcess("/usr/sbin/screencapture", args: ["-i", "-c"])
        case .screenshotFull:
            let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let path = desktop.appendingPathComponent("TouchDeck_\(formatter.string(from: Date())).png").path
            runProcess("/usr/sbin/screencapture", args: [path])
        case .toggleMute:
            toggleMute()
        case .playPause:
            sendMediaKey(16) // NX_KEYTYPE_PLAY
        case .nextTrack:
            sendMediaKey(17) // NX_KEYTYPE_NEXT
        case .previousTrack:
            sendMediaKey(18) // NX_KEYTYPE_PREVIOUS
        case .missionControl:
            openApplication(named: "/System/Applications/Mission Control.app")
        case .showDesktop:
            postKey(keyCode: 103, flags: []) // F11 fallback
        case .appExpose:
            postKey(keyCode: 125, flags: .maskControl) // Ctrl + Down
        case .lockScreen:
            postKey(keyCode: 12, flags: [.maskControl, .maskCommand]) // Ctrl + Cmd + Q
        case .sleepDisplay:
            runProcess("/usr/bin/pmset", args: ["displaysleepnow"])
        case .toggleDarkMode:
            runProcess("/usr/bin/osascript", args: [
                "-e", "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"
            ])
        case .emojiPicker:
            postKey(keyCode: 49, flags: [.maskControl, .maskCommand]) // Ctrl + Cmd + Space
        case .copySelection:
            postKey(keyCode: 8, flags: .maskCommand)
        case .pasteClipboard:
            postKey(keyCode: 9, flags: .maskCommand)
        }
    }

    private func openApplication(named input: String) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if trimmed.hasPrefix("/") {
            NSWorkspace.shared.open(URL(fileURLWithPath: trimmed))
            return
        }
        // Try standard app folders first, then `open -a`
        let candidates = [
            "/System/Applications/\(trimmed).app",
            "/System/Applications/Utilities/\(trimmed).app",
            "/Applications/\(trimmed).app",
            NSHomeDirectory() + "/Applications/\(trimmed).app"
        ]
        for path in candidates where FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
            return
        }
        runProcess("/usr/bin/open", args: ["-a", trimmed])
    }

    private func openURL(_ raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !trimmed.contains("://") {
            trimmed = "https://" + trimmed
        }
        if let url = URL(string: trimmed) {
            NSWorkspace.shared.open(url)
        }
    }

    private func runShortcut(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        runProcess("/usr/bin/shortcuts", args: ["run", trimmed])
    }

    private func runShell(_ cmd: String) {
        let trimmed = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        runProcess("/bin/zsh", args: ["-lc", trimmed])
    }

    private func runProcess(_ executable: String, args: [String]) {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: executable)
            p.arguments = args
            p.standardOutput = Pipe()
            p.standardError = Pipe()
            try? p.run()
        }
    }

    public func postKey(keyCode: CGKeyCode, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) else {
            return
        }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func typeText(_ text: String) {
        guard !text.isEmpty else { return }
        // Use clipboard paste-free Unicode CGEvent synthesis for instant reliable typing
        let src = CGEventSource(stateID: .hidSystemState)
        DispatchQueue.global(qos: .userInitiated).async {
            for char in text {
                let utf16 = Array(String(char).utf16)
                if let down = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: true),
                   let up = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: false) {
                    down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
                    up.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
                    down.post(tap: .cghidEventTap)
                    up.post(tap: .cghidEventTap)
                    usleep(4000)
                }
            }
        }
    }

    public func sendKeystroke(combo: String) {
        let parts = combo.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        guard !parts.isEmpty else { return }
        var flags: CGEventFlags = []
        var keyCode: CGKeyCode?
        for part in parts {
            switch part {
            case "cmd", "command", "⌘": flags.insert(.maskCommand)
            case "shift", "⇧": flags.insert(.maskShift)
            case "opt", "option", "alt", "⌥": flags.insert(.maskAlternate)
            case "ctrl", "control", "⌃": flags.insert(.maskControl)
            default: keyCode = keyCodeMap[part]
            }
        }
        if let code = keyCode {
            postKey(keyCode: code, flags: flags)
        }
    }

    private let keyCodeMap: [String: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19,
        "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28,
        "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "enter": 36,
        "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45,
        "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50, "delete": 51, "esc": 53, "escape": 53,
        "left": 123, "right": 124, "down": 125, "up": 126
    ]
}
