import SwiftUI

// MARK: - Color Hex Helper

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = (int >> 16, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (90, 200, 250)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}

// MARK: - Trackpad HUD View (used in Floating Overlay & Live Mirror!)

public struct TrackpadHUDView: View {
    @ObservedObject var state: AppState
    var interactivePointer: Bool = false
    var showChromeBadge: Bool = true

    public init(state: AppState, interactivePointer: Bool = false, showChromeBadge: Bool = true) {
        self.state = state
        self.interactivePointer = interactivePointer
        self.showChromeBadge = showChromeBadge
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let edgeFrac = CGFloat(state.config.edgeWidthFraction)
            let leftW = state.config.leftEdgeMode == .disabled ? 0 : w * edgeFrac
            let rightW = state.config.rightEdgeMode == .disabled ? 0 : w * edgeFrac
            let topH = state.config.topButtons.isEmpty ? 0 : h * CGFloat(state.config.topBarHeightFraction)
            let bottomH = state.config.bottomStripMode == .disabled ? 0 : h * CGFloat(state.config.bottomStripHeightFraction)

            ZStack {
                // Liquid glass trackpad base
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.84),
                                        Color(red: 0.04, green: 0.05, blue: 0.08).opacity(0.90)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.32),
                                        Color.white.opacity(0.08),
                                        Color.cyan.opacity(0.22)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.25
                            )
                    )
                    .shadow(color: .black.opacity(0.55), radius: 28, x: 0, y: 14)

                // Zone layout
                HStack(spacing: 6) {
                    // LEFT SLIDER
                    if leftW > 0 {
                        EdgeSliderView(
                            mode: state.config.leftEdgeMode,
                            value: state.config.leftEdgeMode == .brightness ? state.brightness : state.volume,
                            isMuted: state.config.leftEdgeMode == .volume && state.isMuted,
                            isActive: state.activeLeftSlider,
                            accent: state.config.leftEdgeMode == .brightness ? Color(hex: "#FFD60A") : Color(hex: "#5AC8FA")
                        )
                        .frame(width: max(46, leftW - 10))
                    }

                    // MIDDLE COLUMN (Top Bar + Center Drawing Canvas + Bottom Strip)
                    VStack(spacing: 6) {
                        if topH > 0 {
                            TopButtonStripView(
                                buttons: state.config.topButtons,
                                hoveredIndex: state.hoveredButtonIndex,
                                pressedIndex: state.pressedButtonIndex
                            )
                            .frame(height: max(44, topH - 8))
                        }

                        // Center Gesture Canvas
                        CenterDrawingCanvasView(
                            activeStroke: state.activeStroke,
                            fadingStroke: state.fadingStroke,
                            fadingOpacity: state.fadingStrokeOpacity,
                            triggerSymbol: state.config.triggerModifier.badgeSymbol,
                            showChromeBadge: showChromeBadge,
                            isPinned: state.isPinnedOverlay,
                            toast: state.toast
                        )

                        if bottomH > 0 {
                            BottomStripView(
                                mode: state.config.bottomStripMode,
                                activeSegment: state.activeBottomZone
                            )
                            .frame(height: max(30, bottomH - 6))
                        }
                    }

                    // RIGHT SLIDER
                    if rightW > 0 {
                        EdgeSliderView(
                            mode: state.config.rightEdgeMode,
                            value: state.config.rightEdgeMode == .brightness ? state.brightness : state.volume,
                            isMuted: state.config.rightEdgeMode == .volume && state.isMuted,
                            isActive: state.activeRightSlider,
                            accent: state.config.rightEdgeMode == .brightness ? Color(hex: "#FFD60A") : Color(hex: "#5AC8FA")
                        )
                        .frame(width: max(46, rightW - 10))
                    }
                }
                .padding(10)

                // Live multi-touch contact indicators
                Canvas { ctx, size in
                    for touch in state.liveTouches {
                        let px = touch.position.x * size.width
                        let py = (1.0 - touch.position.y) * size.height
                        let pressure = CGFloat(max(0.4, min(1.8, touch.zTotal / 1.2 + 0.35)))
                        let radius = 13.0 * pressure

                        let outer = CGRect(x: px - radius * 1.4, y: py - radius * 1.4, width: radius * 2.8, height: radius * 2.8)
                        ctx.fill(Path(ellipseIn: outer), with: .color(Color.cyan.opacity(0.20)))

                        let inner = CGRect(x: px - radius * 0.72, y: py - radius * 0.72, width: radius * 1.44, height: radius * 1.44)
                        ctx.fill(Path(ellipseIn: inner), with: .color(Color.white.opacity(0.88)))
                        ctx.stroke(Path(ellipseIn: inner), with: .color(Color.cyan.opacity(0.95)), lineWidth: 2)
                    }
                }
                .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard interactivePointer else { return }
                        let nx = value.location.x / max(w, 1)
                        let ny = 1.0 - (value.location.y / max(h, 1))
                        let phase = value.translation == .zero ? 0 : 1
                        state.handleSimulatedTouch(normalizedPoint: CGPoint(x: nx, y: ny), phase: phase)
                    }
                    .onEnded { value in
                        guard interactivePointer else { return }
                        let nx = value.location.x / max(w, 1)
                        let ny = 1.0 - (value.location.y / max(h, 1))
                        state.handleSimulatedTouch(normalizedPoint: CGPoint(x: nx, y: ny), phase: 2)
                    }
            )
        }
        .opacity(state.config.hudOpacity)
    }
}

