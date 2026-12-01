#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Notch Quran"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
DMG_PATH="$ROOT_DIR/Notch-Quran.dmg"
DMG_STAGE="$ROOT_DIR/build/dmg-stage"

echo "==> [1/5] Building NotchQuran in release mode (SwiftPM)..."
mkdir -p /tmp/swift-cache /tmp/clang-cache
TMPDIR=/tmp \
CLANG_MODULE_CACHE_PATH=/tmp/clang-cache \
SWIFTPM_MODULECACHE_OVERRIDE=/tmp/swift-cache \
swift build -c release --disable-sandbox -Xswiftc -module-cache-path -Xswiftc /tmp/swift-cache

BIN_PATH="$(TMPDIR=/tmp CLANG_MODULE_CACHE_PATH=/tmp/clang-cache SWIFTPM_MODULECACHE_OVERRIDE=/tmp/swift-cache swift build -c release --disable-sandbox --show-bin-path)/NotchQuran"
if [ ! -f "$BIN_PATH" ]; then
    echo "Error: Compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> [2/5] Assembling $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/NotchQuran"
chmod +x "$MACOS_DIR/NotchQuran"

# Copy SwiftPM resource bundle if generated, trimming duplicate Audio/Data/Fonts
# already placed directly in Contents/Resources/ so 114-surah audio is stored once.
BIN_DIR="$(dirname "$BIN_PATH")"
for bundle in "$BIN_DIR"/*.bundle; do
    if [ -d "$bundle" ]; then
        DEST_BUNDLE="$RESOURCES_DIR/$(basename "$bundle")"
        cp -R "$bundle" "$DEST_BUNDLE"
        rm -rf "$DEST_BUNDLE/Audio" "$DEST_BUNDLE/Data" "$DEST_BUNDLE/Fonts" \
               "$DEST_BUNDLE/Contents/Resources/Audio" \
               "$DEST_BUNDLE/Contents/Resources/Data" \
               "$DEST_BUNDLE/Contents/Resources/Fonts" 2>/dev/null || true
    fi
done

# Copy core offline resources directly into Contents/Resources/
cp -R "$ROOT_DIR/Resources/Fonts" "$RESOURCES_DIR/Fonts"
cp -R "$ROOT_DIR/Resources/Data" "$RESOURCES_DIR/Data"
cp -R "$ROOT_DIR/Resources/Audio" "$RESOURCES_DIR/Audio"
if [ -f "$ROOT_DIR/Resources/AppIcon.icns" ]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi
if [ -f "$ROOT_DIR/Resources/AppIcon.png" ]; then
    cp "$ROOT_DIR/Resources/AppIcon.png" "$RESOURCES_DIR/AppIcon.png"
fi

# Copy embedded offline MunajjamEngine sidecar if built
if [ -d "$ROOT_DIR/build/MunajjamEngine" ]; then
    cp -R "$ROOT_DIR/build/MunajjamEngine" "$RESOURCES_DIR/MunajjamEngine"
else
    echo "Warning: build/MunajjamEngine not found. Run scripts/build_munajjam_sidecar.sh to embed Munajjam."
fi

echo "==> [3/5] Writing Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Notch Quran</string>
    <key>CFBundleExecutable</key>
    <string>NotchQuran</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.notchquran.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Notch Quran</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "==> [4/5] Ad-hoc signing nested binaries and app bundle..."
if [ -d "$RESOURCES_DIR/MunajjamEngine" ]; then
    find "$RESOURCES_DIR/MunajjamEngine" -type f \( -name "*.dylib" -o -name "*.so" -o -perm -111 \) -print0 \
        | xargs -0 -I{} codesign --force --sign - "{}" 2>/dev/null || true
fi
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> [5/5] Creating $DMG_PATH..."
rm -rf "$DMG_STAGE" "$DMG_PATH"
mkdir -p "$DMG_STAGE"
cp -R "$APP_BUNDLE" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"

hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$DMG_STAGE" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

rm -rf "$DMG_STAGE"
echo "==> Done! Packaged: $APP_BUNDLE and $DMG_PATH"
