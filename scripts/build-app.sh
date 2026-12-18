#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

# Generate AppIcon.icns if needed
ICON_ICNS="$ROOT_DIR/Resources/AppIcon.icns"
if [[ ! -f "$ICON_ICNS" || "$ROOT_DIR/scripts/generate-icon.swift" -nt "$ICON_ICNS" ]]; then
    TMP_ICON_DIR="$(mktemp -d)"
    trap 'rm -rf "$TMP_ICON_DIR"' EXIT
    BASE_PNG="$TMP_ICON_DIR/AppIcon-1024.png"
    ICONSET="$TMP_ICON_DIR/AppIcon.iconset"
    mkdir -p "$ICONSET" "$ROOT_DIR/Resources"

    swift "$ROOT_DIR/scripts/generate-icon.swift" "$BASE_PNG"

    sips -z 16 16     "$BASE_PNG" --out "$ICONSET/icon_16x16.png"      >/dev/null
    sips -z 32 32     "$BASE_PNG" --out "$ICONSET/icon_16x16@2x.png"   >/dev/null
    sips -z 32 32     "$BASE_PNG" --out "$ICONSET/icon_32x32.png"      >/dev/null
    sips -z 64 64     "$BASE_PNG" --out "$ICONSET/icon_32x32@2x.png"   >/dev/null
    sips -z 128 128   "$BASE_PNG" --out "$ICONSET/icon_128x128.png"    >/dev/null
    sips -z 256 256   "$BASE_PNG" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
    sips -z 256 256   "$BASE_PNG" --out "$ICONSET/icon_256x256.png"    >/dev/null
    sips -z 512 512   "$BASE_PNG" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
    sips -z 512 512   "$BASE_PNG" --out "$ICONSET/icon_512x512.png"    >/dev/null
    cp "$BASE_PNG"                      "$ICONSET/icon_512x512@2x.png"

    iconutil -c icns "$ICONSET" -o "$ICON_ICNS"
    echo "Built $ICON_ICNS"
fi

swift build -c release

APP_DIR="$ROOT_DIR/build/Universal Align.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$ROOT_DIR/.build/release/UniversalAlign" "$APP_DIR/Contents/MacOS/UniversalAlign"
cp "$ICON_ICNS" "$APP_DIR/Contents/Resources/AppIcon.icns"

# Stamp the active macOS SDK version so macOS 26+ enables full native Liquid Glass chrome.
SDK_VER="$(xcrun --show-sdk-version)"
xcrun vtool -set-build-version macos 14.0 "$SDK_VER" -replace \
    -output "$APP_DIR/Contents/MacOS/UniversalAlign" \
    "$APP_DIR/Contents/MacOS/UniversalAlign"

cat > "$APP_DIR/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>UniversalAlign</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.thienlh.universal-align</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Universal Align</string>
    <key>CFBundleDisplayName</key>
    <string>Universal Align</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Ad-hoc sign with a stable identifier so macOS Accessibility remembers permission.
codesign --force --deep --sign - --identifier "com.thienlh.universal-align" "$APP_DIR"
touch "$APP_DIR"

echo "Built $APP_DIR"
