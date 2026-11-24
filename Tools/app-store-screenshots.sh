#!/bin/bash
# Takes the App Store screenshots on the sample data: a 6.9-inch iPhone and a 13-inch iPad, light and dark, with a
# clean status bar. The images end up in Design/screenshots/app-store/{iphone,ipad}.
set -euo pipefail
cd "$(dirname "$0")/.."

source Tools/ios-pool-common.sh

out=Design/screenshots/app-store
results=build/screenshots

shoot() {
  local label=$1 folder=$2 id=$IOS_POOL_UDID
  echo "Screenshots on ${label}…"
  mkdir -p "$results"
  pool_prepare_keyboard
  # Clear our status-bar override before the worker returns its lease.
  trap 'xcrun simctl status_bar "$IOS_POOL_UDID" clear' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  xcrun simctl status_bar "$id" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
  rm -rf "$results/$label.xcresult" "$results/$label"
  TEST_RUNNER_GI_SCREENSHOTS=1 xcodebuild test -project GitIssues.xcodeproj -scheme GitIssuesUITests \
    -destination "platform=iOS Simulator,id=$id" -parallel-testing-enabled NO \
    -derivedDataPath "build/DerivedData-screenshot-$label" -collect-test-diagnostics never \
    -only-testing:GitIssuesUITests/ScreenshotTests -resultBundlePath "$results/$label.xcresult" -quiet
  xcrun xcresulttool export attachments --path "$results/$label.xcresult" --output-path "$results/$label" >/dev/null
  rm -rf "${out:?}/$folder"
  mkdir -p "$out/$folder"
  # Each attachment is named "AppStore-<name>"; keep those, under their name.
  python3 - "$results/$label" "$out/$folder" <<'PY'
import json, shutil, sys
source, target = sys.argv[1], sys.argv[2]
for test in json.load(open(f"{source}/manifest.json")):
    for attachment in test.get("attachments", []):
        name = attachment.get("suggestedHumanReadableName", "")
        if name.startswith("AppStore-"):
            clean = name[len("AppStore-"):].split("_")[0]
            shutil.copy(f"{source}/{attachment['exportedFileName']}", f"{target}/{clean}.png")
            print(f"  {target}/{clean}.png")
PY
  swift Tools/upright-png.swift "$out/$folder"/*.png
}

if [ "${1:-}" = --pooled ] && [ "$#" -eq 2 ]; then
  case "$2" in
    screenshot-iphone) pool_validate "$2"; shoot iPhone iphone ;;
    screenshot-ipad) pool_validate "$2"; shoot iPad ipad ;;
    *) exit 2 ;;
  esac
  exit
fi
if [ "$#" -ne 0 ]; then echo "Usage: $0" >&2; exit 2; fi
phone=iPhone-17-Pro-Max
tablet=iPad-Pro-13-inch-M5-12GB
pool_require_registered "$phone" "$tablet"
pool_launch screenshot-iphone "$phone" Tools/app-store-screenshots.sh
pool_launch screenshot-ipad "$tablet" Tools/app-store-screenshots.sh
echo "Done: $out"
