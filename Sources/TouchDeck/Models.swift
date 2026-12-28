import Foundation
import CoreGraphics

// MARK: - Live Touch Contact

public struct TouchContact: Identifiable, Sendable {
    public let id: Int32
    /// Normalized position: x in [0, 1] left→right, y in [0, 1] bottom→top.
    public let position: CGPoint
    public let velocity: CGPoint
    public let zTotal: Float
    public let majorAxis: Float
    public let minorAxis: Float
    public let angle: Float
    public let timestamp: Double
}

public enum TouchZone: Equatable, Hashable, Sendable {
    case leftEdge
    case rightEdge
    case topBar(index: Int)
    case bottomStrip
    case centerCanvas
}

// MARK: - Trigger Modifier

public enum TriggerModifier: String, CaseIterable, Codable, Identifiable {
    case command
    case rightCommand
    case option
    case rightOption
    case control
    case fn

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .command: return "Command (⌘)"
        case .rightCommand: return "Right Command (⌘)"
        case .option: return "Option (⌥)"
        case .rightOption: return "Right Option (⌥)"
        case .control: return "Control (⌃)"
        case .fn: return "Fn / Globe"
        }
    }

    public var badgeSymbol: String {
        switch self {
        case .command, .rightCommand: return "⌘"
        case .option, .rightOption: return "⌥"
        case .control: return "⌃"
        case .fn: return "fn"
        }
    }

    public var shortLabel: String {
        switch self {
        case .command: return "⌘"
        case .rightCommand: return "R⌘"
        case .option: return "⌥"
        case .rightOption: return "R⌥"
        case .control: return "⌃"
        case .fn: return "fn"
        }
    }
}

// MARK: - Edge Sliders & Bottom Strip

public enum EdgeSliderMode: String, CaseIterable, Codable, Identifiable {
    case brightness
    case volume
    case scroll
    case disabled

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .brightness: return "Display Brightness"
        case .volume: return "System Volume"
        case .scroll: return "Smooth Scroll"
        case .disabled: return "Disabled"
        }
    }

    public var symbol: String {
        switch self {
        case .brightness: return "sun.max.fill"
        case .volume: return "speaker.wave.2.fill"
        case .scroll: return "arrow.up.and.down"
        case .disabled: return "slash.circle"
        }
    }
}

public enum BottomStripMode: String, CaseIterable, Codable, Identifiable {
    case mediaTransport
    case tabSwitch
    case spaceSwitch
    case disabled

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .mediaTransport: return "Media Skip (Prev / Play / Next)"
        case .tabSwitch: return "Switch Tabs (⌃⇧⇥ / ⌃⇥)"
        case .spaceSwitch: return "Switch Spaces (⌃← / ⌃→)"
        case .disabled: return "Disabled"
        }
    }

    public var hint: String {
        switch self {
        case .mediaTransport: return "⏮   ⏯   ⏭"
        case .tabSwitch: return "← Prev Tab   •   Next Tab →"
        case .spaceSwitch: return "← Left Space   •   Right Space →"
        case .disabled: return ""
        }
    }
}

// MARK: - Actions

public enum BuiltInAction: String, CaseIterable, Codable, Identifiable {
    case screenshotSelection
    case screenshotFull
    case toggleMute
    case playPause
    case nextTrack
    case previousTrack
    case missionControl
    case showDesktop
    case appExpose
    case lockScreen
    case sleepDisplay
    case toggleDarkMode
    case emojiPicker
    case copySelection
    case pasteClipboard

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .screenshotSelection: return "Capture Area"
        case .screenshotFull: return "Capture Screen"
        case .toggleMute: return "Mute Audio"
        case .playPause: return "Play / Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .missionControl: return "Mission Control"
        case .showDesktop: return "Show Desktop"
        case .appExpose: return "App Exposé"
        case .lockScreen: return "Lock Screen"
        case .sleepDisplay: return "Sleep Display"
        case .toggleDarkMode: return "Dark Mode"
        case .emojiPicker: return "Emoji Picker"
        case .copySelection: return "Copy (⌘C)"
        case .pasteClipboard: return "Paste (⌘V)"
        }
    }

    public var defaultSymbol: String {
        switch self {
        case .screenshotSelection: return "camera.viewfinder"
        case .screenshotFull: return "camera.fill"
        case .toggleMute: return "speaker.slash.fill"
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.fill"
        case .previousTrack: return "backward.fill"
        case .missionControl: return "rectangle.3.group.fill"
        case .showDesktop: return "macwindow"
        case .appExpose: return "rectangle.grid.2x2.fill"
        case .lockScreen: return "lock.fill"
        case .sleepDisplay: return "moon.fill"
        case .toggleDarkMode: return "circle.lefthalf.filled"
        case .emojiPicker: return "face.smiling"
        case .copySelection: return "doc.on.doc"
        case .pasteClipboard: return "doc.on.clipboard"
        }
    }
}

