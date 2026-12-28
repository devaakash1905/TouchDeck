import AppKit
import SwiftUI

public enum SliderOSDKind: Equatable {
    case brightness
    case volume
}

@MainActor
private final class SliderOSDModel: ObservableObject {
    @Published var kind: SliderOSDKind = .volume
    @Published var value: Float = 0.5
    @Published var isMuted: Bool = false

    var title: String {
        switch kind {
        case .brightness:
            return "Brightness"
        case .volume:
            return (isMuted || value <= 0.005) ? "Muted" : "Volume"
        }
    }
}

private struct SliderOSDView: View {
    @ObservedObject var model: SliderOSDModel

    private let segmentCount = 16

    var body: some View {
        let clamped = max(0, min(1, model.isMuted && model.kind == .volume ? 0 : model.value))
        let pct = Int((clamped * 100).rounded())

        VStack(spacing: 7) {
            HStack {
                Text(model.title)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.84))
                Spacer()
                Text("\(pct)%")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
                    .monospacedDigit()
            }

            // Classic macOS 16-segment brightness/volume meter (compact, no big icon)
            HStack(spacing: 2.5) {
                ForEach(0..<segmentCount, id: \.self) { idx in
                    let start = Float(idx) / Float(segmentCount)
                    let end = Float(idx + 1) / Float(segmentCount)
                    let fill = max(0, min(1, (clamped - start) / max(end - start, 0.001)))

                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(Color.white.opacity(0.18))
                            if fill > 0.01 {
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .fill(Color.white.opacity(0.96))
                                    .frame(width: max(2, g.size.width * CGFloat(fill)))
                            }
                        }
                    }
                    .frame(height: 6)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(width: 244)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(red: 0.09, green: 0.10, blue: 0.13).opacity(0.66))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.32), radius: 16, x: 0, y: 6)
    }
}

@MainActor
public final class SliderOSDController {
    private let panel: NSPanel
    private let model = SliderOSDModel()
    private var hideTask: Task<Void, Never>?
    private var isShown = false

    public init() {
        let size = NSSize(width: 276, height: 82)
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .screenSaver
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.animationBehavior = .none
        panel.contentView = NSHostingView(rootView: SliderOSDView(model: model))
    }

    public func show(kind: SliderOSDKind, value: Float, isMuted: Bool) {
        model.kind = kind
        model.value = max(0, min(1, value))
        model.isMuted = isMuted

        reposition()

        if !isShown {
            isShown = true
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.10
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            }
        } else {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        }

        hideTask?.cancel()
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_050_000_000)
            guard !Task.isCancelled, let self else { return }
            self.isShown = false
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.28
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                self.panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, !self.isShown else { return }
                    self.panel.orderOut(nil)
                }
            })
        }
    }

    private func reposition() {
        let mouseLoc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) ?? NSScreen.main
        guard let screen else { return }

        let size = panel.frame.size
        let vf = screen.visibleFrame
        let x = vf.midX - size.width / 2
        let y = vf.minY + 64
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
