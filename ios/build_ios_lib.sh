#!/usr/bin/env bash
set -euo pipefail

# Builds static libtinyasr.a for iOS arm64 (aarch64-apple-ios)
# and fetches the 4 offline TinyASR model files into ios/Models/.
# Run this on a Mac with Xcode + Rust (rustup) installed.

IOS_DIR="$(cd "$(dirname "$0")" && pwd)"
VENDOR_DIR="$IOS_DIR/Vendor"
MODELS_DIR="$IOS_DIR/Models"
BUILD_TMP="/tmp/untype-tinyasr-ios"

mkdir -p "$VENDOR_DIR" "$MODELS_DIR"

echo "==> 1. Ensuring Rust iOS target (aarch64-apple-ios)..."
rustup target add aarch64-apple-ios

echo "==> 2. Cloning / updating dkaraush/tinyasr..."
if [ ! -d "$BUILD_TMP/.git" ]; then
  rm -rf "$BUILD_TMP"
  git clone --depth 1 https://github.com/dkaraush/tinyasr.git "$BUILD_TMP"
else
  git -C "$BUILD_TMP" pull --ff-only
fi

echo "==> 3. Compiling libtinyasr.a for iOS arm64..."
# Build staticlib C-API crate
pushd "$BUILD_TMP" >/dev/null
export IPHONEOS_DEPLOYMENT_TARGET=16.0
export SDKROOT="$(xcrun --sdk iphoneos --show-sdk-path)"
export CC_aarch64_apple_ios="$(xcrun --sdk iphoneos --find clang)"
export CXX_aarch64_apple_ios="$(xcrun --sdk iphoneos --find clang++)"
export AR_aarch64_apple_ios="$(xcrun --sdk iphoneos --find ar)"

# Ensure staticlib output in Cargo.toml if only cdylib is configured
if [ -f "crates/tinyasr-c/Cargo.toml" ]; then
  CRATE_TOML="crates/tinyasr-c/Cargo.toml"
  CARGO_PKG="-p tinyasr-c"
elif [ -f "c/Cargo.toml" ]; then
  CRATE_TOML="c/Cargo.toml"
  CARGO_PKG="--manifest-path c/Cargo.toml"
else
  CRATE_TOML="Cargo.toml"
  CARGO_PKG=""
fi

if ! grep -q "staticlib" "$CRATE_TOML"; then
  sed -i '' 's/crate-type = \["cdylib"\]/crate-type = ["cdylib", "staticlib"]/' "$CRATE_TOML" || true
fi

cargo build --release --target aarch64-apple-ios --features c-api $CARGO_PKG

STATIC_LIB="$(find target/aarch64-apple-ios/release -maxdepth 2 -name 'libtinyasr*.a' | head -n 1)"
if [ -z "$STATIC_LIB" ]; then
  echo "ERROR: libtinyasr.a not found after cargo build."
  exit 1
fi
cp "$STATIC_LIB" "$VENDOR_DIR/libtinyasr.a"
popd >/dev/null
echo "    Saved: $VENDOR_DIR/libtinyasr.a ($(du -h "$VENDOR_DIR/libtinyasr.a" | awk '{print $1}'))"

echo "==> 4. Fetching TinyASR offline models into $MODELS_DIR..."
BASE_URL="https://dev.maxshirko.me/un-type/wasm"
for f in en-ru-uk.tzf silero_vad.onnx tinylid.bin tinypar.tpar; do
  if [ ! -f "$MODELS_DIR/$f" ]; then
    echo "    Downloading $f..."
    curl -fSL "$BASE_URL/$f" -o "$MODELS_DIR/$f"
  else
    echo "    Cached: $f"
  fi
done

echo "==> 5. Generating Untype.xcodeproj via xcodegen..."
if command -v xcodegen >/dev/null 2>&1; then
  (cd "$IOS_DIR" && xcodegen generate)
  echo "    Done! Open $IOS_DIR/Untype.xcodeproj in Xcode."
else
  echo "    xcodegen not installed. Install with: brew install xcodegen"
  echo "    Then run: cd \"$IOS_DIR\" && xcodegen generate"
fi
