import AppKit
import Combine
import SwiftUI

struct NotchGeometry: Equatable {
    let screenFrame: NSRect
    let notchCenterX: CGFloat
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let isNotchScreen: Bool

    static func current(for screen: NSScreen? = nil) -> NotchGeometry {
        let targetScreen = screen
            ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let scr = targetScreen else {
            return NotchGeometry(
                screenFrame: NSRect(x: 0, y: 0, width: 1440, height: 900),
                notchCenterX: 720,
                notchWidth: 180,
                notchHeight: 32,
                isNotchScreen: false
            )
        }

        if let leftArea = scr.auxiliaryTopLeftArea,
           let rightArea = scr.auxiliaryTopRightArea,
           rightArea.minX > leftArea.maxX,
           scr.safeAreaInsets.top > 0 {
            let width = rightArea.minX - leftArea.maxX
            let centerX = (leftArea.maxX + rightArea.minX) * 0.5
            return NotchGeometry(
                screenFrame: scr.frame,
                notchCenterX: centerX,
                notchWidth: width,
                notchHeight: scr.safeAreaInsets.top,
                isNotchScreen: true
            )
        }

        return NotchGeometry(
            screenFrame: scr.frame,
            notchCenterX: scr.frame.midX,
            notchWidth: 164,
            notchHeight: 28,
            isNotchScreen: false
        )
    }
}

/// Borderless panel subclass allowing text input inside search fields when clicked.
final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Custom NSHostingView that passes clicks outside the active visible notch/drawer rect
/// directly through to the macOS menu bar or underlying windows.
final class PassThroughNotchHostingView<Content: View>: NSHostingView<Content> {
    var activeHitRectProvider: (() -> NSRect)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        if let rect = activeHitRectProvider?(), !rect.contains(point) {
            return nil
        }
        return super.hitTest(point)
    }
}

@MainActor
final class NotchPanelController {
    private let appState: AppState
    private var panel: NotchPanel!
    private var hostingView: PassThroughNotchHostingView<NotchRootView>!
    private var geometry: NotchGeometry
    private var cancellables = Set<AnyCancellable>()

    private var hoverIntentTimer: Timer?
    private var hoverGraceTimer: Timer?
    private var collapseFrameWorkItem: DispatchWorkItem?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?

    // Generous clear shadow padding so SwiftUI drop shadows never clip against the NSPanel edges
    private let shadowMarginX: CGFloat = 44
    private let shadowMarginBottom: CGFloat = 48

    init(appState: AppState) {
        self.appState = appState
        self.geometry = NotchGeometry.current()
        setupPanel()
        setupObservers()
        setupMouseMonitors()
        updatePanelGeometry(isOpen: false)
    }

    deinit {
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        hoverIntentTimer?.invalidate()
        hoverGraceTimer?.invalidate()
        collapseFrameWorkItem?.cancel()
    }

    func show() {
        panel.orderFrontRegardless()
    }

    // MARK: - Trigger B: Shortcut Toggle & Esc
    func toggleViaShortcut() {
        cancelTimers()
        if appState.isDrawerOpen {
            appState.openTrigger = .none
        } else {
            refreshGeometryForActiveScreen()
            updatePanelGeometry(isOpen: true)
            appState.openTrigger = .shortcut
            panel.orderFrontRegardless()
        }
    }

    func dismissIfShortcutOpen() {
        guard appState.openTrigger == .shortcut else { return }
        cancelTimers()
        appState.openTrigger = .none
    }

    private func setupPanel() {
        let initialRect = collapsedPanelFrame(for: geometry)
        panel = NotchPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .mainMenu + 3
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        panel.isMovableByWindowBackground = false
        panel.becomesKeyOnlyIfNeeded = true

        let rootView = NotchRootView(appState: appState, geometry: geometry)
        hostingView = PassThroughNotchHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.frame = NSRect(origin: .zero, size: initialRect.size)
        hostingView.autoresizingMask = [.width, .height]
        hostingView.activeHitRectProvider = { [weak self] in
            self?.currentInteractiveLocalRect() ?? .zero
        }
        panel.contentView = hostingView
    }

    private func setupObservers() {
        appState.$openTrigger
            .receive(on: RunLoop.main)
            .sink { [weak self] trigger in
                guard let self else { return }
                self.collapseFrameWorkItem?.cancel()
                if trigger != .none {
                    self.updatePanelGeometry(isOpen: true)
                } else {
                    let work = DispatchWorkItem { [weak self] in
                        guard let self, !self.appState.isDrawerOpen else { return }
                        self.updatePanelGeometry(isOpen: false)
                    }
                    self.collapseFrameWorkItem = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: work)
                }
            }
            .store(in: &cancellables)

