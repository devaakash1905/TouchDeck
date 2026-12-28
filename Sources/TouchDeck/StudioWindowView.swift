import SwiftUI
import AppKit

private enum StudioTab: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case edges = "Sliders & Strip"
    case buttons = "Top Buttons"
    case gestures = "Gestures"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .overview: return "rectangle.and.hand.point.up.left.filled"
        case .edges: return "slider.vertical.3"
        case .buttons: return "menubar.dock.rectangle"
        case .gestures: return "scribble.variable"
        }
    }
}

public struct StudioWindowView: View {
    @ObservedObject var state: AppState
    @State private var tab: StudioTab = .overview
    @State private var showingRecorder = false
    @State private var selectedButtonID: UUID? = nil

    public init(state: AppState) {
        self.state = state
    }

    public var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "#0A84FF"), Color(hex: "#5E5CE6")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 34, height: 34)
                        Image(systemName: "hand.draw.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("TouchDeck")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                        Text(state.isPaused ? "Paused" : "Ready • Hold \(state.config.triggerModifier.shortLabel)")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)

                List(StudioTab.allCases, selection: $tab) { item in
                    Label(item.rawValue, systemImage: item.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .tag(item)
                }
                .listStyle(.sidebar)

                Divider()
                    .padding(.horizontal, 10)

                VStack(spacing: 8) {
                    Button {
                        state.togglePaused()
                    } label: {
                        Label(state.isPaused ? "Resume TouchDeck" : "Pause TouchDeck", systemImage: state.isPaused ? "play.fill" : "pause.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(state.isPaused ? .orange : .accentColor)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .navigationSplitViewColumnWidth(min: 205, ideal: 218, max: 240)
        } detail: {
            Group {
                switch tab {
                case .overview:
                    OverviewTabView(state: state)
                case .edges:
                    EdgesTabView(state: state)
                case .buttons:
                    ButtonsTabView(state: state, selectedID: $selectedButtonID)
                case .gestures:
                    GesturesTabView(state: state, showingRecorder: $showingRecorder)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 820, minHeight: 590)
        .sheet(isPresented: $showingRecorder) {
            GestureRecorderSheet(state: state, isPresented: $showingRecorder)
        }
    }
}

// MARK: - Overview & Live Mirror

private struct OverviewTabView: View {
    @ObservedObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header("Interactive Trackpad", subtitle: "Preview and test your trackpad live inside this window. When you close it, TouchDeck runs silently in the background with no floating overlay.")

                // Permission & Hardware Status Cards
                HStack(spacing: 12) {
                    statusCard(
                        icon: state.deviceInfo.deviceCount > 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                        tint: state.deviceInfo.deviceCount > 0 ? .green : .orange,
                        title: state.deviceInfo.deviceCount > 0 ? "Trackpad Connected" : "No Raw Trackpad Detected",
                        subtitle: state.deviceInfo.deviceCount > 0
                            ? "\(Int(state.deviceInfo.widthMM))×\(Int(state.deviceInfo.heightMM)) mm • Taptic: \(state.deviceInfo.supportsActuation ? "Yes" : "Fallback")"
                            : "Try Reconnect if your trackpad isn't listed",
                        actionTitle: "Reconnect"
                    ) {
                        state.reconnectTrackpad()
                    }

                    statusCard(
                        icon: state.isAccessibilityGranted ? "lock.open.fill" : "hand.raised.fill",
                        tint: state.isAccessibilityGranted ? .green : .orange,
                        title: state.isAccessibilityGranted ? "Cursor Freeze Ready" : "Accessibility Needed",
                        subtitle: state.isAccessibilityGranted
                            ? "Cursor freezes & shortcuts inject cleanly"
                            : "Grant permission to freeze cursor while holding \(state.config.triggerModifier.shortLabel)",
                        actionTitle: state.isAccessibilityGranted ? "Settings" : "Grant Access"
                    ) {
                        if state.isAccessibilityGranted {
                            ModifierMonitor.openAccessibilitySettings()
                        } else {
                            ModifierMonitor.promptForAccessibility()
                            ModifierMonitor.openAccessibilitySettings()
                        }
                    }
                }

                // Live Interactive Trackpad Mirror (visible only while this window is open)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Live Trackpad Mirror")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(state.isPaused ? "Paused" : (state.isDeckActive ? "Active (\(state.config.triggerModifier.shortLabel) held)" : "Close window to run silently in background"))
                            .font(.system(size: 11))
                            .foregroundStyle(state.isDeckActive ? .cyan : .secondary)
                    }

                    TrackpadHUDView(state: state, interactivePointer: true, showChromeBadge: false)
                        .aspectRatio(max(1.3, state.deviceInfo.aspectRatio), contentMode: .fit)
                        .frame(maxWidth: 560)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }

                // Trigger Settings Card
                GroupBox {
                    VStack(spacing: 14) {
                        HStack {
                            Text("Activation Key")
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            Picker("", selection: $state.config.triggerModifier) {
                                ForEach(TriggerModifier.allCases) { mod in
                                    Text(mod.title).tag(mod)
                                }
                            }
                            .frame(width: 220)
                        }

                        Divider()

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hold Delay")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Avoids flashing the HUD during quick shortcuts like ⌘C / ⌘V")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Slider(value: $state.config.activationDelayMs, in: 0...450, step: 10)
                                .frame(width: 170)
                            Text("\(Int(state.config.activationDelayMs)) ms")
                                .font(.system(size: 12, weight: .medium))
                                .monospacedDigit()
                                .frame(width: 52, alignment: .trailing)
                        }

                        Divider()

                        HStack {
                            Toggle("Freeze cursor & clicks while active", isOn: $state.config.freezeCursorWhenActive)
                            Spacer()
                            Toggle("Taptic haptics", isOn: $state.config.hapticsEnabled)
                        }

                        Divider()

                        HStack {
                            Toggle("Show macOS-style brightness & volume indicator", isOn: $state.config.showSystemSliderOSD)
                            Spacer()
                            Toggle("Floating trackpad HUD", isOn: $state.config.showHUDWhenActive)
                        }
                        if state.config.showHUDWhenActive {
                            HStack {
                                Spacer()
                                Text("Scale")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                Slider(value: $state.config.hudScale, in: 0.75...1.3, step: 0.05)
                                    .frame(width: 110)
                                Text("Opacity")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                Slider(value: $state.config.hudOpacity, in: 0.55...1.0, step: 0.05)
                                    .frame(width: 100)
                            }
                        }
                    }
                    .padding(6)
                } label: {
                    Label("Activation & HUD", systemImage: "keyboard")
                        .font(.system(size: 12, weight: .semibold))
                }
            }
            .padding(24)
        }
    }

    private func statusCard(icon: String, tint: Color, title: String, subtitle: String, actionTitle: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Button(actionTitle, action: action)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(0.28), lineWidth: 1)
        )
    }
}

