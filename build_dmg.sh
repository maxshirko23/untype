#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_VERSION="$(cat "$ROOT_DIR/VERSION" 2>/dev/null | tr -d '[:space:]' || echo "3.0.0")"
DIST_DIR="$ROOT_DIR/dist"
STAGE_DIR="/tmp/untype-dmg-stage"
DMG_NAME="Untype-${APP_VERSION}-arm64.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"

mkdir -p "$DIST_DIR"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR"

# 1. Build standalone Untype.app into staging folder (does not clobber /Applications)
bash "$ROOT_DIR/build_app.sh" "$STAGE_DIR/Untype.app"

# 2. Add Applications symlink for drag-and-drop install
ln -s /Applications "$STAGE_DIR/Applications"

# 3. Create compressed UDZO DMG
rm -f "$DMG_PATH"
echo "==> Creating $DMG_PATH..."
hdiutil create \
  -volname "Untype" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

rm -rf "$STAGE_DIR"

# 4. Generate signed version.json + version.json.sig (Ed25519)
SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"
SIZE="$(stat -f%z "$DMG_PATH")"
MANIFEST_PATH="$DIST_DIR/version.json"
SIG_PATH="$DIST_DIR/version.json.sig"

cat > "$MANIFEST_PATH" << EOF
{
  "version": "${APP_VERSION}",
  "build": 300,
  "minimumOS": "14.0",
  "architecture": "arm64",
  "url": "https://dev.maxshirko.me/un-type/${DMG_NAME}",
  "sha256": "${SHA256}",
  "size": ${SIZE},
  "notes": "Standalone offline Untype (TinyASR, Apple Silicon, Light/Dark, Auto RU/UK/EN)"
}
EOF

PRIV_KEY_FILE="$HOME/.config/untype-release/ed25519.priv.b64"
if [ -f "$PRIV_KEY_FILE" ]; then
  swift - "$MANIFEST_PATH" "$SIG_PATH" "$PRIV_KEY_FILE" <<'EOF'
import CryptoKit
import Foundation

let args = CommandLine.arguments
let data = try Data(contentsOf: URL(fileURLWithPath: args[1]))
let privB64 = try String(contentsOfFile: args[3], encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
let privRaw = Data(base64Encoded: privB64)!
let privKey = try Curve25519.Signing.PrivateKey(rawRepresentation: privRaw)
let sig = try privKey.signature(for: data)
try sig.base64EncodedString().write(toFile: args[2], atomically: true, encoding: .utf8)
EOF
  echo "==> Signed $MANIFEST_PATH -> $SIG_PATH"
fi

echo "==> Done: $DMG_PATH ($(du -sh "$DMG_PATH" | cut -f1)), sha256=${SHA256}"
