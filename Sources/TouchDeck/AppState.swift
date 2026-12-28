import Foundation
import SwiftUI
import Combine
import CoreGraphics

@MainActor
public final class AppState: ObservableObject {
    @Published public var config: TouchDeckConfig {
        didSet {
            ConfigStore.save(config)
            applyConfigToMonitors()
            if oldValue.showHUDWhenActive != config.showHUDWhenActive {
                if !config.showHUDWhenActive { isPinnedOverlay = false }
                onHUDVisibilityChange?(isHUDVisible)
            }
        }
    }

    @Published public var isDeckActive: Bool = false
    @Published public var isPinnedOverlay: Bool = false
    @Published public var isPaused: Bool = false
    @Published public var isAccessibilityGranted: Bool = false
    @Published public var deviceInfo: TrackpadDeviceInfo = .fallback

    /// Live touches normalized: x ∈ [0,1] left→right, y ∈ [0,1] bottom→top.
    @Published public var liveTouches: [TouchContact] = []

    /// Active interaction states for visual feedback.
    @Published public var brightness: Float = 0.7
    @Published public var volume: Float = 0.5
    @Published public var isMuted: Bool = false
    @Published public var activeLeftSlider: Bool = false
    @Published public var activeRightSlider: Bool = false
    @Published public var hoveredButtonIndex: Int? = nil
    @Published public var pressedButtonIndex: Int? = nil
    @Published public var activeBottomZone: Int? = nil // 0=left, 1=center, 2=right
    @Published public var activeStroke: [CGPoint] = []
    @Published public var fadingStroke: [CGPoint] = []
    @Published public var fadingStrokeOpacity: Double = 0
    @Published public var toast: HUDToast? = nil

    /// Gesture recording hook (used by Studio → Gestures → Record New Gesture).
    @Published public var isRecordingGesture: Bool = false
    @Published public var recordedGesturePoints: [CGPoint] = []

    public let engine = MultitouchEngine()
    public let system = SystemController()
    public let modifierMonitor = ModifierMonitor()
    public lazy var haptics = HapticsManager(engine: engine)

    private var lockedZones: [Int32: TouchZone] = [:]
    private var previousFingerPositions: [Int32: CGPoint] = [:]
    private var lastSliderStep: [TouchZone: Int] = [:]
    private var scrollResidual: CGFloat = 0
    private var bottomDragStart: CGPoint?
    private var lastWriteBrightness: CFTimeInterval = 0
    private var lastWriteVolume: CFTimeInterval = 0
    private var toastTask: Task<Void, Never>?
    private var fadeTask: Task<Void, Never>?
    private var permTimer: Timer?

    /// Callback invoked whenever HUD visibility should change.
    public var onHUDVisibilityChange: ((Bool) -> Void)?
    /// Callback invoked whenever brightness/volume changes so a native-style OSD pill appears.
    public var onSliderOSDChange: ((SliderOSDKind, Float, Bool) -> Void)?

    public init() {
        self.config = ConfigStore.load()
        self.isAccessibilityGranted = ModifierMonitor.isAccessibilityGranted
        syncSystemValues()
        wireComponents()
        start()
    }

    deinit {
        permTimer?.invalidate()
    }

    public var isHUDVisible: Bool {
        config.showHUDWhenActive && (isDeckActive || isPinnedOverlay)
    }

    private func wireComponents() {
        engine.onTouchesChanged = { [weak self] contacts in
            DispatchQueue.main.async {
                self?.handleContacts(contacts)
            }
        }

        modifierMonitor.isDeckEngaged = { [weak self] in
            guard let self else { return false }
            return !self.isPaused && (self.isDeckActive || self.isPinnedOverlay)
        }
        modifierMonitor.hasActiveFinger = { [weak self] in
            guard let self else { return false }
            return !self.liveTouches.isEmpty
        }
        modifierMonitor.onTriggerChanged = { [weak self] active in
            DispatchQueue.main.async {
                self?.setDeckActive(active)
            }
        }

        applyConfigToMonitors()
    }