// MARK: - Edge Sliders & Strip

private struct EdgesTabView: View {
    @ObservedObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header("Edge Sliders & Strip", subtitle: "Turn your trackpad borders into tactile sliders for brightness, volume, scrolling, and media navigation.")

                GroupBox {
                    VStack(spacing: 14) {
                        HStack {
                            Label("Left Edge", systemImage: "sidebar.left")
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            Picker("", selection: $state.config.leftEdgeMode) {
                                ForEach(EdgeSliderMode.allCases) { m in
                                    Text(m.title).tag(m)
                                }
                            }
                            .frame(width: 220)
                        }
                        Divider()
                        HStack {
                            Label("Right Edge", systemImage: "sidebar.right")
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            Picker("", selection: $state.config.rightEdgeMode) {
                                ForEach(EdgeSliderMode.allCases) { m in
                                    Text(m.title).tag(m)
                                }
                            }
                            .frame(width: 220)
                        }
                        Divider()
                        HStack {
                            Label("Bottom Strip", systemImage: "dock.rectangle")
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            Picker("", selection: $state.config.bottomStripMode) {
                                ForEach(BottomStripMode.allCases) { m in
                                    Text(m.title).tag(m)
                                }
                            }
                            .frame(width: 250)
                        }
                    }
                    .padding(6)
                } label: {
                    Label("Assignments", systemImage: "square.grid.3x3.topleft.filled")
                        .font(.system(size: 12, weight: .semibold))
                }

