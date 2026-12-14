import AppKit
import SwiftUI

enum NotchTab: String, CaseIterable {
    case home, wallpaper

    var title: String { self == .home ? "Home" : "Wallpaper" }
    var symbol: String { self == .home ? "house.fill" : "play.rectangle.fill" }
}

final class NotchState: ObservableObject {
    @Published var isExpanded = false
    @Published var isPinned = false
    @Published var tab: NotchTab = .home
    @Published var collapsedSize = CGSize(width: 180, height: 24)
    @Published var expandedSize = CGSize(width: 470, height: 184)
    @Published var hardwareNotchWidth: CGFloat = 0
    @Published var showCollapsed = true
}

enum NotchGeometry {
    /// Size of the physical notch, or nil on Macs without one (every Mac that can run Big Sur).
    static func hardwareNotchSize(for screen: NSScreen) -> CGSize? {
        #if compiler(>=5.5)
        if #available(macOS 12.0, *) {
            let top = screen.safeAreaInsets.top
            if top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
                return CGSize(width: screen.frame.width - left.width - right.width, height: top)
            }
        }
        #endif
        return nil
    }

    static func targetScreen() -> NSScreen? {
        NSScreen.screens.first(where: { hardwareNotchSize(for: $0) != nil }) ?? NSScreen.screens.first
    }

    /// Frame of the given size, centred and flush with the top edge of the screen.
    static func frame(size: CGSize, on screen: NSScreen) -> NSRect {
        NSRect(x: screen.frame.midX - size.width / 2,
               y: screen.frame.maxY - size.height,
               width: size.width,
               height: size.height)
    }
}

/// A notch shape: square top edge (merges with the screen bezel), rounded bottom corners.
struct NotchShape: Shape {
    var bottomRadius: CGFloat

    var animatableData: CGFloat {
        get { bottomRadius }
        set { bottomRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let r = max(0, min(bottomRadius, rect.height / 2, rect.width / 2))
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
                 tangent2End: CGPoint(x: rect.maxX - r, y: rect.maxY),
                 radius: r)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
                 tangent2End: CGPoint(x: rect.minX, y: rect.maxY - r),
                 radius: r)
        p.closeSubpath()
        return p
    }
}

final class NotchPanel: NSPanel {
    init(frame: NSRect) {
        super.init(contentRect: frame,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Allow the panel to sit over the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Owns the notch panel and drives expand / collapse from global mouse movement.
final class NotchController {
    let state = NotchState()

    private var panel: NotchPanel!
    private var screen: NSScreen = NSScreen.screens.first ?? NSScreen.main!
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var pendingWork: DispatchWorkItem?
    private var shrinkWork: DispatchWorkItem?

    private var collapsedFrame: NSRect { NotchGeometry.frame(size: state.collapsedSize, on: screen) }
    private var expandedFrame: NSRect { NotchGeometry.frame(size: state.expandedSize, on: screen) }

    // MARK: Lifecycle

    func start() {
        state.showCollapsed = UserDefaults.standard.object(forKey: "showVirtualNotch") as? Bool ?? true
        refreshGeometry()

        panel = NotchPanel(frame: collapsedFrame)
        let host = NSHostingView(rootView: NotchView(state: state))
        host.frame = NSRect(origin: .zero, size: collapsedFrame.size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()

        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
            self?.handleMouse()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handleMouse()
            return event
        }

        NotificationCenter.default.addObserver(self,
                                               selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
    }

    func setShowVirtualNotch(_ on: Bool) {
        state.showCollapsed = on
        UserDefaults.standard.set(on, forKey: "showVirtualNotch")
    }

    /// Opens the notch on a tab and keeps it open for a few seconds (used by the menu bar item).
    func reveal(tab: NotchTab, holdFor seconds: TimeInterval = 5) {
        state.tab = tab
        state.isPinned = true
        expand()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            self?.state.isPinned = false
        }
    }

    // MARK: Geometry

    @objc private func screensChanged() {
        refreshGeometry()
        let frame = state.isExpanded ? expandedFrame : collapsedFrame
        panel.setFrame(frame, display: true)
    }

    private func refreshGeometry() {
        guard let target = NotchGeometry.targetScreen() else { return }
        screen = target

        if let notch = NotchGeometry.hardwareNotchSize(for: target) {
            state.hardwareNotchWidth = notch.width
            state.collapsedSize = notch
        } else {
            let menuBarHeight = target.frame.maxY - target.visibleFrame.maxY
            state.hardwareNotchWidth = 0
            state.collapsedSize = CGSize(width: 180, height: menuBarHeight > 0 ? menuBarHeight : 24)
        }
        state.expandedSize = CGSize(width: max(470, state.collapsedSize.width + 220), height: 184)
    }

    // MARK: Hover handling

    private func handleMouse() {
        let location = NSEvent.mouseLocation

        if state.isExpanded {
            if state.isPinned { cancelPending(); return }
            let keep = expandedFrame.insetBy(dx: -12, dy: -12)
            if keep.contains(location) { cancelPending() } else { schedule(0.3) { [weak self] in self?.collapse() } }
        } else {
            let base = collapsedFrame
            // Extend upward so the very top pixel row of the screen counts as inside.
            let hot = NSRect(x: base.minX - 6, y: base.minY - 4, width: base.width + 12, height: base.height + 8)
            if hot.contains(location) { schedule(0.1) { [weak self] in self?.expand() } } else { cancelPending() }
        }
    }

    private func schedule(_ delay: TimeInterval, _ action: @escaping () -> Void) {
        guard pendingWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.pendingWork = nil
            action()
        }
        pendingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelPending() {
        pendingWork?.cancel()
        pendingWork = nil
    }

    // MARK: Expand / collapse

    private func expand() {
        guard !state.isExpanded else { return }
        shrinkWork?.cancel()
        // Grow the (transparent) window first, then let SwiftUI animate the shape inside it.
        panel.setFrame(expandedFrame, display: true)
        panel.ignoresMouseEvents = false
        state.isExpanded = true
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    private func collapse() {
        guard state.isExpanded else { return }
        state.isExpanded = false
        panel.ignoresMouseEvents = true

        // Shrink the window only after the shape has finished animating.
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, !self.state.isExpanded else { return }
            self.panel.setFrame(self.collapsedFrame, display: true)
        }
        shrinkWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }
}