    public func start() {
        engine.start()
        deviceInfo = engine.deviceInfo
        modifierMonitor.start()

        permTimer?.invalidate()
        permTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let granted = ModifierMonitor.isAccessibilityGranted
                if granted != self.isAccessibilityGranted {
                    self.isAccessibilityGranted = granted
                }
                if granted {
                    self.modifierMonitor.retryEventTapIfNeeded()
                }
            }
        }
    }

    public func stop() {
        permTimer?.invalidate()
        permTimer = nil
        modifierMonitor.stop()
        engine.stop()
    }

    public func reconnectTrackpad() {
        engine.start()
        deviceInfo = engine.deviceInfo
    }

    public func applyConfigToMonitors() {
        modifierMonitor.triggerModifier = config.triggerModifier
        modifierMonitor.activationDelayMs = config.activationDelayMs
        modifierMonitor.freezeCursorWhenActive = config.freezeCursorWhenActive
    }

    public func syncSystemValues() {
        brightness = system.getBrightness()
        volume = system.getVolume()
        isMuted = system.isMuted()
    }

    public func togglePinnedOverlay() {
        isPinnedOverlay.toggle()
        if isPinnedOverlay {
            syncSystemValues()
            haptics.play(.modeEnter, enabled: config.hapticsEnabled)
        } else {
            resetTransientState()
        }
        onHUDVisibilityChange?(isHUDVisible)
    }

    public func togglePaused() {
        isPaused.toggle()
        if isPaused {
            setDeckActive(false)
            isPinnedOverlay = false
            onHUDVisibilityChange?(false)
        }
    }

    public func setDeckActive(_ active: Bool) {
        guard !isPaused else { return }
        if active == isDeckActive { return }
        isDeckActive = active
        if active {
            syncSystemValues()
            haptics.play(.modeEnter, enabled: config.hapticsEnabled)
        } else {
            // If user lifted modifier while hovering a button or drawing, clean up cleanly
            if let stroke = activeStroke.isEmpty ? nil : activeStroke, stroke.count >= 4 {
                finalizeStroke(stroke)
            }
            resetTransientState()
            haptics.play(.modeExit, enabled: config.hapticsEnabled)
        }
        onHUDVisibilityChange?(isHUDVisible)
    }

    private func resetTransientState() {
        lockedZones.removeAll()
        previousFingerPositions.removeAll()
        activeLeftSlider = false
        activeRightSlider = false
        hoveredButtonIndex = nil
        pressedButtonIndex = nil
        activeBottomZone = nil
        bottomDragStart = nil
        activeStroke = []
    }

    // MARK: - Simulated Pointer Input (for Live Trackpad Mirror in Studio!)

    public func handleSimulatedTouch(id: Int32 = 999, normalizedPoint: CGPoint, phase: Int) {
        // phase: 0=began, 1=moved, 2=ended
        let clamped = CGPoint(x: max(0, min(1, normalizedPoint.x)), y: max(0, min(1, normalizedPoint.y)))
        if phase == 2 {
            handleContacts([], forceInteractive: true)
            return
        }
        let contact = TouchContact(
            id: id,
            position: clamped,
            velocity: .zero,
            zTotal: 0.75,
            majorAxis: 12,
            minorAxis: 10,
            angle: 0,
            timestamp: CACurrentMediaTime()
        )
        handleContacts([contact], forceInteractive: true)
    }

    // MARK: - Core Multitouch Frame Processing

    private func handleContacts(_ contacts: [TouchContact], forceInteractive: Bool = false) {
        // If modifier is held and user touches trackpad, wake immediately (no waiting for delay!)
        if !contacts.isEmpty && !isPaused && modifierMonitor.isModifierDown && !isDeckActive {
            modifierMonitor.notifyTouchDuringModifier()
        }

        liveTouches = contacts

        // If recording a new custom gesture inside Studio
        if isRecordingGesture {
            handleGestureRecordingFrame(contacts)
            return
        }

        let interactive = forceInteractive || isDeckActive || isPinnedOverlay
        guard interactive && !isPaused else {
            if !lockedZones.isEmpty { resetTransientState() }
            return
        }

        let currentIDs = Set(contacts.map(\.id))
        let endedIDs = lockedZones.keys.filter { !currentIDs.contains($0) }

        // Handle finger lifts
        for fid in endedIDs {
            if let zone = lockedZones.removeValue(forKey: fid) {
                let lastPos = previousFingerPositions.removeValue(forKey: fid) ?? .zero
                handleZoneEnded(zone, fingerID: fid, lastPosition: lastPos)
            } else {
                previousFingerPositions.removeValue(forKey: fid)
            }
        }

        // Handle new & active touches
        for touch in contacts {
            if let zone = lockedZones[touch.id] {
                let prev = previousFingerPositions[touch.id] ?? touch.position
                handleZoneMoved(zone, touch: touch, previous: prev)
                previousFingerPositions[touch.id] = touch.position
            } else {
                let zone = classifyZone(for: touch.position)
                lockedZones[touch.id] = zone
                previousFingerPositions[touch.id] = touch.position
                handleZoneBegan(zone, touch: touch)
            }
        }
    }

    private func handleGestureRecordingFrame(_ contacts: [TouchContact]) {
        if let first = contacts.first {
            if let last = recordedGesturePoints.last {
                if hypot(first.position.x - last.x, first.position.y - last.y) > 0.012 {
                    recordedGesturePoints.append(first.position)
                }
            } else {
                recordedGesturePoints = [first.position]
            }
        }
    }

    // MARK: - Zone Classification

    public func classifyZone(for pt: CGPoint) -> TouchZone {
        let edgeW = CGFloat(config.edgeWidthFraction)
        let topStart = CGFloat(1.0 - config.topBarHeightFraction)
        let bottomEnd = CGFloat(config.bottomStripHeightFraction)

        if config.leftEdgeMode != .disabled && pt.x <= edgeW {
            return .leftEdge
        }
        if config.rightEdgeMode != .disabled && pt.x >= (1.0 - edgeW) {
            return .rightEdge
        }
        if !config.topButtons.isEmpty && pt.y >= topStart {
            let innerLeft = config.leftEdgeMode == .disabled ? 0.0 : edgeW
            let innerRight = config.rightEdgeMode == .disabled ? 1.0 : (1.0 - edgeW)
            let span = max(innerRight - innerLeft, 0.01)
            let rel = max(0, min(0.999, (pt.x - innerLeft) / span))
            let idx = Int(rel * CGFloat(config.topButtons.count))
            return .topBar(index: min(config.topButtons.count - 1, max(0, idx)))
        }
        if config.bottomStripMode != .disabled && pt.y <= bottomEnd {
            return .bottomStrip
        }
        return .centerCanvas
    }

    // MARK: - Zone Lifecycle

    private func handleZoneBegan(_ zone: TouchZone, touch: TouchContact) {
        switch zone {
        case .leftEdge:
            activeLeftSlider = true
            updateEdgeSlider(mode: config.leftEdgeMode, zone: .leftEdge, y: touch.position.y, deltaY: 0, isInitial: true)
        case .rightEdge:
            activeRightSlider = true
            updateEdgeSlider(mode: config.rightEdgeMode, zone: .rightEdge, y: touch.position.y, deltaY: 0, isInitial: true)
        case .topBar(let idx):
            hoveredButtonIndex = idx
            pressedButtonIndex = idx
            haptics.play(.zoneHover, enabled: config.hapticsEnabled)
        case .bottomStrip:
            bottomDragStart = touch.position
            activeBottomZone = bottomSegment(for: touch.position.x)
            haptics.play(.zoneHover, enabled: config.hapticsEnabled)
        case .centerCanvas:
            activeStroke = [touch.position]
            fadingStrokeOpacity = 0
        }
    }

    private func handleZoneMoved(_ zone: TouchZone, touch: TouchContact, previous: CGPoint) {
        let deltaY = touch.position.y - previous.y
        switch zone {
        case .leftEdge:
            updateEdgeSlider(mode: config.leftEdgeMode, zone: .leftEdge, y: touch.position.y, deltaY: deltaY, isInitial: false)
        case .rightEdge:
            updateEdgeSlider(mode: config.rightEdgeMode, zone: .rightEdge, y: touch.position.y, deltaY: deltaY, isInitial: false)
        case .topBar:
            // Allow sliding horizontally across the top row of buttons to pick one!
            let topStart = CGFloat(1.0 - config.topBarHeightFraction)
            if touch.position.y >= topStart - 0.08 {
                let edgeW = CGFloat(config.edgeWidthFraction)
                let innerLeft = config.leftEdgeMode == .disabled ? 0.0 : edgeW
                let innerRight = config.rightEdgeMode == .disabled ? 1.0 : (1.0 - edgeW)
                let span = max(innerRight - innerLeft, 0.01)
                let rel = max(0, min(0.999, (touch.position.x - innerLeft) / span))
                let idx = min(config.topButtons.count - 1, max(0, Int(rel * CGFloat(config.topButtons.count))))
                if idx != hoveredButtonIndex {
                    hoveredButtonIndex = idx
                    pressedButtonIndex = idx
                    haptics.play(.zoneHover, enabled: config.hapticsEnabled)
                }
            } else {
                // Dragged down away from top bar = cancel press
                hoveredButtonIndex = nil
                pressedButtonIndex = nil
            }
        case .bottomStrip:
            let seg = bottomSegment(for: touch.position.x)
            if seg != activeBottomZone {
                activeBottomZone = seg
                haptics.play(.zoneHover, enabled: config.hapticsEnabled)
            }
        case .centerCanvas:
            if let last = activeStroke.last {
                if hypot(touch.position.x - last.x, touch.position.y - last.y) > 0.009 {
                    activeStroke.append(touch.position)
                }
            } else {
                activeStroke = [touch.position]
            }
        }
    }

    private func handleZoneEnded(_ zone: TouchZone, fingerID: Int32, lastPosition: CGPoint) {
        switch zone {
        case .leftEdge:
            activeLeftSlider = false
            lastSliderStep.removeValue(forKey: .leftEdge)
        case .rightEdge:
            activeRightSlider = false
            lastSliderStep.removeValue(forKey: .rightEdge)
        case .topBar:
            if let idx = hoveredButtonIndex, config.topButtons.indices.contains(idx) {
                let btn = config.topButtons[idx]
                haptics.play(.confirm, enabled: config.hapticsEnabled)
                showToast(glyph: btn.symbol, title: btn.label, subtitle: btn.action.summary, isSuccess: true, isSymbol: true)
                system.execute(btn.action)
                // Refresh mute/audio state after mute toggle
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 80_000_000)
                    guard let self else { return }
                    self.syncSystemValues()
                    if btn.action.kind == .builtIn && btn.action.builtIn == .toggleMute && self.config.showSystemSliderOSD {
                        self.onSliderOSDChange?(.volume, self.volume, self.isMuted)
                    }
                }
            }
            hoveredButtonIndex = nil
            pressedButtonIndex = nil
        case .bottomStrip:
            handleBottomStripRelease(endPos: lastPosition)
            activeBottomZone = nil
            bottomDragStart = nil
        case .centerCanvas:
            let stroke = activeStroke
            activeStroke = []
            if stroke.count >= 4 {
                finalizeStroke(stroke)
            }
        }
    }

    // MARK: - Edge Sliders

    private func updateEdgeSlider(mode: EdgeSliderMode, zone: TouchZone, y: CGFloat, deltaY: CGFloat, isInitial: Bool) {
        switch mode {
        case .disabled:
            return
        case .scroll:
            if !isInitial {
                scrollResidual += deltaY * 900.0 * CGFloat(config.sliderSensitivity)
                let pixels = Int32(scrollResidual)
                if pixels != 0 {
                    scrollResidual -= CGFloat(pixels)
                    system.postScroll(deltaY: pixels)
                }
            }
        case .brightness:
            let raw = computeSliderValue(y: y, current: brightness, deltaY: deltaY, isInitial: isInitial)
            let prevStep = lastSliderStep[zone] ?? Int(brightness * 16)
            let newStep = Int((raw * 16).rounded())
            brightness = raw
            if config.showSystemSliderOSD {
                onSliderOSDChange?(.brightness, raw, false)
            }
            if newStep != prevStep {
                lastSliderStep[zone] = newStep
                haptics.play(.tick, enabled: config.hapticsEnabled)
            }
            let now = CACurrentMediaTime()
            if isInitial || now - lastWriteBrightness > 0.016 {
                lastWriteBrightness = now
                system.setBrightness(raw)
            }
        case .volume:
            let raw = computeSliderValue(y: y, current: volume, deltaY: deltaY, isInitial: isInitial)
            let prevStep = lastSliderStep[zone] ?? Int(volume * 16)
            let newStep = Int((raw * 16).rounded())
            volume = raw
            if raw > 0.01 { isMuted = false }
            if config.showSystemSliderOSD {
                onSliderOSDChange?(.volume, raw, isMuted)
            }
            if newStep != prevStep {
                lastSliderStep[zone] = newStep
                haptics.play(.tick, enabled: config.hapticsEnabled)
            }
            let now = CACurrentMediaTime()
            if isInitial || now - lastWriteVolume > 0.016 {
                lastWriteVolume = now
                system.setVolume(raw)
            }
        }
    }

    private func computeSliderValue(y: CGFloat, current: Float, deltaY: CGFloat, isInitial: Bool) -> Float {
        // Use direct absolute mapping with gentle margin padding (0.08..0.92 maps cleanly to 0%..100%)
        let padded = (y - 0.08) / 0.84
        var value = Float(max(0, min(1, padded)))
        if config.invertSliders { value = 1.0 - value }
        if !isInitial && abs(config.sliderSensitivity - 1.0) > 0.05 {
            let delta = Float(deltaY) * Float(config.sliderSensitivity) * (config.invertSliders ? -1 : 1)
            value = max(0, min(1, current + delta * 1.15))
        }
        return value
    }

    // MARK: - Bottom Strip

    private func bottomSegment(for x: CGFloat) -> Int {
        let edgeW = CGFloat(config.edgeWidthFraction)
        let innerLeft = config.leftEdgeMode == .disabled ? 0.0 : edgeW
        let innerRight = config.rightEdgeMode == .disabled ? 1.0 : (1.0 - edgeW)
        let rel = max(0, min(0.999, (x - innerLeft) / max(innerRight - innerLeft, 0.01)))
        if rel < 0.33 { return 0 }
        if rel > 0.67 { return 2 }
        return 1
    }

    private func handleBottomStripRelease(endPos: CGPoint) {
        let dx = endPos.x - (bottomDragStart?.x ?? endPos.x)
        let seg = bottomSegment(for: endPos.x)

        switch config.bottomStripMode {
        case .disabled:
            break
        case .mediaTransport:
            if dx > 0.14 || seg == 2 {
                system.execute(.builtIn(.nextTrack))
                haptics.play(.confirm, enabled: config.hapticsEnabled)
                showToast(glyph: "forward.fill", title: "Next Track", subtitle: "Media Control", isSuccess: true, isSymbol: true)
            } else if dx < -0.14 || seg == 0 {
                system.execute(.builtIn(.previousTrack))
                haptics.play(.confirm, enabled: config.hapticsEnabled)
                showToast(glyph: "backward.fill", title: "Previous Track", subtitle: "Media Control", isSuccess: true, isSymbol: true)
            } else {
                system.execute(.builtIn(.playPause))
                haptics.play(.confirm, enabled: config.hapticsEnabled)
                showToast(glyph: "playpause.fill", title: "Play / Pause", subtitle: "Media Control", isSuccess: true, isSymbol: true)
            }
        case .tabSwitch:
            if dx > 0.12 || seg == 2 {
                system.postKey(keyCode: 48, flags: .maskControl) // Ctrl+Tab
                haptics.play(.confirm, enabled: config.hapticsEnabled)
                showToast(glyph: "arrow.right.square", title: "Next Tab", subtitle: "⌃ Tab", isSuccess: true, isSymbol: true)
            } else if dx < -0.12 || seg == 0 {
                system.postKey(keyCode: 48, flags: [.maskControl, .maskShift]) // Ctrl+Shift+Tab
                haptics.play(.confirm, enabled: config.hapticsEnabled)
                showToast(glyph: "arrow.left.square", title: "Previous Tab", subtitle: "⌃⇧ Tab", isSuccess: true, isSymbol: true)
            }
        case .spaceSwitch:
            if dx > 0.12 || seg == 2 {
                system.postKey(keyCode: 124, flags: .maskControl) // Ctrl+Right
                haptics.play(.confirm, enabled: config.hapticsEnabled)
                showToast(glyph: "arrow.right.circle.fill", title: "Right Space", subtitle: "⌃ →", isSuccess: true, isSymbol: true)
            } else if dx < -0.12 || seg == 0 {
                system.postKey(keyCode: 123, flags: .maskControl) // Ctrl+Left
                haptics.play(.confirm, enabled: config.hapticsEnabled)
                showToast(glyph: "arrow.left.circle.fill", title: "Left Space", subtitle: "⌃ ←", isSuccess: true, isSymbol: true)
            }
        }
    }

    // MARK: - Gesture Finalization

    private func finalizeStroke(_ stroke: [CGPoint]) {
        startFadeStroke(stroke)

        // Ignore tiny accidental taps
        guard stroke.count >= 5 else { return }
        if let match = ShapeRecognizer.recognize(
            rawPoints: stroke,
            templates: config.gestures,
            threshold: config.gestureConfidenceThreshold
        ) {
            let pct = Int((match.score * 100).rounded())
            haptics.play(.doubleConfirm, enabled: config.hapticsEnabled)
            showToast(
                glyph: match.template.glyph,
                title: match.template.action.summary,
                subtitle: "\(match.template.name) • \(pct)% match",
                isSuccess: true
            )
            system.execute(match.template.action)
            if match.template.action.kind == .builtIn && match.template.action.builtIn == .toggleMute && config.showSystemSliderOSD {
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 80_000_000)
                    guard let self else { return }
                    self.syncSystemValues()
                    self.onSliderOSDChange?(.volume, self.volume, self.isMuted)
                }
            }
        } else {
            // Check path length so tiny taps don't annoy user
            var len: CGFloat = 0
            for i in 1..<stroke.count {
                len += hypot(stroke[i].x - stroke[i - 1].x, stroke[i].y - stroke[i - 1].y)
            }
            if len > 0.14 {
                haptics.play(.subtleFail, enabled: config.hapticsEnabled)
                showToast(glyph: "?", title: "Shape not recognized", subtitle: "Try again or record it in Studio", isSuccess: false)
            }
        }
    }

    private func startFadeStroke(_ stroke: [CGPoint]) {
        fadeTask?.cancel()
        fadingStroke = stroke
        fadingStrokeOpacity = 1.0
        fadeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 160_000_000)
            withAnimation(.easeOut(duration: 0.42)) {
                self?.fadingStrokeOpacity = 0
            }
            try? await Task.sleep(nanoseconds: 450_000_000)
            if self?.fadingStrokeOpacity == 0 {
                self?.fadingStroke = []
            }
        }
    }

    private func showToast(glyph: String, title: String, subtitle: String, isSuccess: Bool, isSymbol: Bool = false) {
        toastTask?.cancel()
        let displayGlyph = isSymbol ? "SF:\(glyph)" : glyph
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            toast = HUDToast(glyph: displayGlyph, title: title, subtitle: subtitle, isSuccess: isSuccess)
        }
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_350_000_000)
            withAnimation(.easeOut(duration: 0.25)) {
                self?.toast = nil
            }
        }
    }
}