                GroupBox {
                    VStack(spacing: 14) {
                        sliderRow("Edge Zone Width", value: $state.config.edgeWidthFraction, range: 0.08...0.22, format: { "\(Int($0 * 100))%" })
                        Divider()
                        sliderRow("Top Button Bar Height", value: $state.config.topBarHeightFraction, range: 0.14...0.28, format: { "\(Int($0 * 100))%" })
                        Divider()
                        sliderRow("Bottom Strip Height", value: $state.config.bottomStripHeightFraction, range: 0.08...0.20, format: { "\(Int($0 * 100))%" })
                        Divider()
                        sliderRow("Slider Sensitivity", value: $state.config.sliderSensitivity, range: 0.5...2.0, format: { String(format: "%.1f×", $0) })
                        Divider()
                        Toggle("Invert vertical slider direction", isOn: $state.config.invertSliders)
                    }
                    .padding(6)
                } label: {
                    Label("Zone Sizing & Feel", systemImage: "ruler")
                        .font(.system(size: 12, weight: .semibold))
                }
            }
            .padding(24)
        }
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: (Double) -> String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .medium))
            Spacer()
            Slider(value: value, in: range)
                .frame(width: 200)
            Text(format(value.wrappedValue))
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .frame(width: 48, alignment: .trailing)
        }
    }
}

// MARK: - Top Buttons Editor

private struct ButtonsTabView: View {
    @ObservedObject var state: AppState
    @Binding var selectedID: UUID?

    private let colorPresets = ["#64D2FF", "#FF9F0A", "#30D158", "#BF5AF2", "#FF453A", "#FFD60A", "#FF375F", "#5E5CE6"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                header("Top Edge Buttons", subtitle: "Slide your finger along the top edge of the trackpad and release on a button to trigger it.")
                Spacer()
                Button {
                    let newBtn = DeckButtonItem(
                        label: "Action",
                        symbol: "sparkles",
                        action: .builtIn(.emojiPicker),
                        tintHex: colorPresets[state.config.topButtons.count % colorPresets.count]
                    )
                    state.config.topButtons.append(newBtn)
                    selectedID = newBtn.id
                } label: {
                    Label("Add Button", systemImage: "plus")
                }
                .disabled(state.config.topButtons.count >= 6)
            }