public enum DeckActionKind: String, CaseIterable, Codable, Identifiable {
    case builtIn
    case openApp
    case openURL
    case runShortcut
    case typeText
    case keystroke
    case shellCommand

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .builtIn: return "System Action"
        case .openApp: return "Open App"
        case .openURL: return "Open URL"
        case .runShortcut: return "Apple Shortcut"
        case .typeText: return "Type Text"
        case .keystroke: return "Keystroke"
        case .shellCommand: return "Shell Command"
        }
    }
}

public struct DeckAction: Codable, Equatable, Hashable {
    public var kind: DeckActionKind
    public var builtIn: BuiltInAction
    /// App name/path, URL string, Shortcut name, text snippet, keystroke combo (e.g. "cmd+shift+n"), or shell command.
    public var payload: String

    public init(kind: DeckActionKind = .builtIn, builtIn: BuiltInAction = .playPause, payload: String = "") {
        self.kind = kind
        self.builtIn = builtIn
        self.payload = payload
    }

    public var summary: String {
        switch kind {
        case .builtIn:
            return builtIn.title
        case .openApp:
            return payload.isEmpty ? "Open App" : "Open \(URL(fileURLWithPath: payload).deletingPathExtension().lastPathComponent)"
        case .openURL:
            return payload.isEmpty ? "Open URL" : payload
        case .runShortcut:
            return payload.isEmpty ? "Run Shortcut" : "Shortcut: \(payload)"
        case .typeText:
            return payload.isEmpty ? "Type Text" : "Type \"\(payload.prefix(18))\""
        case .keystroke:
            return payload.isEmpty ? "Keystroke" : payload.uppercased()
        case .shellCommand:
            return payload.isEmpty ? "Shell Command" : "Shell: \(payload.prefix(20))"
        }
    }

    public static func builtIn(_ action: BuiltInAction) -> DeckAction {
        DeckAction(kind: .builtIn, builtIn: action, payload: "")
    }

    public static func openApp(_ name: String) -> DeckAction {
        DeckAction(kind: .openApp, builtIn: .playPause, payload: name)
    }

    public static func openURL(_ url: String) -> DeckAction {
        DeckAction(kind: .openURL, builtIn: .playPause, payload: url)
    }
}

// MARK: - Top Bar Button

public struct DeckButtonItem: Identifiable, Codable, Equatable {
    public var id: UUID
    public var label: String
    public var symbol: String
    public var action: DeckAction
    public var tintHex: String

    public init(id: UUID = UUID(), label: String, symbol: String, action: DeckAction, tintHex: String = "#5AC8FA") {
        self.id = id
        self.label = label
        self.symbol = symbol
        self.action = action
        self.tintHex = tintHex
    }
}

// MARK: - Gesture Template

public struct CodablePoint: Codable, Equatable {
    public var x: Double
    public var y: Double

    public init(_ pt: CGPoint) {
        self.x = Double(pt.x)
        self.y = Double(pt.y)
    }

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public var cgPoint: CGPoint {
        CGPoint(x: x, y: y)
    }
}

public struct GestureTemplate: Identifiable, Codable, Equatable {
    public var id: UUID
    public var name: String
    public var glyph: String
    public var isEnabled: Bool
    public var isBuiltIn: Bool
    public var points: [CodablePoint]
    public var action: DeckAction

