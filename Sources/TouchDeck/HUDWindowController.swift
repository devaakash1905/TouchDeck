import AppKit
import SwiftUI

@MainActor
public final class HUDWindowController {
    private let panel: NSPanel
    private let state: AppState
    private var isVisible = false

    public init(state: AppState) {
        self.state = state

        let aspect = state.deviceInfo.aspectRatio
        let width: CGFloat = 540 * CGFloat(state.config.hudScale)
        let height: CGFloat = width / max(1.2, aspect)

        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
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

        let hosting = NSHostingView(rootView: TrackpadHUDView(state: state, interactivePointer: false, showChromeBadge: true))
        panel.contentView = hosting
    }

    public func setVisible(_ visible: Bool) {
        guard visible != isVisible else { return }
        isVisible = visible

        if visible {
            reposition()
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            }
        } else {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.14
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, !self.isVisible else { return }
                    self.panel.orderOut(nil)
                }
            })
        }
    }

    public func reposition() {
        let mouseLoc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) ?? NSScreen.main
        guard let screen else { return }

        let aspect = state.deviceInfo.aspectRatio
        let width: CGFloat = min(screen.visibleFrame.width - 80, 560 * CGFloat(state.config.hudScale))
        let height: CGFloat = width / max(1.2, aspect)

        let vf = screen.visibleFrame
        let x = vf.midX - width / 2
        let y = vf.minY + 36
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}