            HStack(alignment: .top, spacing: 16) {
                // Button list
                List(selection: $selectedID) {
                    ForEach(state.config.topButtons) { btn in
                        HStack(spacing: 10) {
                            Image(systemName: btn.symbol)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color(hex: btn.tintHex))
                                .frame(width: 26, height: 26)
                                .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: btn.tintHex).opacity(0.16)))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(btn.label)
                                    .font(.system(size: 13, weight: .medium))
                                Text(btn.action.summary)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                        .tag(btn.id)
                    }
                    .onMove { from, to in
                        state.config.topButtons.move(fromOffsets: from, toOffset: to)
                    }
                }
                .frame(width: 240)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.secondary.opacity(0.2), lineWidth: 1))

                // Inspector
                if let id = selectedID ?? state.config.topButtons.first?.id,
                   let idx = state.config.topButtons.firstIndex(where: { $0.id == id }) {
                    GroupBox {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("Label")
                                    .frame(width: 90, alignment: .leading)
                                TextField("Button label", text: $state.config.topButtons[idx].label)
                                    .textFieldStyle(.roundedBorder)
                            }
                            HStack {
                                Text("SF Symbol")
                                    .frame(width: 90, alignment: .leading)
                                TextField("e.g. camera.fill", text: $state.config.topButtons[idx].symbol)
                                    .textFieldStyle(.roundedBorder)
                                Image(systemName: state.config.topButtons[idx].symbol)
                                    .font(.system(size: 16))
                                    .frame(width: 28)
                            }
                            HStack {
                                Text("Tint")
                                    .frame(width: 90, alignment: .leading)
                                ForEach(colorPresets, id: \.self) { hex in
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 20, height: 20)
                                        .overlay(
                                            Circle().strokeBorder(.white, lineWidth: state.config.topButtons[idx].tintHex == hex ? 2 : 0)
                                        )
                                        .onTapGesture {
                                            state.config.topButtons[idx].tintHex = hex
                                        }
                                }
                            }
                            Divider()
                            ActionEditorView(action: $state.config.topButtons[idx].action)
                            Spacer()
                            HStack {
                                Button("Test Action") {
                                    state.system.execute(state.config.topButtons[idx].action)
                                }
                                .buttonStyle(.bordered)
                                Spacer()
                                Button(role: .destructive) {
                                    state.config.topButtons.remove(at: idx)
                                    selectedID = state.config.topButtons.first?.id
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                                .disabled(state.config.topButtons.count <= 1)
                            }
                        }
                        .padding(10)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .padding(24)
        .onAppear {
            if selectedID == nil { selectedID = state.config.topButtons.first?.id }
        }
    }
}

// MARK: - Gestures Library

private struct GesturesTabView: View {
    @ObservedObject var state: AppState
    @Binding var showingRecorder: Bool

    private let columns = [GridItem(.adaptive(minimum: 180, maximum: 230), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    header("Gesture Shapes", subtitle: "Draw any of these letters or shapes in the middle of your trackpad while holding \(state.config.triggerModifier.shortLabel).")
                    Spacer()
                    Button {
                        showingRecorder = true
                    } label: {
                        Label("Record New Shape", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }

                HStack(spacing: 12) {
                    Text("Match sensitivity")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Slider(value: $state.config.gestureConfidenceThreshold, in: 0.50...0.85, step: 0.01)
                        .frame(width: 180)
                    Text("\(Int(state.config.gestureConfidenceThreshold * 100))% min")
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset Defaults") {
                        state.config.gestures = ShapeRecognizer.defaultTemplates()
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12))
                }

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(state.config.gestures.indices, id: \.self) { idx in
                        let g = state.config.gestures[idx]
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(g.glyph)
                                    .font(.system(size: 18, weight: .bold, design: .rounded))
                                    .foregroundStyle(.cyan)
                                Text(g.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                                Spacer()
                                Toggle("", isOn: $state.config.gestures[idx].isEnabled)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .controlSize(.mini)
                            }

                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.black.opacity(0.32))
                                StrokePathView(
                                    points: g.points.map(\.cgPoint),
                                    color: g.isEnabled ? .cyan : .gray,
                                    lineWidth: 2.8,
                                    flipY: true
                                )
                                .padding(14)
                            }
                            .frame(height: 82)

                            HStack {
                                Text(g.action.summary)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Spacer()
                                if !g.isBuiltIn {
                                    Button(role: .destructive) {
                                        state.config.gestures.remove(at: idx)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 11))
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1)
                        )
                    }
                }
            }
            .padding(24)
        }
    }
}

// MARK: - Gesture Recorder Sheet

private struct GestureRecorderSheet: View {
    @ObservedObject var state: AppState
    @Binding var isPresented: Bool

    @State private var name = "My Gesture"
    @State private var glyph = "★"
    @State private var action = DeckAction.openApp("Calculator")
    @State private var localPoints: [CGPoint] = []