// MARK: - Edge Slider

private struct EdgeSliderView: View {
    let mode: EdgeSliderMode
    let value: Float
    let isMuted: Bool
    let isActive: Bool
    let accent: Color

    var body: some View {
        let fraction = CGFloat(max(0, min(1, mode == .scroll ? 0.5 : value)))
        let pct = Int((value * 100).rounded())

        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(isActive ? 0.13 : 0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(isActive ? accent.opacity(0.85) : Color.white.opacity(0.10), lineWidth: isActive ? 1.5 : 1)
                )

            if mode != .scroll {
                GeometryReader { g in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        accent.opacity(isMuted ? 0.20 : (isActive ? 0.72 : 0.42)),
                                        accent.opacity(isMuted ? 0.10 : (isActive ? 0.42 : 0.20))
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: max(18, g.size.height * fraction))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            // Subtle tick marks
            if mode != .scroll {
                VStack {
                    ForEach(0..<5, id: \.self) { _ in
                        Spacer()
                        Rectangle()
                            .fill(Color.white.opacity(0.14))
                            .frame(width: 14, height: 1)
                    }
                    Spacer()
                }
            }

            VStack(spacing: 6) {
                if mode != .scroll {
                    Text("\(pct)%")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(isActive ? 1 : 0.72))
                        .monospacedDigit()
                }
                Spacer()
                Image(systemName: isMuted ? "speaker.slash.fill" : mode.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isMuted ? Color.orange : (isActive ? .white : .white.opacity(0.80)))
                    .shadow(color: isActive ? accent.opacity(0.8) : .clear, radius: 6)
            }
            .padding(.vertical, 12)
        }
        .animation(.easeOut(duration: 0.12), value: isActive)
    }
}

// MARK: - Top Button Bar

private struct TopButtonStripView: View {
    let buttons: [DeckButtonItem]
    let hoveredIndex: Int?
    let pressedIndex: Int?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(buttons.enumerated()), id: \.element.id) { idx, btn in
                let isHot = hoveredIndex == idx
                let tint = Color(hex: btn.tintHex)
                VStack(spacing: 3) {
                    Image(systemName: btn.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isHot ? .white : tint.opacity(0.95))
                    Text(btn.label)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(isHot ? 1.0 : 0.72))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(isHot ? tint.opacity(0.38) : Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(isHot ? tint.opacity(0.95) : Color.white.opacity(0.10), lineWidth: isHot ? 1.6 : 1)
                )
                .scaleEffect(pressedIndex == idx ? 0.94 : (isHot ? 1.03 : 1.0))
                .animation(.spring(response: 0.18, dampingFraction: 0.72), value: isHot)
            }
        }
    }
}

// MARK: - Center Drawing Canvas

