import SwiftUI
import AppKit

struct NotchView: View {
    @ObservedObject var state: NotchState

    private var size: CGSize { state.isExpanded ? state.expandedSize : state.collapsedSize }
    private var isVisible: Bool { state.isExpanded || state.showCollapsed || state.hardwareNotchWidth > 0 }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black
            ExpandedContent(state: state)
                .frame(width: state.expandedSize.width, height: state.expandedSize.height, alignment: .top)
                .opacity(state.isExpanded ? 1 : 0)
                .allowsHitTesting(state.isExpanded)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(NotchShape(bottomRadius: state.isExpanded ? 26 : 9))
        .opacity(isVisible ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: state.isExpanded)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }
}

// MARK: - Expanded layout

struct ExpandedContent: View {
    @ObservedObject var state: NotchState
    @ObservedObject private var power = PowerMonitor.shared

    var body: some View {
        VStack(spacing: 0) {
            // Top row sits level with the notch; the spacer keeps clear of the physical cut-out.
            HStack(spacing: 6) {
                ForEach(NotchTab.allCases, id: \.self) { tab in
                    TabButton(tab: tab, isSelected: state.tab == tab) { state.tab = tab }
                }
                Spacer(minLength: state.hardwareNotchWidth)
                if power.hasBattery {
                    BatteryBadge(level: power.level, isCharging: power.isCharging)
                }
            }
            .padding(.horizontal, 24)
            .frame(height: state.collapsedSize.height)

            Group {
                switch state.tab {
                case .home: HomeTab()
                case .wallpaper: WallpaperTab(state: state)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct TabButton: View {
    let tab: NotchTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: tab.symbol).font(.system(size: 10, weight: .semibold))
                if isSelected { Text(tab.title).font(.system(size: 11, weight: .semibold)) }
            }
            .foregroundColor(isSelected ? Color.white : Color.white.opacity(0.55))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(isSelected ? Color.white.opacity(0.16) : Color.clear))
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct BatteryBadge: View {
    let level: Int
    let isCharging: Bool

    var body: some View {
        HStack(spacing: 3) {
            if isCharging {
                Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundColor(.green)
            }
            Text("\(level)%").font(.system(size: 11, weight: .semibold)).foregroundColor(Color.white.opacity(0.85))
            Image(systemName: "battery.100").font(.system(size: 12)).foregroundColor(level <= 20 && !isCharging ? .red : Color.white.opacity(0.85))
        }
    }
}

// MARK: - Home

struct HomeTab: View {
    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date(), style: .time)
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                Text(Date(), style: .date)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.6))
            }
            Spacer()
            WallpaperMiniCard()
        }
    }
}

struct WallpaperMiniCard: View {
    @ObservedObject private var engine = WallpaperEngine.shared

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(engine.current == nil ? "No live wallpaper" : "Live wallpaper")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.5))
                Text(engine.current?.name ?? "Pick one in Wallpaper")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .frame(maxWidth: 130, alignment: .trailing)
            }
            if engine.current != nil {
                IconButton(symbol: engine.userPaused ? "play.fill" : "pause.fill") { engine.togglePause() }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.08)))
    }
}

// MARK: - Wallpaper tab

struct WallpaperTab: View {
    @ObservedObject var state: NotchState
    @ObservedObject private var store = WallpaperStore.shared
    @ObservedObject private var engine = WallpaperEngine.shared

    var body: some View {
        HStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    addTile
                    ForEach(store.items) { item in
                        WallpaperTile(item: item, isActive: engine.current?.id == item.id)
                            .onTapGesture { engine.apply(item) }
                            .contextMenu {
                                Button("Remove from Library") { store.remove(item) }
                            }
                    }
                }
                .padding(.vertical, 2)
            }

            VStack(spacing: 8) {
                IconButton(symbol: engine.userPaused ? "play.fill" : "pause.fill", enabled: engine.current != nil) {
                    engine.togglePause()
                }
                IconButton(symbol: engine.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill") {
                    engine.isMuted.toggle()
                }
                IconButton(symbol: "stop.fill", enabled: engine.current != nil) {
                    engine.stop()
                }
            }
        }
    }

    private var addTile: some View {
        Button(action: {
            state.isPinned = true
            store.presentImportPanel { state.isPinned = false }
        }) {
            VStack(spacing: 4) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4]))
                    Image(systemName: "plus").font(.system(size: 14, weight: .semibold)).foregroundColor(.white)
                }
                .frame(width: 92, height: 52)
                Text(store.items.isEmpty ? "Add video" : "Add")
                    .font(.system(size: 10))
                    .foregroundColor(Color.white.opacity(0.6))
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct WallpaperTile: View {
    let item: LiveWallpaper
    let isActive: Bool
    @StateObject private var thumbnail: ThumbnailLoader

    init(item: LiveWallpaper, isActive: Bool) {
        self.item = item
        self.isActive = isActive
        _thumbnail = StateObject(wrappedValue: ThumbnailLoader(url: item.url))
    }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Color.white.opacity(0.08)
                if let image = thumbnail.image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
            }
            .frame(width: 92, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isActive ? Color.accentColor : Color.clear, lineWidth: 2)
            )
            Text(item.name)
                .font(.system(size: 10))
                .foregroundColor(isActive ? Color.white : Color.white.opacity(0.6))
                .lineLimit(1)
                .frame(width: 92)
        }
    }
}

struct IconButton: View {
    let symbol: String
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.white.opacity(0.14)))
        }
        .buttonStyle(PlainButtonStyle())
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
    }
}
