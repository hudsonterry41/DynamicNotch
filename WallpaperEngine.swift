import AppKit
import AVFoundation
import Combine

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

/// Hosts an AVPlayerLayer that always matches the view's size.
private final class PlayerHostView: NSView {
    let playerLayer = AVPlayerLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        playerLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) { fatalError("not supported") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }
}

/// A borderless window sitting just above the system wallpaper and below the desktop icons.
final class WallpaperWindow: NSWindow {
    private let host: PlayerHostView

    var playerLayer: AVPlayerLayer { host.playerLayer }

    init(screen: NSScreen) {
        host = PlayerHostView(frame: NSRect(origin: .zero, size: screen.frame.size))
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        host.autoresizingMask = [.width, .height]
        contentView = host
        isReleasedWhenClosed = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        ignoresMouseEvents = true
        isOpaque = true
        hasShadow = false
        backgroundColor = .black
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Plays one looping video on every connected display and pauses it whenever it can't be seen.
final class WallpaperEngine: ObservableObject {
    static let shared = WallpaperEngine()

    @Published private(set) var current: LiveWallpaper?
    @Published private(set) var userPaused = false
    @Published private(set) var isPlaying = false

    @Published var isMuted: Bool = UserDefaults.standard.object(forKey: "wallpaperMuted") as? Bool ?? true {
        didSet {
            player?.isMuted = isMuted
            UserDefaults.standard.set(isMuted, forKey: "wallpaperMuted")
        }
    }

    @Published var pauseOnBattery: Bool = UserDefaults.standard.object(forKey: "pauseOnBattery") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(pauseOnBattery, forKey: "pauseOnBattery")
            updatePlayback()
        }
    }

    private let activeKey = "activeWallpaperID"
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var windows: [CGDirectDisplayID: WallpaperWindow] = [:]

    private var screensAsleep = false
    private var sessionInactive = false
    private var occlusionVisible = true
    private var bag = Set<AnyCancellable>()

    private init() { observeSystem() }

    // MARK: Public API

    func restoreLast() {
        guard let string = UserDefaults.standard.string(forKey: activeKey),
              let id = UUID(uuidString: string),
              let item = WallpaperStore.shared.items.first(where: { $0.id == id })
        else { return }
        apply(item)
    }

    func apply(_ wallpaper: LiveWallpaper) {
        tearDown()
        guard FileManager.default.fileExists(atPath: wallpaper.path) else { return }

        let queue = AVQueuePlayer()
        queue.isMuted = isMuted
        queue.preventsDisplaySleepDuringVideoPlayback = false
        queue.actionAtItemEnd = .none
        looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: wallpaper.url))
        player = queue
        current = wallpaper
        userPaused = false
        occlusionVisible = true
        UserDefaults.standard.set(wallpaper.id.uuidString, forKey: activeKey)

        rebuildWindows()
        updatePlayback()
    }

    func stop() {
        tearDown()
        UserDefaults.standard.removeObject(forKey: activeKey)
    }

    func togglePause() {
        guard player != nil else { return }
        userPaused.toggle()
        updatePlayback()
    }

    // MARK: Internals

    private func tearDown() {
        looper?.disableLooping()
        looper = nil
        player?.pause()
        for window in windows.values {
            window.playerLayer.player = nil
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        player = nil
        current = nil
        isPlaying = false
    }

    private func rebuildWindows() {
        guard let player = player else { return }
        let screens = NSScreen.screens
        let liveIDs = Set(screens.map { $0.displayID })

        for (id, window) in Array(windows) where !liveIDs.contains(id) {
            window.playerLayer.player = nil
            window.orderOut(nil)
            window.close()
            windows[id] = nil
        }

        for screen in screens {
            let id = screen.displayID
            if let existing = windows[id] {
                existing.setFrame(screen.frame, display: true)
            } else {
                let window = WallpaperWindow(screen: screen)
                window.playerLayer.player = player
                window.orderFrontRegardless()
                windows[id] = window
            }
        }
    }

    private func updatePlayback() {
        guard let player = player else {
            isPlaying = false
            return
        }
        let onBatteryBlock = pauseOnBattery && PowerMonitor.shared.onBattery
        let blocked = userPaused || screensAsleep || sessionInactive || !occlusionVisible || onBatteryBlock
        if blocked { player.pause() } else { player.play() }
        isPlaying = !blocked
    }

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screensAsleep = true
            self?.updatePlayback()
        }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screensAsleep = false
            self?.updatePlayback()
        }
        workspace.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sessionInactive = true
            self?.updatePlayback()
        }
        workspace.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sessionInactive = false
            self?.updatePlayback()
        }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.rebuildWindows()
        }

        // Pause when the desktop is completely covered (full-screen apps, maximised windows).
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak self] note in
            guard let self = self, note.object is WallpaperWindow else { return }
            self.occlusionVisible = self.windows.values.contains { $0.occlusionState.contains(.visible) }
            self.updatePlayback()
        }

        PowerMonitor.shared.$onBattery
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updatePlayback() }
            .store(in: &bag)
    }
}
