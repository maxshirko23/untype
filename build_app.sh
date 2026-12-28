#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_SRC="$ROOT_DIR/app"
BUILD_DIR="$HOME/Library/Application Support/Untype/swift-build"
TINYASR_SRC="$HOME/Library/Application Support/Untype/tinyasr"
APP_BUNDLE="${1:-/Applications/Untype.app}"
APP_VERSION="$(cat "$ROOT_DIR/VERSION" 2>/dev/null | tr -d '[:space:]' || echo "3.0.0")"

echo "==> Building standalone Untype v${APP_VERSION} (release, zero Python)..."
mkdir -p "$BUILD_DIR"
swift build \
  --package-path "$APP_SRC" \
  --scratch-path "$BUILD_DIR" \
  -c release

BIN_PATH="$BUILD_DIR/release/Untype"
if [ ! -f "$BIN_PATH" ]; then
  echo "ERROR: Built binary not found at $BIN_PATH"
  exit 1
fi

echo "==> Packaging $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Frameworks"
mkdir -p "$APP_BUNDLE/Contents/Resources/models"
mkdir -p "$APP_BUNDLE/Contents/Resources/Fonts"
mkdir -p "$APP_BUNDLE/Contents/Resources/brand"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/Untype"

# Bundle native libtinyasr.dylib with clean @rpath install name
cp "$TINYASR_SRC/libtinyasr.dylib" "$APP_BUNDLE/Contents/Frameworks/libtinyasr.dylib"
chmod 755 "$APP_BUNDLE/Contents/Frameworks/libtinyasr.dylib"
install_name_tool -id "@rpath/libtinyasr.dylib" "$APP_BUNDLE/Contents/Frameworks/libtinyasr.dylib"

# Bundle TinyASR offline models (en-ru-uk + VAD + LID + paragraphs)
for f in en-ru-uk.tzf silero_vad.onnx tinylid.bin tinypar.tpar; do
  if [ -f "$TINYASR_SRC/models/$f" ]; then
    cp "$TINYASR_SRC/models/$f" "$APP_BUNDLE/Contents/Resources/models/$f"
  fi
done

# Bundle Inter fonts so typography matches 1:1 on any clean Mac
for f in Inter-Light.ttf Inter-Regular.ttf Inter-Medium.ttf Inter-SemiBold.ttf Inter-Bold.ttf; do
  if [ -f "$HOME/Library/Fonts/$f" ]; then
    cp "$HOME/Library/Fonts/$f" "$APP_BUNDLE/Contents/Resources/Fonts/$f"
  fi
done

# Bundle icon & brand assets
if [ -f "$APP_SRC/AppIcon.icns" ]; then
  cp "$APP_SRC/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi
if [ -d "$APP_SRC/brand" ]; then
  cp "$APP_SRC/brand/"*.png "$APP_BUNDLE/Contents/Resources/brand/"
fi

cat > "$APP_BUNDLE/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Untype</string>
    <key>CFBundleIdentifier</key>
    <string>me.maxshirko.untype</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Untype</string>
    <key>CFBundleDisplayName</key>
    <string>Untype</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>ATSApplicationFontsPath</key>
    <string>Fonts</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Untype uses your microphone for 100% offline speech-to-text on Apple Silicon.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Sign Frameworks first, then the app bundle ad-hoc, and verify strict integrity
codesign --force --sign - "$APP_BUNDLE/Contents/Frameworks/libtinyasr.dylib"
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Verified standalone bundle: $APP_BUNDLE ($(du -sh "$APP_BUNDLE" | cut -f1))"
