#!/usr/bin/env bash
#
# World Funky - cross-platform release helper for Linux and macOS.
#
# Usage:
#   ./build_crossplatform.sh [linux|mac|android|ios|windows] [release|debug]
#
# Examples:
#   ./build_crossplatform.sh linux release
#   ./build_crossplatform.sh mac release
#   ./build_crossplatform.sh android release
#
# Android/iOS builds require the matching Lime SDK setup
# (`lime setup android` / Xcode on macOS). Mods, HScript and Lua are enabled
# on desktop builds through Project.xml; mobile builds keep the embedded
# asset pipeline and touch controls.
set -euo pipefail

cd "$(dirname "$0")"

TARGET="${1:-}"
MODE="${2:-release}"

usage() {
    echo "Usage: $0 [linux|mac|android|ios|windows] [release|debug]"
    echo ""
    echo "  linux    Linux native binary"
    echo "  mac      macOS .app bundle"
    echo "  android  Android APK (requires Android SDK/NDK)"
    echo "  ios      iOS export (requires macOS + Xcode)"
    echo "  windows  Windows executable (from macOS/Linux via Lime+HXCPP)"
    echo ""
    echo "Second argument selects release (default) or debug."
}

case "$TARGET" in
    linux|mac|android|ios|windows) ;;
    *) usage; exit 1 ;;
esac

case "$MODE" in
    release|debug) ;;
    *) usage; exit 1 ;;
esac

if ! command -v haxelib >/dev/null 2>&1; then
    echo "ERROR: haxelib was not found in PATH."
    echo "Install Haxe + Neko and run 'haxelib setup' first."
    exit 1
fi

if [ "$TARGET" = "mac" ] || [ "$TARGET" = "ios" ]; then
    if [ "$(uname -s)" != "Darwin" ]; then
        echo "ERROR: $TARGET builds require macOS with Xcode installed."
        exit 1
    fi
fi

if [ "$TARGET" = "android" ]; then
    if [ -z "${ANDROID_HOME:-}${ANDROID_SDK_ROOT:-}" ]; then
        echo "WARNING: ANDROID_HOME / ANDROID_SDK_ROOT is not set."
        echo "Run 'lime setup android' and export the SDK path before building."
    fi
fi

BUILD_ARGS=("-${MODE}")
OUT_DIR="export/$MODE/$TARGET"

echo "============================================"
echo " World Funky - $TARGET $MODE build"
echo "============================================"
echo

# Remove zero-byte object files left behind by interrupted HXCPP builds.
if [ -d "$OUT_DIR/obj" ]; then
    find "$OUT_DIR/obj" -type f -size 0 -delete 2>/dev/null || true
fi

haxelib run lime build "$TARGET" "${BUILD_ARGS[@]}"

echo
echo "Build finished. Output:"
case "$TARGET" in
    linux)   echo "  $PWD/$OUT_DIR/bin/WorldFunky" ;;
    mac)     echo "  $PWD/$OUT_DIR/bin/WorldFunky.app" ;;
    android) echo "  $PWD/$OUT_DIR/bin/app/build/outputs/apk/$MODE/" ;;
    ios)     echo "  $PWD/$OUT_DIR/bin/WorldFunky.ipa (or the generated Xcode project)" ;;
    windows) echo "  $PWD/$OUT_DIR/bin/WorldFunky.exe" ;;
esac
echo