private struct CenterDrawingCanvasView: View {
    let activeStroke: [CGPoint]
    let fadingStroke: [CGPoint]
    let fadingOpacity: Double
    let triggerSymbol: String
    let showChromeBadge: Bool
    let isPinned: Bool
    let toast: HUDToast?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.035))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
                )

            // Subtle dot grid
            Canvas { ctx, size in
                let cols = 10
                let rows = 6
                for c in 1..<cols {
                    for r in 1..<rows {
                        let x = CGFloat(c) / CGFloat(cols) * size.width
                        let y = CGFloat(r) / CGFloat(rows) * size.height
                        let dot = CGRect(x: x - 1, y: y - 1, width: 2, height: 2)
                        ctx.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.09)))
                    }
                }
            }

            // Center guide hint
            if activeStroke.isEmpty && fadingOpacity <= 0.05 && toast == nil {
                VStack(spacing: 5) {
                    Image(systemName: "scribble.variable")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(.white.opacity(0.24))
                    Text("Draw a shape or letter")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.28))
                    if showChromeBadge {
                        Text(isPinned ? "PINNED MODE • CLICK OR TOUCH" : "\(triggerSymbol) ACTIVE")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(.cyan.opacity(0.68))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.cyan.opacity(0.12)))
                            .padding(.top, 2)
                    }
                }
            }

            // Fading previous stroke
            if !fadingStroke.isEmpty && fadingOpacity > 0.01 {
                StrokePathView(points: fadingStroke, color: Color.mint, lineWidth: 5)
                    .opacity(fadingOpacity)
            }

            // Live calligraphic ink trail
            if !activeStroke.isEmpty {
                StrokePathView(points: activeStroke, color: Color(hex: "#64D2FF"), lineWidth: 6)
            }

            // Recognition Toast
            if let toast {
                VStack(spacing: 6) {
                    Group {
                        if toast.glyph.hasPrefix("SF:") {
                            Image(systemName: String(toast.glyph.dropFirst(3)))
                                .font(.system(size: 26, weight: .semibold))
                        } else {
                            Text(toast.glyph)
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                        }
                    }
                    .foregroundStyle(toast.isSuccess ? Color(hex: "#64D2FF") : Color.orange)

                    Text(toast.title)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(toast.subtitle)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.black.opacity(0.72))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(toast.isSuccess ? Color.cyan.opacity(0.55) : Color.orange.opacity(0.55), lineWidth: 1.2)
                        )
                )
                .transition(.scale(scale: 0.86).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

public struct StrokePathView: View {
    public let points: [CGPoint]
    public var color: Color = .cyan
    public var lineWidth: CGFloat = 5
    public var flipY: Bool = true

    public init(points: [CGPoint], color: Color = .cyan, lineWidth: CGFloat = 5, flipY: Bool = true) {
        self.points = points
        self.color = color
        self.lineWidth = lineWidth
        self.flipY = flipY
    }

    public var body: some View {
        Canvas { ctx, size in
            guard points.count >= 2 else { return }
            var path = Path()
            func pt(_ p: CGPoint) -> CGPoint {
                CGPoint(x: p.x * size.width, y: (flipY ? (1.0 - p.y) : p.y) * size.height)
            }
            path.move(to: pt(points[0]))
            for i in 1..<points.count {
                let prev = pt(points[i - 1])
                let curr = pt(points[i])
                let mid = CGPoint(x: (prev.x + curr.x) / 2, y: (prev.y + curr.y) / 2)
                path.addQuadCurve(to: mid, control: prev)
            }
            path.addLine(to: pt(points.last!))

            // Outer glow
            ctx.stroke(
                path,
                with: .color(color.opacity(0.32)),
                style: StrokeStyle(lineWidth: lineWidth * 2.4, lineCap: .round, lineJoin: .round)
            )
            // Crisp core
            ctx.stroke(
                path,
                with: .linearGradient(
                    Gradient(colors: [color, .white, Color(hex: "#BF5AF2")]),
                    startPoint: pt(points.first!),
                    endPoint: pt(points.last!)
                ),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            )
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Bottom Strip

private struct BottomStripView: View {
    let mode: BottomStripMode
    let activeSegment: Int?

    var body: some View {
        HStack(spacing: 4) {
            switch mode {
            case .disabled:
                EmptyView()
            case .mediaTransport:
                segment(index: 0, symbol: "backward.fill", label: "Prev")
                segment(index: 1, symbol: "playpause.fill", label: "Play / Pause")
                segment(index: 2, symbol: "forward.fill", label: "Next")
            case .tabSwitch:
                segment(index: 0, symbol: "chevron.left", label: "Prev Tab")
                segment(index: 1, symbol: "square.on.square", label: "Tabs")
                segment(index: 2, symbol: "chevron.right", label: "Next Tab")
            case .spaceSwitch:
                segment(index: 0, symbol: "arrow.left", label: "Left Space")
                segment(index: 1, symbol: "rectangle.split.2x1", label: "Spaces")
                segment(index: 2, symbol: "arrow.right", label: "Right Space")
            }
        }
    }

    @ViewBuilder
    private func segment(index: Int, symbol: String, label: String) -> some View {
        let hot = activeSegment == index
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
            Text(label)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(.white.opacity(hot ? 1.0 : 0.62))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(hot ? Color.white.opacity(0.18) : Color.white.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(hot ? Color.white.opacity(0.35) : Color.white.opacity(0.07), lineWidth: 1)
        )
        .animation(.easeOut(duration: 0.12), value: hot)
    }
}
