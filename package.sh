#!/bin/bash
# Builds the app, then produces a .dmg (drag-to-Applications) and a .pkg installer in dist/.
set -euo pipefail
cd "$(dirname "$0")"

./build.sh

APP="build/Dynamic Notch.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" Info.plist)
mkdir -p dist

# --- DMG ---
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "dist/DynamicNotch-$VERSION.dmg"
hdiutil create -volname "Dynamic Notch" -srcfolder "$STAGE" -ov -format UDZO "dist/DynamicNotch-$VERSION.dmg"
rm -rf "$STAGE"

# --- PKG ---
rm -f "dist/DynamicNotch-$VERSION.pkg"
pkgbuild --component "$APP" --install-location /Applications \
         --identifier "$ID" --version "$VERSION" "dist/DynamicNotch-$VERSION.pkg"

echo
echo "Done. Output in dist/:"
ls -1 dist
