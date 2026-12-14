#!/bin/bash
# Builds "Dynamic Notch.app" with the Swift Package Manager (Xcode 12.5+ / 13.x on Big Sur).
set -euo pipefail
cd "$(dirname "$0")"

# Try a universal (Apple Silicon + Intel) build first; fall back to the host architecture.
if swift build -c release --arch arm64 --arch x86_64 2>/dev/null; then
    BIN=".build/apple/Products/Release/DynamicNotch"
else
    echo "Universal build unavailable, building for this Mac only..."
    swift build -c release
    BIN=".build/release/DynamicNotch"
fi

APP="build/Dynamic Notch.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/DynamicNotch"
cp Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature so the app launches locally.
codesign --force --sign - "$APP"

echo "Built: $APP"
