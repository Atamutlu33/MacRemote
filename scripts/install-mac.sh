#!/bin/bash
# Builds MacRemoteHelper (the Mac side) and installs it into /Applications.
# Usage: scripts/install-mac.sh
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p build
# Keep a copy of everything this script prints in build/install.log.
exec > >(tee build/install.log) 2>&1
trap 'echo "✗ Failed at line $LINENO (exit $?). Log: build/install.log"' ERR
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
sleep 2

if pgrep -x "$APP_NAME" >/dev/null; then
  echo "✓ Done. MacRemoteHelper is running."
  echo "  A MacRemote window shows the pairing PIN. Later you can reach it from the menu bar icon"
  echo "  (it can hide behind the notch if the menu bar is full) or by opening MacRemoteHelper again."
  echo "  If asked, allow MacRemoteHelper under System Settings → Privacy & Security → Accessibility."
else
  echo "✗ MacRemoteHelper did not stay open. Details saved in build/."
  log show --last 2m --predicate 'process == "MacRemoteHelper"' --style compact > build/crash-log.txt 2>&1 || true
  REPORT="$(ls -t "$HOME"/Library/Logs/DiagnosticReports/MacRemoteHelper* 2>/dev/null | head -1 || true)"
  if [ -n "$REPORT" ]; then cp "$REPORT" build/crash-report.ips; fi
  grep -iE "reason|exception|terminating" build/crash-log.txt | head -10 || true
  exit 1
fi