    private var activePoints: [CGPoint] {
        state.recordedGesturePoints.count >= localPoints.count ? state.recordedGesturePoints : localPoints
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Record Custom Gesture")
                .font(.system(size: 18, weight: .bold, design: .rounded))
            Text("Draw a single continuous stroke either on your physical trackpad or by dragging inside the box below.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.80))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.cyan.opacity(0.55), lineWidth: 1.5)
                        )

                    if activePoints.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "scribble.variable")
                                .font(.system(size: 28))
                                .foregroundStyle(.white.opacity(0.35))
                            Text("Draw your shape here")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                    } else {
                        StrokePathView(points: activePoints, color: .cyan, lineWidth: 5, flipY: true)
                            .padding(10)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let nx = max(0, min(1, value.location.x / max(geo.size.width, 1)))
                            let ny = max(0, min(1, 1.0 - value.location.y / max(geo.size.height, 1)))
                            if value.translation == .zero {
                                state.recordedGesturePoints = []
                                localPoints = [CGPoint(x: nx, y: ny)]
                            } else if let last = localPoints.last, hypot(nx - last.x, ny - last.y) > 0.01 {
                                localPoints.append(CGPoint(x: nx, y: ny))
                            }
                        }
                )
            }
            .frame(height: 180)

            HStack(spacing: 12) {
                TextField("Name", text: $name)
                    .textFieldStyle(.roundedBorder)
                TextField("Symbol", text: $glyph)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 72)
                Button("Clear") {
                    localPoints = []
                    state.recordedGesturePoints = []
                }
            }

            ActionEditorView(action: $action)

            HStack {
                Button("Cancel") {
                    isPresented = false
                }
                Spacer()
                Button("Save Gesture") {
                    let preview = ShapeRecognizer.resampleForPreview(activePoints)
                    let template = GestureTemplate(
                        name: name.isEmpty ? "Custom" : name,
                        glyph: glyph.isEmpty ? "✦" : String(glyph.prefix(2)),
                        isEnabled: true,
                        isBuiltIn: false,
                        points: preview,
                        action: action
                    )
                    state.config.gestures.append(template)
                    isPresented = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(activePoints.count < 5)
            }
        }
        .padding(22)
        .frame(width: 460)
        .onAppear {
            state.recordedGesturePoints = []
            state.isRecordingGesture = true
        }
        .onDisappear {
            state.isRecordingGesture = false
            state.recordedGesturePoints = []
        }
    }
}

// MARK: - Shared Action Editor

private struct ActionEditorView: View {
    @Binding var action: DeckAction

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Action Type")
                    .frame(width: 90, alignment: .leading)
                Picker("", selection: $action.kind) {
                    ForEach(DeckActionKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .labelsHidden()
            }

            switch action.kind {
            case .builtIn:
                HStack {
                    Text("Command")
                        .frame(width: 90, alignment: .leading)
                    Picker("", selection: $action.builtIn) {
                        ForEach(BuiltInAction.allCases) { act in
                            Text(act.title).tag(act)
                        }
                    }
                    .labelsHidden()
                }
            case .openApp:
                payloadRow("App Name", placeholder: "e.g. Safari, Notes, Spotify")
            case .openURL:
                payloadRow("URL", placeholder: "https://example.com")
            case .runShortcut:
                payloadRow("Shortcut", placeholder: "Exact Apple Shortcut name")
            case .typeText:
                payloadRow("Text", placeholder: "Text to type automatically")
            case .keystroke:
                payloadRow("Combo", placeholder: "e.g. cmd+shift+4 or ctrl+tab")
            case .shellCommand:
                payloadRow("Shell Cmd", placeholder: "e.g. open ~/Downloads")
            }
        }
    }

    private func payloadRow(_ label: String, placeholder: String) -> some View {
        HStack {
            Text(label)
                .frame(width: 90, alignment: .leading)
            TextField(placeholder, text: $action.payload)
                .textFieldStyle(.roundedBorder)
        }
    }
}

private func header(_ title: String, subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
        Text(title)
            .font(.system(size: 22, weight: .bold, design: .rounded))
        Text(subtitle)
            .font(.system(size: 12.5))
            .foregroundStyle(.secondary)
    }
}
