import AppKit
import SwiftUI

/// Native resizable macOS desktop window popped out from the Notch drawer.
/// Closing this window keeps audio playback alive seamlessly in the notch.
@MainActor
final class ExpandedWindowController: NSObject, NSWindowDelegate {
    private let appState: AppState
    private var window: NSWindow?
    private let frameDefaultsKey = "notchQuran.expandedWindowFrame"

    init(appState: AppState) {
        self.appState = appState
        super.init()
    }

    func toggleWindow() {
        if let window, window.isVisible {
            closeWindow()
        } else {
            openWindow()
        }
    }

    func openWindow() {
        NSApp.setActivationPolicy(.regular)

        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            appState.isExpandedWindowOpen = true
            return
        }

        let initialFrame = loadSavedFrame() ?? defaultFrame()
        let win = NSWindow(
            contentRect: initialFrame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "Notch Quran"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.toolbarStyle = .unifiedCompact
        win.isMovableByWindowBackground = true
        win.backgroundColor = Theme.nsWindowBackground
        win.appearance = NSAppearance(named: .darkAqua)
        win.minSize = NSSize(width: 620, height: 440)
        win.isReleasedWhenClosed = false
        win.delegate = self

        let contentView = LanternQuranView(
            appState: appState,
            dataStore: appState.dataStore,
            audioPlayer: appState.audioPlayer,
            isExpandedWindow: true,
            onExpandOrCollapseWindow: { [weak self] in
                self?.closeWindow()
            }
        )
        win.contentView = NSHostingView(rootView: contentView)
        win.setFrame(initialFrame, display: true)
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.window = win
        appState.isExpandedWindowOpen = true
    }

    func closeWindow() {
        saveFrame()
        window?.orderOut(nil)
        appState.isExpandedWindowOpen = false
        NSApp.setActivationPolicy(.accessory)
    }

    // MARK: - NSWindowDelegate
    func windowDidResize(_ notification: Notification) {
        saveFrame()
    }

    func windowDidMove(_ notification: Notification) {
        saveFrame()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        closeWindow()
        return false
    }

    private func defaultFrame() -> NSRect {
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let width: CGFloat = min(780, screenFrame.width * 0.82)
        let height: CGFloat = min(560, screenFrame.height * 0.80)
        return NSRect(
            x: screenFrame.midX - width * 0.5,
            y: screenFrame.midY - height * 0.5,
            width: width,
            height: height
        )
    }

    private func saveFrame() {
        guard let window else { return }
        UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: frameDefaultsKey)
    }

    private func loadSavedFrame() -> NSRect? {
        guard let str = UserDefaults.standard.string(forKey: frameDefaultsKey) else { return nil }
        let rect = NSRectFromString(str)
        guard rect.width >= 620, rect.height >= 440 else { return nil }
        return rect
    }
}