        appState.$isPlaying
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if !self.appState.isDrawerOpen {
                    self.updatePanelGeometry(isOpen: false)
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshGeometryForActiveScreen()
            }
            .store(in: &cancellables)
    }

    private func refreshGeometryForActiveScreen() {
        let updated = NotchGeometry.current()
        if updated != geometry {
            geometry = updated
            hostingView.rootView = NotchRootView(appState: appState, geometry: geometry)
            updatePanelGeometry(isOpen: appState.isDrawerOpen)
        }
    }

    private func expandedPanelFrame(for geom: NotchGeometry) -> NSRect {
        let width = max(NotchRootView.drawerWidth, NotchRootView.wingWidth * 2 + geom.notchWidth) + shadowMarginX * 2
        let height = NotchRootView.drawerTotalHeight(for: geom) + shadowMarginBottom
        let originX = round(geom.notchCenterX - width * 0.5)
        let originY = geom.screenFrame.maxY - height
        return NSRect(x: originX, y: originY, width: width, height: height)
    }

    private func collapsedPanelFrame(for geom: NotchGeometry) -> NSRect {
        let contentWidth = appState.isPlaying
            ? (NotchRootView.wingWidth * 2 + geom.notchWidth)
            : max(geom.notchWidth + 24, 150)
        let width = contentWidth + 16
        let height = geom.notchHeight + 20
        let originX = round(geom.notchCenterX - width * 0.5)
        let originY = geom.screenFrame.maxY - height
        return NSRect(x: originX, y: originY, width: width, height: height)
    }

    private func updatePanelGeometry(isOpen: Bool) {
        let frame = isOpen ? expandedPanelFrame(for: geometry) : collapsedPanelFrame(for: geometry)
        if panel.frame != frame {
            panel.setFrame(frame, display: true, animate: false)
        }
        if isOpen {
            panel.orderFrontRegardless()
        }
    }

    /// Returns the active interactive rect inside `hostingView` coordinates so clicks outside
    /// the visible pill / drawer pass right through to the menu bar and apps below.
    private func currentInteractiveLocalRect() -> NSRect {
        let bounds = hostingView.bounds
        let midX = bounds.midX
        let maxY = bounds.maxY

        if appState.isDrawerOpen {
            let w = NotchRootView.drawerWidth
            let h = NotchRootView.drawerTotalHeight(for: geometry)
            return NSRect(x: midX - w * 0.5, y: maxY - h, width: w, height: h)
        } else if appState.isPlaying {
            let w = NotchRootView.wingWidth * 2 + geometry.notchWidth
            let h = geometry.notchHeight + 4
            return NSRect(x: midX - w * 0.5, y: maxY - h, width: w, height: h)
        } else {
            let w = max(geometry.notchWidth + 16, 120)
            let h = (geometry.isNotchScreen ? geometry.notchHeight : 14) + 14
            return NSRect(x: midX - w * 0.5, y: maxY - h, width: w, height: h)
        }
    }

    private func hoverTriggerScreenRect() -> NSRect {
        let collapsedWidth = appState.isPlaying
            ? (NotchRootView.wingWidth * 2 + geometry.notchWidth)
            : max(geometry.notchWidth + 20, 140)
        let triggerHeight = geometry.notchHeight + 14
        return NSRect(
            x: geometry.notchCenterX - collapsedWidth * 0.5,
            y: geometry.screenFrame.maxY - triggerHeight,
            width: collapsedWidth,
            height: triggerHeight
        )
    }

    private func drawerScreenRect() -> NSRect {
        let w = NotchRootView.drawerWidth
        let h = NotchRootView.drawerTotalHeight(for: geometry)
        return NSRect(
            x: geometry.notchCenterX - w * 0.5,
            y: geometry.screenFrame.maxY - h,
            width: w,
            height: h
        ).insetBy(dx: -8, dy: -8)
    }

    // MARK: - Trigger A: Context-Aware Mouse Hover State Machine
    private func setupMouseMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            Task { @MainActor in
                self?.handleMouseMoved()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            Task { @MainActor in
                self?.handleMouseMoved()
            }
            return event
        }
    }

    private func handleMouseMoved() {
        let mouse = NSEvent.mouseLocation

        if !appState.isDrawerOpen {
            if let screenUnderCursor = NSScreen.screens.first(where: { $0.frame.contains(mouse) }),
               screenUnderCursor.frame != geometry.screenFrame {
                geometry = NotchGeometry.current(for: screenUnderCursor)
                hostingView.rootView = NotchRootView(appState: appState, geometry: geometry)
                updatePanelGeometry(isOpen: false)
            }

            guard appState.openOnHoverEnabled else {
                hoverIntentTimer?.invalidate()
                hoverIntentTimer = nil
                return
            }

            if hoverTriggerScreenRect().contains(mouse) {
                if hoverIntentTimer == nil {
                    hoverIntentTimer = Timer.scheduledTimer(withTimeInterval: 0.20, repeats: false) { [weak self] _ in
                        Task { @MainActor in
                            guard let self else { return }
                            self.hoverIntentTimer = nil
                            if self.appState.openOnHoverEnabled
                                && !self.appState.isDrawerOpen
                                && self.hoverTriggerScreenRect().contains(NSEvent.mouseLocation) {
                                self.updatePanelGeometry(isOpen: true)
                                self.appState.openTrigger = .hover
                            }
                        }
                    }
                }
            } else {
                hoverIntentTimer?.invalidate()
                hoverIntentTimer = nil
            }
        } else if appState.openTrigger == .hover {
            if drawerScreenRect().contains(mouse) || NSApp.modalWindow != nil {
                hoverGraceTimer?.invalidate()
                hoverGraceTimer = nil
            } else if hoverGraceTimer == nil {
                hoverGraceTimer = Timer.scheduledTimer(withTimeInterval: 0.40, repeats: false) { [weak self] _ in
                    Task { @MainActor in
                        guard let self else { return }
                        self.hoverGraceTimer = nil
                        if self.appState.openTrigger == .hover
                            && NSApp.modalWindow == nil
                            && !self.drawerScreenRect().contains(NSEvent.mouseLocation) {
                            self.appState.openTrigger = .none
                        }
                    }
                }
            }
        }
    }

    private func cancelTimers() {
        hoverIntentTimer?.invalidate()
        hoverIntentTimer = nil
        hoverGraceTimer?.invalidate()
        hoverGraceTimer = nil
        collapseFrameWorkItem?.cancel()
    }
}
