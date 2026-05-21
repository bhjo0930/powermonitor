#!/bin/bash
set -e

WORKSPACE_DIR="/Users/bhjo/workspace/powermonitor"
APP_DIR="$WORKSPACE_DIR/PowerMonitor.app"
ICON_PNG="/Users/bhjo/.gemini/antigravity/brain/1e3b88fd-83d6-4cac-9f59-0e5e127361fb/media__1779285248649.jpg"

echo "=== 0. Compiling main.swift into PowerMonitor binary ==="
swiftc -O "$WORKSPACE_DIR/main.swift" -o "$WORKSPACE_DIR/PowerMonitor"

echo "=== 1. Creating App Directory Structure ==="
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

echo "=== 2. Generating AppIcon.icns ==="
ICONSET_DIR="$WORKSPACE_DIR/PowerMonitor.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

sips -s format png -z 16 16     "$ICON_PNG" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
sips -s format png -z 32 32     "$ICON_PNG" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
sips -s format png -z 32 32     "$ICON_PNG" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
sips -s format png -z 64 64     "$ICON_PNG" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
sips -s format png -z 128 128   "$ICON_PNG" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
sips -s format png -z 256 256   "$ICON_PNG" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
sips -s format png -z 256 256   "$ICON_PNG" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
sips -s format png -z 512 512   "$ICON_PNG" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
sips -s format png -z 512 512   "$ICON_PNG" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
sips -s format png -z 1024 1024 "$ICON_PNG" --out "$ICONSET_DIR/icon_512x512@2x.png" >/dev/null

iconutil -c icns "$ICONSET_DIR"
mv "$WORKSPACE_DIR/PowerMonitor.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET_DIR"

echo "=== 3. Copying Binary ==="
cp "$WORKSPACE_DIR/PowerMonitor" "$APP_DIR/Contents/MacOS/PowerMonitor"
chmod +x "$APP_DIR/Contents/MacOS/PowerMonitor"

echo "=== 4. Creating Info.plist ==="
cat << 'EOF' > "$APP_DIR/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>PowerMonitor</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.bhjo.PowerMonitor</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>PowerMonitor</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>11.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

echo "=== 5. Packaging into DMG ==="
DMG_BUILD_DIR="$WORKSPACE_DIR/dmg_build"
rm -rf "$DMG_BUILD_DIR"
mkdir -p "$DMG_BUILD_DIR"

# Copy the app bundle
cp -R "$APP_DIR" "$DMG_BUILD_DIR/"

# Create symlink to Applications folder
ln -s /Applications "$DMG_BUILD_DIR/Applications"

# Build DMG
rm -f "$WORKSPACE_DIR/PowerMonitor.dmg"
hdiutil create -volname "PowerMonitor" -srcfolder "$DMG_BUILD_DIR" -ov -format UDZO "$WORKSPACE_DIR/PowerMonitor.dmg"
rm -rf "$DMG_BUILD_DIR"

echo "=== SUCCESS! PowerMonitor.app and PowerMonitor.dmg are ready! ==="
