import AppKit
import SwiftUI

@main
struct NotchQuranEntry {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appState: AppState!
    private var notchPanelController: NotchPanelController!
    private var expandedWindowController: ExpandedWindowController!
    private var hotkeyManager: GlobalHotkeyManager!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure a newly launched build cleanly replaces any lingering older background instance
        if let bundleID = Bundle.main.bundleIdentifier {
            let currentPID = ProcessInfo.processInfo.processIdentifier
            for existing in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            where existing.processIdentifier != currentPID {
                existing.terminate()
            }
        }

        // LSUIElement-equivalent accessory policy (lives in the notch, no Dock icon)
        NSApp.setActivationPolicy(.accessory)

        Theme.registerBundledFonts()
        applyAppIconIfPresent()

        appState = AppState()
        notchPanelController = NotchPanelController(appState: appState)
        expandedWindowController = ExpandedWindowController(appState: appState)
        hotkeyManager = GlobalHotkeyManager()

        appState.onToggleExpandedWindow = { [weak self] in
            self?.expandedWindowController.toggleWindow()
        }
        appState.onHotkeyChanged = { [weak self] newBinding in
            self?.hotkeyManager.register(binding: newBinding)
        }

        hotkeyManager.onHotKeyTriggered = { [weak self] in
            self?.notchPanelController.toggleViaShortcut()
        }
        hotkeyManager.onEscapeTriggered = { [weak self] in
            self?.notchPanelController.dismissIfShortcutOpen()
        }
        hotkeyManager.register(binding: appState.hotkeyBinding)

        notchPanelController.show()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func applyAppIconIfPresent() {
        let bundles: [Bundle] = [Bundle.main, Bundle.module]
        for bundle in bundles {
            if let url = bundle.url(forResource: "AppIcon", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                NSApp.applicationIconImage = image
                return
            }
        }
    }
}
