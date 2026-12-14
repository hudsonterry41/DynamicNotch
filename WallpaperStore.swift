import AppKit
import AVFoundation

struct LiveWallpaper: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var path: String

    var url: URL { URL(fileURLWithPath: path) }
}

/// Persists the user's list of video wallpapers in UserDefaults.
final class WallpaperStore: ObservableObject {
    static let shared = WallpaperStore()

    @Published private(set) var items: [LiveWallpaper] = []

    private let defaultsKey = "wallpaperLibrary"
    private var importPanel: NSOpenPanel?

    private init() { load() }

    // MARK: Library

    func add(urls: [URL]) {
        for url in urls where !items.contains(where: { $0.path == url.path }) {
            let name = url.deletingPathExtension().lastPathComponent
            items.append(LiveWallpaper(name: name, path: url.path))
        }
        save()
    }

    func remove(_ item: LiveWallpaper) {
        if WallpaperEngine.shared.current?.id == item.id {
            WallpaperEngine.shared.stop()
        }
        items.removeAll { $0.id == item.id }
        save()
    }

    /// Shows a file picker. `onFinish` runs after it closes (used to un-pin the notch).
    func presentImportPanel(onFinish: @escaping () -> Void = {}) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowedFileTypes = ["mp4", "mov", "m4v"]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "Choose video files to use as live wallpapers"
        importPanel = panel
        panel.begin { [weak self] response in
            if response == .OK { self?.add(urls: panel.urls) }
            self?.importPanel = nil
            onFinish()
        }
    }

    // MARK: Persistence

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([LiveWallpaper].self, from: data)
        else { return }
        items = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}

/// Generates and caches a poster frame for a video.
final class ThumbnailLoader: ObservableObject {
    private static let cache = NSCache<NSString, NSImage>()

    @Published var image: NSImage?

    init(url: URL) {
        let key = url.path as NSString
        if let cached = ThumbnailLoader.cache.object(forKey: key) {
            image = cached
            return
        }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 320, height: 180)

            let times = [CMTime(seconds: 1, preferredTimescale: 600), .zero]
            for time in times {
                if let cg = try? generator.copyCGImage(at: time, actualTime: nil) {
                    let img = NSImage(cgImage: cg, size: .zero)
                    ThumbnailLoader.cache.setObject(img, forKey: key)
                    DispatchQueue.main.async { self?.image = img }
                    return
                }
            }
        }
    }
}
