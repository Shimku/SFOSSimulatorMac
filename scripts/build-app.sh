#!/bin/bash
# Build "Sailfish Simulator.app" from app/*.swift with the Command Line Tools' swiftc,
# and install it in ~/Applications. Built locally, so no signing or notarisation is needed.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${1:-$HOME/Applications}"
APP="$DEST/Sailfish Simulator.app"
B="$HERE/work/app-build"
rm -rf "$B"; mkdir -p "$B/iconset.iconset"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" -o "$B/SailfishSimulator" \
  "$HERE"/app/*.swift -framework AppKit -framework UniformTypeIdentifiers -framework AVFoundation -framework CoreMedia -framework CoreVideo
for s in 16 32 128 256 512; do
  sips -z $s $s "$HERE/app/AppIcon.png" --out "$B/iconset.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$HERE/app/AppIcon.png" --out "$B/iconset.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$B/iconset.iconset" -o "$B/AppIcon.icns"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$B/SailfishSimulator" "$APP/Contents/MacOS/"
cp "$B/AppIcon.icns" "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Sailfish Simulator</string>
  <key>CFBundleDisplayName</key><string>Sailfish Simulator</string>
  <key>CFBundleIdentifier</key><string>io.github.shimku.sfossimulatormac</string>
  <key>CFBundleExecutable</key><string>SailfishSimulator</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.2</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>Unofficial community tool. Sailfish OS is a trademark of Jolla Mobile Ltd.</string>
  <key>SFSimHome</key><string>$HERE</string>
</dict></plist>
PLIST
codesign -s - --force --deep "$APP" >/dev/null 2>&1 || true
echo "$APP"
