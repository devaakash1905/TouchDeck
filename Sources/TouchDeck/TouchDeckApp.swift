import AppKit
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var state: AppState!
    private var hudController: HUDWindowController!
    private var sliderOSDController: SliderOSDController!
    private var statusItem: NSStatusItem!
    private var studioWindow: NSWindow?
    private var statusMenu = NSMenu()
    private var pinItem: NSMenuItem!
    private var pauseItem: NSMenuItem!
    private var triggerItem: NSMenuItem!

    public func applicationDidFinishLaunching(_ notification: Notification) {
        state = AppState()
        hudController = HUDWindowController(state: state)
        sliderOSDController = SliderOSDController()

        state.onHUDVisibilityChange = { [weak self] visible in
            self?.hudController.setVisible(visible)
            self?.refreshMenuState()
        }
        state.onSliderOSDChange = { [weak self] kind, value, isMuted in
            self?.sliderOSDController.show(kind: kind, value: value, isMuted: isMuted)
        }

        setupMenuBar()
        NSApp.setActivationPolicy(.accessory)

        // Open Studio on first launch so the user immediately sees the interactive trackpad!
        openStudio()
    }

    public func applicationWillTerminate(_ notification: Notification) {
        state.stop()
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openStudio()
        return true
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    // MARK: - Menu Bar

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let btn = statusItem.button {
            btn.image = NSImage(systemSymbolName: "hand.draw.fill", accessibilityDescription: "TouchDeck")
            btn.image?.isTemplate = true
        }

        triggerItem = NSMenuItem(title: "Hold \(state.config.triggerModifier.title)", action: nil, keyEquivalent: "")
        triggerItem.isEnabled = false
        statusMenu.addItem(triggerItem)

        statusMenu.addItem(.separator())

        let studioItem = NSMenuItem(title: "Open TouchDeck Studio…", action: #selector(openStudioAction), keyEquivalent: ",")
        studioItem.target = self
        statusMenu.addItem(studioItem)

        pauseItem = NSMenuItem(title: "Pause TouchDeck", action: #selector(togglePauseAction), keyEquivalent: "")
        pauseItem.target = self
        statusMenu.addItem(pauseItem)

        statusMenu.addItem(.separator())

        let permItem = NSMenuItem(title: "Accessibility Settings…", action: #selector(openAccessibilityAction), keyEquivalent: "")
        permItem.target = self
        statusMenu.addItem(permItem)

        let reconnectItem = NSMenuItem(title: "Reconnect Trackpad", action: #selector(reconnectAction), keyEquivalent: "")
        reconnectItem.target = self
        statusMenu.addItem(reconnectItem)

        statusMenu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit TouchDeck", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        statusMenu.addItem(quitItem)

        statusItem.menu = statusMenu
    }

    private func refreshMenuState() {
        triggerItem?.title = "Hold \(state.config.triggerModifier.title)"
        pinItem?.title = state.isPinnedOverlay ? "Unpin Floating Overlay" : "Pin Interactive Overlay"
        pauseItem?.title = state.isPaused ? "Resume TouchDeck" : "Pause TouchDeck"
        if let btn = statusItem?.button {
            btn.appearsDisabled = state.isPaused
        }
    }

    // MARK: - Studio Window

    public func openStudio() {
        if studioWindow == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 880, height: 630),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            win.title = "TouchDeck Studio"
            win.center()
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.contentView = NSHostingView(rootView: StudioWindowView(state: state))
            studioWindow = win
        }

        NSApp.setActivationPolicy(.regular)
        studioWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        refreshMenuState()
    }

    public func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === studioWindow {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    // MARK: - Actions

    @objc private func openStudioAction() {
        openStudio()
    }

    @objc private func togglePinAction() {
        state.togglePinnedOverlay()
        refreshMenuState()
    }

    @objc private func togglePauseAction() {
        state.togglePaused()
        refreshMenuState()
    }

    @objc private func openAccessibilityAction() {
        ModifierMonitor.promptForAccessibility()
        ModifierMonitor.openAccessibilitySettings()
    }

    @objc private func reconnectAction() {
        state.reconnectTrackpad()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }
}

@main
enum TouchDeckMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
