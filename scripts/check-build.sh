#!/bin/bash
# Builds both targets (no signing needed) and writes logs to build/.
cd "$(dirname "$0")/.."
# Build products go to ~/Library (not indexed by Spotlight), so test builds don't show up as extra apps.
mkdir -p build
echo "→ Mac helper…"
xcodebuild -project MacRemote.xcodeproj -scheme MacRemoteHelper -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$HOME/Library/Developer/MacRemote-check" CODE_SIGNING_ALLOWED=NO build > build/mac.log 2>&1
echo "  exit: $?" | tee build/mac.status
echo "→ iPhone app (simulator)…"
xcodebuild -project MacRemote.xcodeproj -scheme MacRemote -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$HOME/Library/Developer/MacRemote-check" CODE_SIGNING_ALLOWED=NO build > build/ios.log 2>&1
echo "  exit: $?" | tee build/ios.status
xcodebuild -version > build/xcode.version 2>&1
echo "✓ Done."
