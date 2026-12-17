#!/bin/bash
# Reproducible build of ClickGuard.app from a clean checkout.
# Usage: scripts/build_app.sh [--skip-tests]
# Signing: CODESIGN_IDENTITY="Apple Development: …" scripts/build_app.sh (ad hoc otherwise).
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
DIST="$ROOT/dist"
APP="$DIST/ClickGuard.app"
IDENTITY="${CODESIGN_IDENTITY:--}"
BUNDLE_ID="io.github.dixinode.ClickGuard"

echo "==> Environment"
sw_vers | sed 's/^/    /'
echo "    arch: $(uname -m)"
echo "    $(swift --version 2>&1 | head -1)"

if [[ "${1:-}" != "--skip-tests" ]]; then
    echo "==> Unit tests"
    if ! TEST_LOG="$(swift test 2>&1)"; then
        printf '%s\n' "$TEST_LOG" | tail -40
        echo "Tests failed"
        exit 1
    fi
    printf '%s\n' "$TEST_LOG" | grep "Executed" | tail -1 || true
fi

echo "==> Release build"
rm -rf "$ROOT/.build/release" "$DIST"
swift build -c release --product ClickGuard
BIN="$(swift build -c release --show-bin-path)/ClickGuard"

echo "==> Packaging .app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ClickGuard"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

ICONSET="$ROOT/.build/AppIcon.iconset"
rm -rf "$ICONSET"
swift "$ROOT/scripts/make_icon.swift" "$ICONSET" >/dev/null
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "==> Signing ($([[ "$IDENTITY" == "-" ]] && echo "ad hoc" || echo "$IDENTITY"))"
codesign --force --options runtime --timestamp=none \
    --identifier "$BUNDLE_ID" --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=2 "$APP"
codesign -dv "$APP" 2>&1 | grep -E "Identifier|Signature|CDHash" | sed 's/^/    /'

echo "==> Done: $APP"
