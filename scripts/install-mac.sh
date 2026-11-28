#!/bin/bash
# Builds MacRemoteHelper (the Mac side) and installs it into /Applications.
# Usage: scripts/install-mac.sh
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="MacRemoteHelper"
# Build outside the project: Desktop/Documents may be synced by iCloud, which adds
# extended attributes that make codesign fail.
BUILD_DIR="$HOME/Library/Developer/MacRemote-build"
BUNDLE_ID="com.atamutlu.MacRemoteHelper"

echo "→ Building $APP_NAME (Release)…"
xcodebuild \
  -project MacRemote.xcodeproj \
  -scheme "$APP_NAME" \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$BUILD_DIR" \
  -quiet \
  CODE_SIGNING_ALLOWED=NO \
  build

APP_PATH="$BUILD_DIR/Build/Products/Release/$APP_NAME.app"
if [ ! -d "$APP_PATH" ]; then
  echo "✗ Build output not found at $APP_PATH" >&2
  exit 1
fi

echo "→ Signing…"
xattr -cr "$APP_PATH"
codesign --force --deep --sign - "$APP_PATH"

echo "→ Stopping the running copy (if any)…"
osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
pkill -x "$APP_NAME" >/dev/null 2>&1 || true
sleep 1

echo "→ Installing to /Applications…"
rm -rf "/Applications/$APP_NAME.app"
cp -R "$APP_PATH" "/Applications/"

# A new build has a new signature, so macOS treats it as a new app.
# Clear the old Accessibility entry so the permission can be granted cleanly again.
tccutil reset Accessibility "$BUNDLE_ID" >/dev/null 2>&1 || true

echo "→ Opening…"
open "/Applications/$APP_NAME.app"

echo "✓ Done. Look for the MacRemote icon in the menu bar."
echo "  If asked, allow MacRemoteHelper under System Settings → Privacy & Security → Accessibility."
