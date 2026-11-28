#!/bin/bash
# Builds both targets (no signing needed) and writes logs to build/.
cd "$(dirname "$0")/.."
mkdir -p build
echo "→ Mac helper…"
xcodebuild -project MacRemote.xcodeproj -scheme MacRemoteHelper -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build > build/mac.log 2>&1
echo "  exit: $?" | tee build/mac.status
echo "→ iPhone app (simulator)…"
xcodebuild -project MacRemote.xcodeproj -scheme MacRemote -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build > build/ios.log 2>&1
echo "  exit: $?" | tee build/ios.status
xcodebuild -version > build/xcode.version 2>&1
echo "✓ Done."
