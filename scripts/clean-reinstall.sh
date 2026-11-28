#!/bin/bash
# Removes every copy of MacRemoteHelper (installed app, test builds, Xcode caches) and its
# Accessibility entries, then installs one fresh copy into /Applications.
# Usage: scripts/clean-reinstall.sh
set -uo pipefail

cd "$(dirname "$0")/.."
APP_NAME="MacRemoteHelper"
BUNDLE_ID="com.atamutlu.MacRemoteHelper"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

echo "→ Quitting MacRemoteHelper…"
osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
sleep 1
pkill -x "$APP_NAME" >/dev/null 2>&1 || true

echo "→ Finding old copies…"
COPIES=()
while IFS= read -r path; do
  [ -n "$path" ] && COPIES+=("$path")
done < <(
  {
    mdfind "kMDItemCFBundleIdentifier == '$BUNDLE_ID'" 2>/dev/null
    find "/Applications" "$HOME/Applications" "$HOME/Library/Developer" "$(pwd)/build" \
      -maxdepth 8 -name "$APP_NAME.app" -type d 2>/dev/null
  } | sort -u
)

for path in "${COPIES[@]}"; do
  echo "  removing $path"
  "$LSREGISTER" -u "$path" >/dev/null 2>&1 || true
  rm -rf "$path"
done

echo "→ Removing build caches…"
rm -rf "$HOME/Library/Developer/MacRemote-build" \
       "$HOME/Library/Developer/MacRemote-check" \
       "$(pwd)/build/dd" "$(pwd)/build/Build" "$(pwd)/build/ModuleCache.noindex" \
       "$(pwd)/build/CompilationCache.noindex" "$(pwd)/build/SDKStatCaches.noindex" "$(pwd)/build/Logs"
for dir in "$HOME"/Library/Developer/Xcode/DerivedData/MacRemote-*; do
  [ -d "$dir" ] && rm -rf "$dir"
done

echo "→ Clearing old Accessibility entries…"
tccutil reset Accessibility "$BUNDLE_ID" >/dev/null 2>&1 || true

echo "→ Installing a fresh copy…"
exec "$(pwd)/scripts/install-mac.sh"
