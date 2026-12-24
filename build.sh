#!/bin/bash
# 编译出 build/仓鼠监控.app
set -euo pipefail; cd "$(dirname "$0")"; A="build/仓鼠监控.app"; rm -rf "$A"; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
swiftc -O -file-prefix-map "$PWD=." -swift-version 5 -target arm64-apple-macosx14.0 Sources/*.swift -o "$A/Contents/MacOS/HamsterMonitor"
cp -R Resources/* "$A/Contents/Resources/"
cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>HamsterMonitor</string><key>CFBundleIdentifier</key><string>${BUNDLE_ID:-local.hamster.monitor}</string><key>CFBundleName</key><string>仓鼠监控</string><key>CFBundleDisplayName</key><string>仓鼠监控</string>
<key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>1.0.1</string><key>CFBundleVersion</key><string>2</string><key>CFBundleIconFile</key><string>AppIcon</string><key>LSMinimumSystemVersion</key><string>14.0</string><key>LSUIElement</key><true/><key>NSHighResolutionCapable</key><true/></dict></plist>
P
codesign --force -s - "$A"; echo "好了：$A"
