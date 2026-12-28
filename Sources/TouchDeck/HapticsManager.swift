import Foundation
import AppKit

public enum HapticPattern {
    case modeEnter
    case modeExit
    case tick
    case zoneHover
    case confirm
    case doubleConfirm
    case subtleFail
}

@MainActor
public final class HapticsManager {
    private weak var engine: MultitouchEngine?
    private var lastTickTime: CFTimeInterval = 0

    public init(engine: MultitouchEngine) {
        self.engine = engine
    }

    public func play(_ pattern: HapticPattern, enabled: Bool) {
        guard enabled else { return }

        let now = CACurrentMediaTime()
        if pattern == .tick || pattern == .zoneHover {
            if now - lastTickTime < 0.028 { return }
            lastTickTime = now
        }

        switch pattern {
        case .modeEnter:
            if !(engine?.actuateHardware(id: 3, strength: 0.25) ?? false) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
        case .modeExit:
            if !(engine?.actuateHardware(id: 1, strength: 0.0) ?? false) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
        case .tick:
            if !(engine?.actuateHardware(id: 1, strength: 0.0) ?? false) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            }
        case .zoneHover:
            if !(engine?.actuateHardware(id: 15, strength: 0.0) ?? false) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
        case .confirm:
            if !(engine?.actuateHardware(id: 2, strength: 0.5) ?? false) {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            }
        case .doubleConfirm:
            if engine?.actuateHardware(id: 2, strength: 0.6) ?? false {
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 65_000_000)
                    _ = self?.engine?.actuateHardware(id: 6, strength: 0.7)
                }
            } else {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 65_000_000)
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                }
            }
        case .subtleFail:
            if !(engine?.actuateHardware(id: 1, strength: 0.0) ?? false) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            }
        }
    }
}
