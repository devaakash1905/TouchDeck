import Foundation
import AppKit
import CoreGraphics
import ApplicationServices

// MARK: - Modifier Monitor & Smart Cursor Freeze

public final class ModifierMonitor {
    public var triggerModifier: TriggerModifier = .command
    public var activationDelayMs: Double = 180
    public var freezeCursorWhenActive: Bool = true
    public var isDeckEngaged: () -> Bool = { false }
    public var hasActiveFinger: () -> Bool = { false }
    public var onTriggerChanged: ((Bool) -> Void)?

    public private(set) var isModifierDown: Bool = false
    public private(set) var isActivated: Bool = false
    public private(set) var isEventTapActive: Bool = false

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var delayWorkItem: DispatchWorkItem?
    private var suppressedByShortcut: Bool = false

    // Specific device-dependent modifier masks (NX_DEVICE*KEYMASK)
    private let rightCommandMask: UInt64 = 0x00000010
    private let rightOptionMask: UInt64 = 0x00000040

    public static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    public static func promptForAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    public static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    public func start() {
        stop()
        setupEventTap()
        setupFallbackMonitors()
    }

    public func stop() {
        delayWorkItem?.cancel()
        delayWorkItem = nil

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            eventTap = nil
            runLoopSource = nil
        }
        isEventTapActive = false

        if let m = globalFlagsMonitor { NSEvent.removeMonitor(m); globalFlagsMonitor = nil }
        if let m = localFlagsMonitor { NSEvent.removeMonitor(m); localFlagsMonitor = nil }
        if let m = globalKeyMonitor { NSEvent.removeMonitor(m); globalKeyMonitor = nil }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m); localKeyMonitor = nil }

        setModifierDown(false)
    }

    public func retryEventTapIfNeeded() {
        if eventTap == nil && Self.isAccessibilityGranted {
            setupEventTap()
        }
    }

    /// Forces immediate activation when a finger touches the trackpad while the trigger key is already held.
    public func notifyTouchDuringModifier() {
        guard isModifierDown, !suppressedByShortcut, !isActivated else { return }
        delayWorkItem?.cancel()
        delayWorkItem = nil
        isActivated = true
        onTriggerChanged?(true)
    }

    private func setupEventTap() {
        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.mouseMoved.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue) |
            (1 << CGEventType.rightMouseDragged.rawValue) |
            (1 << CGEventType.otherMouseDragged.rawValue) |
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.leftMouseUp.rawValue) |
            (1 << CGEventType.rightMouseDown.rawValue) |
            (1 << CGEventType.rightMouseUp.rawValue) |
            (1 << CGEventType.scrollWheel.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<ModifierMonitor>.fromOpaque(refcon).takeUnretainedValue()
                return monitor.handleCGEvent(type: type, event: event)
            },
            userInfo: refcon
        ) else {
            isEventTapActive = false
            return
        }

        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        isEventTapActive = true
    }

    private func setupFallbackMonitors() {
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self, !self.isEventTapActive else { return }
            self.evaluateFlags(UInt64(event.modifierFlags.rawValue))
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self, !self.isEventTapActive else { return event }
            self.evaluateFlags(UInt64(event.modifierFlags.rawValue))
            return event
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] _ in
            guard let self, !self.isEventTapActive else { return }
            self.cancelForShortcut()
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, !self.isEventTapActive else { return event }
            self.cancelForShortcut()
            return event
        }
    }

    private func handleCGEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .flagsChanged {
            evaluateFlags(event.flags.rawValue)
            return Unmanaged.passUnretained(event)
        }

        if type == .keyDown {
            // If user presses a real key while holding Command/Option/etc., cancel TouchDeck so shortcuts work naturally
            if isModifierDown {
                cancelForShortcut()
            }
            return Unmanaged.passUnretained(event)
        }

        // Freeze cursor / clicks / scrolls while TouchDeck mode is active
        if freezeCursorWhenActive && isDeckEngaged() && (isActivated || hasActiveFinger()) {
            switch type {
            case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
                 .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .scrollWheel:
                return nil
            default:
                break
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func evaluateFlags(_ raw: UInt64) {
        let flags = NSEvent.ModifierFlags(rawValue: UInt(raw))
        let down: Bool
        switch triggerModifier {
        case .command:
            down = flags.contains(.command) && !flags.contains(.option) && !flags.contains(.control)
        case .rightCommand:
            down = (raw & rightCommandMask) != 0
        case .option:
            down = flags.contains(.option) && !flags.contains(.command) && !flags.contains(.control)
        case .rightOption:
            down = (raw & rightOptionMask) != 0
        case .control:
            down = flags.contains(.control) && !flags.contains(.command) && !flags.contains(.option)
        case .fn:
            down = flags.contains(.function)
        }
        setModifierDown(down)
    }

    private func setModifierDown(_ down: Bool) {
        guard down != isModifierDown else { return }
        isModifierDown = down

        if down {
            suppressedByShortcut = false
            delayWorkItem?.cancel()
            let delaySec = max(0.0, activationDelayMs / 1000.0)
            if delaySec == 0 {
                isActivated = true
                onTriggerChanged?(true)
            } else {
                let item = DispatchWorkItem { [weak self] in
                    guard let self, self.isModifierDown, !self.suppressedByShortcut else { return }
                    self.isActivated = true
                    self.onTriggerChanged?(true)
                }
                delayWorkItem = item
                DispatchQueue.main.asyncAfter(deadline: .now() + delaySec, execute: item)
            }
        } else {
            delayWorkItem?.cancel()
            delayWorkItem = nil
            suppressedByShortcut = false
            if isActivated {
                isActivated = false
                onTriggerChanged?(false)
            }
        }
    }

    private func cancelForShortcut() {
        guard isModifierDown else { return }
        suppressedByShortcut = true
        delayWorkItem?.cancel()
        delayWorkItem = nil
        if isActivated {
            isActivated = false
            onTriggerChanged?(false)
        }
    }
}
