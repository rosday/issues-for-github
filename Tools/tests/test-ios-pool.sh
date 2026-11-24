#!/bin/bash
# Exercises the public shell entry points against a fake manager, no live devices.
set -euo pipefail
cd "$(dirname "$0")/../.."
source Tools/ios-pool-common.sh
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir -p "$root/checkout/Tools" "$root/checkout/Packages/GitIssuesKit" "$root/bin"
cp Tools/{test-ios.sh,app-store-screenshots.sh,ios-pool-common.sh} "$root/checkout/Tools"
cd "$root/checkout"
export HOME="$root/home" PATH="$root/bin:$PATH" LOG="$root/commands.log"
export IOS_POOL_STATE_DIR="$root/should-not-control-pool"
mkdir -p "$HOME/.local/lib/keinois-ios-pool"
cat > "$root/bin/fake-tool" <<'FAKE'
#!/bin/bash
echo "$(basename "$0") $*" >> "$LOG"
if [ "$(basename "$0")" = xcrun ] && [ "${1:-}" = xcresulttool ]; then
  out="${@: -1}"
  mkdir -p "$out"
  printf '[{"attachments":[{"suggestedHumanReadableName":"AppStore-Preview_light","exportedFileName":"fixture.png"}]}]' > "$out/manifest.json"
  printf 'fixture' > "$out/fixture.png"
fi
if [ "${FAIL_XCODE:-0}" = 1 ] && [ "$(basename "$0")" = xcodebuild ]; then exit 11; fi
FAKE
chmod +x "$root/bin/fake-tool"
no_log() { if grep -qE "$1" "$LOG"; then echo "Unexpected command: $1" >&2; exit 1; fi; }
for x in xcodebuild xcrun swift; do ln -s fake-tool "$root/bin/$x"; done
if Tools/test-ios.sh iphone >"$root/error" 2>&1; then exit 1; fi
grep -q 'pool is not installed' "$root/error"
no_log 'xcodebuild|simctl'
cat > "$HOME/.local/lib/keinois-ios-pool/ios_pool.py" <<'PY'
import json
import os
import subprocess
import sys

verb, *args = sys.argv[1:]
with open(os.environ["LOG"], "a") as log:
    print(verb, *args, file=log)
assert "IOS_POOL_STATE_DIR" not in os.environ
if verb == "status":
    slots = {}
    for i, kind in enumerate(("iPhone-17-Pro-Max", "iPad-Pro-13-inch-M5-12GB")):
        if os.environ.get("MISSING_REGISTRATION") != kind:
            slots[str(i)] = {"udid": "registered", "runtime": "com.apple.CoreSimulator.SimRuntime.iOS-27-2",
                             "device_type": f"com.apple.CoreSimulator.SimDeviceType.{kind}"}
    print(json.dumps({"slots": slots, "quarantined": {}}))
    sys.exit(0)
if verb == "validate-run":
    sys.exit(0 if os.environ.get("IOS_POOL_RUN_TOKEN") == "active-token" else 32)
assert verb == "run"
assert args[2:4] == ["--runtime", "com.apple.CoreSimulator.SimRuntime.iOS-27-2"]
if os.environ.get("REJECT_DEVICE") in args[5]:
    sys.exit(48)
env = dict(os.environ, IOS_POOL_TASK=args[1], IOS_POOL_RUN_TOKEN="active-token",
           IOS_POOL_UDID="B9036976-ACFD-45F5-B217-E08E104F0393")
sys.exit(subprocess.run(args[args.index("--") + 1:], env=env).returncode)
PY
if Tools/test-ios.sh --pooled test-iphone >"$root/error" 2>&1; then exit 1; fi
grep -q 'requires its own active shared pool reservation' "$root/error"
if IOS_POOL_TASK="$(pool_task test-iphone)" IOS_POOL_UDID=unverified IOS_POOL_RUN_TOKEN=forged \
     Tools/test-ios.sh --pooled test-iphone; then exit 1; fi
no_log 'xcodebuild|simctl'
export REJECT_DEVICE=not-a-device
Tools/test-ios.sh iphone
grep -q 'iPhone-18-Pro' "$LOG"
grep -q 'xcodebuild.*id=B9036976-ACFD-45F5-B217-E08E104F0393 -parallel-testing-enabled NO' "$LOG"
no_log 'simctl (create|boot|bootstatus|erase|delete)'
if REJECT_DEVICE=iPad-Pro-13 Tools/test-ios.sh ipad; then exit 1; fi
no_log 'DerivedData-test-iPad'
for kind in iphone ipad; do
  mkdir -p "Design/screenshots/app-store/$kind"
  printf prior > "Design/screenshots/app-store/$kind/Preview.png"
done
before=$(wc -l < "$LOG")
if MISSING_REGISTRATION=iPad-Pro-13-inch-M5-12GB Tools/app-store-screenshots.sh >"$root/error" 2>&1; then exit 1; fi
grep -q 'missing compatible registered devices.*iPad-Pro-13-inch-M5-12GB' "$root/error"
[ "$(tail -n +"$((before + 1))" "$LOG")" = status ]
for kind in iphone ipad; do
  [ "$(cat "Design/screenshots/app-store/$kind/Preview.png")" = prior ]
done
if REJECT_DEVICE=iPhone-17-Pro-Max Tools/app-store-screenshots.sh; then exit 1; fi
no_log 'only-testing:'
ret=0
FAIL_XCODE=1 Tools/app-store-screenshots.sh || ret=$?
[ "$ret" = 11 ]
grep -q 'xcodebuild.*id=B9036976-ACFD-45F5-B217-E08E104F0393 -parallel-testing-enabled NO.*only-testing:GitIssuesUITests/ScreenshotTests' "$LOG"
grep -q 'simctl status_bar B9036976-ACFD-45F5-B217-E08E104F0393 clear' "$LOG"
no_log 'xcresulttool export'
Tools/app-store-screenshots.sh
for kind in iphone ipad; do
  [ "$(cat "Design/screenshots/app-store/$kind/Preview.png")" = fixture ]
done
grep -q 'iPad-Pro-13-inch-M5-12GB' "$LOG"
no_log 'simctl (create|boot|bootstatus|erase|delete)'
echo "Simulator entry point tests passed"
