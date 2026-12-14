# Dynamic Notch

A Dynamic-Island-style notch for macOS Big Sur (11.0+) with **live video wallpapers**.

## Build

Requires Xcode 12.5 or later (13.2.1 is the newest that runs on Big Sur) or the matching Command Line Tools.

```bash
cd DynamicNotch
chmod +x build.sh
./build.sh
open "build/Dynamic Notch.app"
```

Alternative: create a new macOS App project in Xcode (SwiftUI/AppKit, deployment target 11.0), delete the template files, drag in everything from `Sources/DynamicNotch/` (keep `main.swift`), and set `Application is agent (UIElement)` to YES in the Info tab.

## Package as .dmg / .pkg

```bash
./package.sh
```

Creates `dist/DynamicNotch-1.0.dmg` (drag to Applications) and `dist/DynamicNotch-1.0.pkg` (installer to /Applications). Both are ad-hoc signed. For distribution to other Macs, sign with a Developer ID certificate and notarize; otherwise they'll need to right-click > Open the first time.

## Build without Xcode (GitHub Actions)

1. Create a new GitHub repository and push this folder to it (the `.github/workflows/build.yml` file must be included).
2. Open the repo's **Actions** tab. The *Build macOS app* workflow runs on every push (or start it with **Run workflow**).
3. When it finishes, download the **DynamicNotch** artifact: it contains the `.dmg`, `.pkg` and a zipped `.app`.
4. To publish a release, push a tag such as `v1.0`; the files are attached to the release automatically.

Builds are ad-hoc signed. On first launch, right-click the app and choose Open.

## Using it

- **Hover** the top-centre of the screen: the notch expands. Move away and it collapses.
- **Home** tab: clock, date, battery, wallpaper quick controls.
- **Wallpaper** tab: click **+** to add `.mp4` / `.mov` / `.m4v` files, click a thumbnail to play it, right-click to remove it. Buttons on the right: pause/resume, mute, stop.
- The menu bar icon offers the same controls, plus *Pause on Battery Power* and *Show Notch When Collapsed*.
- Your last wallpaper is restored at launch.

## How it works

- **Notch**: a borderless, non-activating `NSPanel` above the menu bar, drawn with SwiftUI. A global `mouseMoved` monitor (no special permission needed) drives hover. The window is only enlarged while expanded, and it ignores mouse events while collapsed so it never blocks the menu bar.
- **Big Sur has no hardware notch** (notched MacBooks require macOS 12+), so the app draws a virtual notch under the menu bar. On a notched Mac running a newer macOS it detects the real notch through `safeAreaInsets` and blends into it.
- **Live wallpaper**: one `AVQueuePlayer` + `AVPlayerLooper` feeds an `AVPlayerLayer` in a borderless window on every display. The window sits just above the desktop level and below the desktop icons, on all Spaces.
- **Battery friendly**: playback pauses when the screens sleep, the session is switched out, the desktop is fully covered (full-screen apps), or, optionally, while on battery power.

## Tips

- H.264 or HEVC at 1080p/30fps keeps CPU and GPU use low. Short seamless loops look best.
- Your normal wallpaper is untouched underneath. Use *Stop Live Wallpaper* to go back to it.
- The app is not sandboxed and needs no permissions.

## Known limitations

- Video only (no GIF/HTML/shader wallpapers yet).
- The notch appears on one display (the notched one if present, otherwise the primary); the wallpaper plays on all displays.
- If macOS ever shows "unidentified developer", right-click the app and choose Open, or run `xattr -dr com.apple.quarantine "Dynamic Notch.app"`.
