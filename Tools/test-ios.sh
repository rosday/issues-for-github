#!/bin/bash
# Runs the unit tests, then iPhone and/or iPad UI tests using the shared iOS simulator pool.
#   Tools/test-ios.sh            both devices
#   Tools/test-ios.sh iphone     only the iPhone
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/ios-pool-common.sh

run() {
  local label=$1
  echo "UI tests on ${label}…"
  pool_prepare_keyboard
  mkdir -p build/test-results
  rm -rf "build/test-results/$label.xcresult"
  xcodebuild test -project GitIssues.xcodeproj -scheme GitIssuesUITests \
    -destination "platform=iOS Simulator,id=$IOS_POOL_UDID" -parallel-testing-enabled NO \
    -derivedDataPath "build/DerivedData-test-$label" -collect-test-diagnostics never \
    -resultBundlePath "build/test-results/$label.xcresult" -quiet
}

if [ "${1:-}" = --pooled ] && [ "$#" -eq 2 ]; then
  case "$2" in
    test-iphone) pool_validate "$2"; run iPhone ;;
    test-ipad) pool_validate "$2"; run iPad ;;
    *) exit 2 ;;
  esac
  exit
fi

if [ "$#" -gt 1 ]; then echo "Usage: $0 [all|iphone|ipad]" >&2; exit 2; fi
case "${1:-all}" in
  all|iphone|ipad) ;;
  *) echo "Usage: $0 [all|iphone|ipad]" >&2; exit 2 ;;
esac

echo "Unit tests…"
(cd Packages/GitIssuesKit && swift test --quiet)

case "${1:-all}" in
  iphone|all) pool_launch test-iphone iPhone-18-Pro Tools/test-ios.sh ;;
esac
case "${1:-all}" in
  ipad|all) pool_launch test-ipad iPad-Pro-13-inch-M5-12GB Tools/test-ios.sh ;;
esac
echo "All tests passed. Results and screenshots: build/test-results"
