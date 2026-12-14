import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let notch = NotchController()
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        notch.start()
        WallpaperEngine.shared.restoreLast()
        setUpStatusItem()
    }

    // MARK: Status item

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            if let image = NSImage(systemSymbolName: "play.rectangle.fill", accessibilityDescription: "Dynamic Notch") {
                button.image = image
            } else {
                button.title = "DN"
            }
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let engine = WallpaperEngine.shared
        let hasWallpaper = engine.current != nil

        menu.addItem(item("Open Wallpaper Library", #selector(openLibrary)))
        menu.addItem(item("Add Video Wallpaper…", #selector(addVideo)))
        menu.addItem(.separator())
        menu.addItem(item(engine.userPaused ? "Resume Wallpaper" : "Pause Wallpaper",
                          #selector(togglePause), enabled: hasWallpaper))
        menu.addItem(item("Mute Wallpaper", #selector(toggleMute), on: engine.isMuted))
        menu.addItem(item("Pause on Battery Power", #selector(toggleBattery), on: engine.pauseOnBattery))
        menu.addItem(item("Stop Live Wallpaper", #selector(stopWallpaper), enabled: hasWallpaper))
        menu.addItem(.separator())
        menu.addItem(item("Show Notch When Collapsed", #selector(toggleVirtualNotch), on: notch.state.showCollapsed))
        menu.addItem(.separator())
        menu.addItem(item("Quit Dynamic Notch", #selector(quit)))
    }

    private func item(_ title: String, _ action: Selector, on: Bool = false, enabled: Bool = true) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: "")
        menuItem.target = self
        menuItem.state = on ? .on : .off
        menuItem.isEnabled = enabled
        return menuItem
    }

    // MARK: Actions

    @objc private func openLibrary() { notch.reveal(tab: .wallpaper) }

    @objc private func addVideo() {
        notch.state.isPinned = true
        WallpaperStore.shared.presentImportPanel { [weak self] in self?.notch.state.isPinned = false }
    }

    @objc private func togglePause() { WallpaperEngine.shared.togglePause() }
    @objc private func toggleMute() { WallpaperEngine.shared.isMuted.toggle() }
    @objc private func toggleBattery() { WallpaperEngine.shared.pauseOnBattery.toggle() }
    @objc private func stopWallpaper() { WallpaperEngine.shared.stop() }
    @objc private func toggleVirtualNotch() { notch.setShowVirtualNotch(!notch.state.showCollapsed) }
    @objc private func quit() { NSApp.terminate(nil) }
}
