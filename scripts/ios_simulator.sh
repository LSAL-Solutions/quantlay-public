#!/usr/bin/env bash
# Runs the Quantlay phone app in an iOS Simulator on a Mac (docs/ios_app.md).
#
#   scripts/ios_simulator.sh            the dev server's data (config/ios-dev.json)
#   scripts/ios_simulator.sh prod       production's (config/ios-prod.json)
#   SIMULATOR="iPhone 18 Pro Max" scripts/ios_simulator.sh
set -euo pipefail
cd "$(dirname "$0")/.."

target="${1:-dev}"
config="config/ios-${target}.json"
[[ -f "$config" ]] || { echo "No $config (use dev or prod)." >&2; exit 1; }

need() { command -v "$1" >/dev/null || { echo "Missing $1: $2" >&2; exit 1; }; }
need xcodebuild "install Xcode from the App Store, open it once, then: sudo xcode-select -s /Applications/Xcode.app"
need flutter "install Flutter 3.47.x (docs/ios_app.md)"
need pod "install CocoaPods: brew install cocoapods"

# The simulator: the one named, else the iPhone 18 Pro (the Axis app keeps the 18 Pro Max), else the newest iPhone.
name="${SIMULATOR:-iPhone 18 Pro}"
if ! xcrun simctl list devices available | grep -qF "    $name ("; then
  name="$(xcrun simctl list devices available | sed -n 's/^ *\(iPhone [^(]*\) (.*/\1/p' | sed 's/ *$//' | tail -1)"
fi
[[ -n "$name" ]] || { echo "No iPhone simulator: Xcode > Settings > Components, add iOS." >&2; exit 1; }
udid="$(xcrun simctl list devices available | grep -F "    $name (" | tail -1 | sed 's/.*(\([0-9A-F-]\{36\}\)).*/\1/')"
echo "Simulator: $name ($udid) · data: $target"
xcrun simctl boot "$udid" 2>/dev/null || true
open -a Simulator

flutter pub get
flutter run -d "$udid" --dart-define-from-file="$config"