    public init(
        id: UUID = UUID(),
        name: String,
        glyph: String,
        isEnabled: Bool = true,
        isBuiltIn: Bool = false,
        points: [CodablePoint],
        action: DeckAction
    ) {
        self.id = id
        self.name = name
        self.glyph = glyph
        self.isEnabled = isEnabled
        self.isBuiltIn = isBuiltIn
        self.points = points
        self.action = action
    }
}

// MARK: - HUD Feedback Toast

public struct HUDToast: Identifiable, Equatable {
    public let id = UUID()
    public let glyph: String
    public let title: String
    public let subtitle: String
    public let isSuccess: Bool
}

// MARK: - App Configuration

public struct TouchDeckConfig: Codable, Equatable {
    public var triggerModifier: TriggerModifier
    public var activationDelayMs: Double
    public var freezeCursorWhenActive: Bool
    public var hapticsEnabled: Bool
    public var showHUDWhenActive: Bool
    public var showSystemSliderOSD: Bool
    public var hudOpacity: Double
    public var hudScale: Double
    public var edgeWidthFraction: Double
    public var topBarHeightFraction: Double
    public var bottomStripHeightFraction: Double
    public var leftEdgeMode: EdgeSliderMode
    public var rightEdgeMode: EdgeSliderMode
    public var bottomStripMode: BottomStripMode
    public var invertSliders: Bool
    public var sliderSensitivity: Double
    public var gestureConfidenceThreshold: Double
    public var topButtons: [DeckButtonItem]
    public var gestures: [GestureTemplate]

    public init(
        triggerModifier: TriggerModifier,
        activationDelayMs: Double,
        freezeCursorWhenActive: Bool,
        hapticsEnabled: Bool,
        showHUDWhenActive: Bool,
        showSystemSliderOSD: Bool = true,
        hudOpacity: Double,
        hudScale: Double,
        edgeWidthFraction: Double,
        topBarHeightFraction: Double,
        bottomStripHeightFraction: Double,
        leftEdgeMode: EdgeSliderMode,
        rightEdgeMode: EdgeSliderMode,
        bottomStripMode: BottomStripMode,
        invertSliders: Bool,
        sliderSensitivity: Double,
        gestureConfidenceThreshold: Double,
        topButtons: [DeckButtonItem],
        gestures: [GestureTemplate]
    ) {
        self.triggerModifier = triggerModifier
        self.activationDelayMs = activationDelayMs
        self.freezeCursorWhenActive = freezeCursorWhenActive
        self.hapticsEnabled = hapticsEnabled
        self.showHUDWhenActive = showHUDWhenActive
        self.showSystemSliderOSD = showSystemSliderOSD
        self.hudOpacity = hudOpacity
        self.hudScale = hudScale
        self.edgeWidthFraction = edgeWidthFraction
        self.topBarHeightFraction = topBarHeightFraction
        self.bottomStripHeightFraction = bottomStripHeightFraction
        self.leftEdgeMode = leftEdgeMode
        self.rightEdgeMode = rightEdgeMode
        self.bottomStripMode = bottomStripMode
        self.invertSliders = invertSliders
        self.sliderSensitivity = sliderSensitivity
        self.gestureConfidenceThreshold = gestureConfidenceThreshold
        self.topButtons = topButtons
        self.gestures = gestures
    }

