#!/bin/bash
# Installs the built copy to ~/Applications/ClickGuard.app (one stable copy).
# Never overwrites a different app with the same name.
set -euo pipefail

cd "$(dirname "$0")/.."
SRC="dist/ClickGuard.app"
DEST_DIR="$HOME/Applications"
DEST="$DEST_DIR/ClickGuard.app"
BUNDLE_ID="io.github.dixinode.ClickGuard"

[[ -d "$SRC" ]] || { echo "Build first: scripts/build_app.sh"; exit 1; }
mkdir -p "$DEST_DIR"

if [[ -d "$DEST" ]]; then
    EXISTING_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$DEST/Contents/Info.plist" 2>/dev/null || true)"
    if [[ "$EXISTING_ID" != "$BUNDLE_ID" ]]; then
        echo "$DEST is a different app ($EXISTING_ID). Leaving it alone."
        exit 1
    fi
    if pgrep -f "$DEST/Contents/MacOS/ClickGuard" >/dev/null; then
        echo "==> Quitting the running ClickGuard"
        osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
        sleep 1
        pkill -f "$DEST/Contents/MacOS/ClickGuard" 2>/dev/null || true
    fi
    rm -rf "$DEST"
fi

ditto "$SRC" "$DEST"
codesign --verify --strict --verbose=2 "$DEST"
echo "==> Installed: $DEST"
echo "    Launch: open \"$DEST\""
echo "    After an ad hoc rebuild macOS may ask for Accessibility access again:"
echo "    remove the old ClickGuard entry from the list and enable the new one."
