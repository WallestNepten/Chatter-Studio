#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app='build-final/Chatter Studio.app'
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build-final/modules
cp Resources/engine.py Resources/worker.py Resources/setup.sh Resources/Studio.icns "$app/Contents/Resources/"
chmod 755 "$app/Contents/Resources/setup.sh"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ChatterStudio</string>
<key>CFBundleIdentifier</key><string>app.hislop.chatterstudio</string>
<key>CFBundleName</key><string>Chatter Studio</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Studio</string>
<key>CFBundleShortVersionString</key><string>1.10.2</string>
<key>CFBundleVersion</key><string>23</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSMicrophoneUsageDescription</key><string>Chatter Studio records a voice sample only when you press Record Microphone.</string>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
swiftc -D SHARE -target arm64-apple-macos15.0 -parse-as-library \
  -debug-prefix-map "$PWD=/ChatterStudio-src" \
  -module-cache-path build-final/modules Studio.swift Migration.swift -o "$app/Contents/MacOS/ChatterStudio"
xattr -cr "$app"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app"