    public init(from decoder: Decoder) throws {
        let defaults = TouchDeckConfig.makeDefault()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.triggerModifier = try c.decodeIfPresent(TriggerModifier.self, forKey: .triggerModifier) ?? defaults.triggerModifier
        self.activationDelayMs = try c.decodeIfPresent(Double.self, forKey: .activationDelayMs) ?? defaults.activationDelayMs
        self.freezeCursorWhenActive = try c.decodeIfPresent(Bool.self, forKey: .freezeCursorWhenActive) ?? defaults.freezeCursorWhenActive
        self.hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? defaults.hapticsEnabled
        self.showHUDWhenActive = try c.decodeIfPresent(Bool.self, forKey: .showHUDWhenActive) ?? defaults.showHUDWhenActive
        self.showSystemSliderOSD = try c.decodeIfPresent(Bool.self, forKey: .showSystemSliderOSD) ?? true
        self.hudOpacity = try c.decodeIfPresent(Double.self, forKey: .hudOpacity) ?? defaults.hudOpacity
        self.hudScale = try c.decodeIfPresent(Double.self, forKey: .hudScale) ?? defaults.hudScale
        self.edgeWidthFraction = try c.decodeIfPresent(Double.self, forKey: .edgeWidthFraction) ?? defaults.edgeWidthFraction
        self.topBarHeightFraction = try c.decodeIfPresent(Double.self, forKey: .topBarHeightFraction) ?? defaults.topBarHeightFraction
        self.bottomStripHeightFraction = try c.decodeIfPresent(Double.self, forKey: .bottomStripHeightFraction) ?? defaults.bottomStripHeightFraction
        self.leftEdgeMode = try c.decodeIfPresent(EdgeSliderMode.self, forKey: .leftEdgeMode) ?? defaults.leftEdgeMode
        self.rightEdgeMode = try c.decodeIfPresent(EdgeSliderMode.self, forKey: .rightEdgeMode) ?? defaults.rightEdgeMode
        self.bottomStripMode = try c.decodeIfPresent(BottomStripMode.self, forKey: .bottomStripMode) ?? defaults.bottomStripMode
        self.invertSliders = try c.decodeIfPresent(Bool.self, forKey: .invertSliders) ?? defaults.invertSliders
        self.sliderSensitivity = try c.decodeIfPresent(Double.self, forKey: .sliderSensitivity) ?? defaults.sliderSensitivity
        self.gestureConfidenceThreshold = try c.decodeIfPresent(Double.self, forKey: .gestureConfidenceThreshold) ?? defaults.gestureConfidenceThreshold
        self.topButtons = try c.decodeIfPresent([DeckButtonItem].self, forKey: .topButtons) ?? defaults.topButtons
        self.gestures = try c.decodeIfPresent([GestureTemplate].self, forKey: .gestures) ?? defaults.gestures
    }

    public static func makeDefault() -> TouchDeckConfig {
        TouchDeckConfig(
            triggerModifier: .command,
            activationDelayMs: 180,
            freezeCursorWhenActive: true,
            hapticsEnabled: true,
            showHUDWhenActive: false,
            showSystemSliderOSD: true,
            hudOpacity: 0.94,
            hudScale: 1.0,
            edgeWidthFraction: 0.135,
            topBarHeightFraction: 0.19,
            bottomStripHeightFraction: 0.125,
            leftEdgeMode: .brightness,
            rightEdgeMode: .volume,
            bottomStripMode: .mediaTransport,
            invertSliders: false,
            sliderSensitivity: 1.0,
            gestureConfidenceThreshold: 0.68,
            topButtons: [
                DeckButtonItem(label: "Capture", symbol: "camera.viewfinder", action: .builtIn(.screenshotSelection), tintHex: "#64D2FF"),
                DeckButtonItem(label: "Mute", symbol: "speaker.slash.fill", action: .builtIn(.toggleMute), tintHex: "#FF9F0A"),
                DeckButtonItem(label: "Play", symbol: "playpause.fill", action: .builtIn(.playPause), tintHex: "#30D158"),
                DeckButtonItem(label: "Windows", symbol: "rectangle.3.group.fill", action: .builtIn(.missionControl), tintHex: "#BF5AF2"),
                DeckButtonItem(label: "Lock", symbol: "lock.fill", action: .builtIn(.lockScreen), tintHex: "#FF453A")
            ],
            gestures: ShapeRecognizer.defaultTemplates()
        )
    }
}

// MARK: - Persistence

public enum ConfigStore {
    private static var fileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("TouchDeck", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("config.json")
    }

    public static func load() -> TouchDeckConfig {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(TouchDeckConfig.self, from: data) else {
            return .makeDefault()
        }
        return decoded
    }

    public static func save(_ config: TouchDeckConfig) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(config) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
