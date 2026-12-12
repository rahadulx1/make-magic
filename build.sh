#!/bin/zsh
# Builds "Make Magic.app" into ./build
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Make Magic.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 -target arm64-apple-macos13.0 Sources/main.swift -o build/MakeMagic-arm64
swiftc -O -swift-version 5 -target x86_64-apple-macos13.0 Sources/main.swift -o build/MakeMagic-x86_64
lipo -create build/MakeMagic-arm64 build/MakeMagic-x86_64 -output "$APP/Contents/MacOS/MakeMagic"
rm build/MakeMagic-arm64 build/MakeMagic-x86_64
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Make Magic</string>
  <key>CFBundleDisplayName</key><string>Make Magic</string>
  <key>CFBundleIdentifier</key><string>com.makemagic.app</string>
  <key>CFBundleExecutable</key><string>MakeMagic</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.3</string>
  <key>CFBundleVersion</key><string>4</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --deep -s - "$APP"
echo "Built: $APP ($(du -sh "$APP" | cut -f1))"
