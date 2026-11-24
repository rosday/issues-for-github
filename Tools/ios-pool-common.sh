# Shared helpers for the fixed local Git Issues simulator entry points.
pool_manager() {
  local manager="$HOME/.local/lib/keinois-ios-pool/ios_pool.py"
  if [ ! -f "$manager" ]; then
    echo "Shared iOS simulator pool is not installed; no simulator was changed." >&2
    return 1
  fi
  python3 "$manager" "$@"
}

pool_task() {
  # The physical checkout location makes concurrent worktrees distinct.
  local checkout
  checkout=$(pwd -P | cksum | awk '{ print $1 }')
  printf 'gitissues:%s:%s' "$checkout" "$1"
}

pool_launch() {
  local purpose=$1 device=$2 script=$3
  # Pin a standard iOS 27 runtime; this app cannot test on the installed iOS 26 pool slots.
  # Do not allow a shell with alternate state to allocate against a separate registry.
  (unset IOS_POOL_STATE_DIR
   pool_manager run --task "$(pool_task "$purpose")" \
     --runtime com.apple.CoreSimulator.SimRuntime.iOS-27-2 \
     --device-type "com.apple.CoreSimulator.SimDeviceType.$device" \
     -- "$script" --pooled "$purpose")
}

pool_validate() {
  local purpose=$1
  if [ "${IOS_POOL_TASK:-}" != "$(pool_task "$purpose")" ] ||
     [ -z "${IOS_POOL_RUN_TOKEN:-}" ] || [ -z "${IOS_POOL_UDID:-}" ]; then
    echo "This worker requires its own active shared pool reservation." >&2
    return 1
  fi
  (unset IOS_POOL_STATE_DIR
   pool_manager validate-run --task "$IOS_POOL_TASK" --token "$IOS_POOL_RUN_TOKEN" --udid "$IOS_POOL_UDID" >/dev/null)
}

pool_prepare_keyboard() {
  xcrun simctl spawn "$IOS_POOL_UDID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
}
