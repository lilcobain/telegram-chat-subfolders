#!/bin/bash
# Run inside a configured, patched Apple Silicon Telegram-iOS checkout.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
test -f Tests/ChatListHarness/BUILD || { echo "Apply the harness overlay first."; exit 1; }
cache="${BUILD_CACHE:-$HOME/Library/Caches/TelegramConcepts}"
mkdir -p "$cache"
sim="${1:-iPhone 18 Pro}"
bazel="$PWD/build-input/bazel-9.2.0-darwin-arm64"
test -x "$bazel" || { echo 'Run Telegram Make.py setup for this checkout first.'; exit 1; }
caffeinate -i "$bazel" --output_user_root="$cache/bazel-root" build //Tests/ChatListHarness:ChatListHarness \
  --jobs=2 --disk_cache="$cache/artifacts" --features=swift.use_global_module_cache \
  --define=buildNumber=1 --//Telegram:disableProvisioningProfiles -c dbg \
  --ios_multi_cpus=sim_arm64 --watchos_cpus=arm64_32 --define=wr_engine_jsc=1 \
  --@build_bazel_rules_swift//swift:copt=-j --@build_bazel_rules_swift//swift:copt=2
app="$PWD/bazel-bin/Tests/ChatListHarness/ChatListHarness_archive-root/Payload/ChatListHarness.app"
test -d "$app"
xcrun simctl bootstatus "$sim" -b
xcrun simctl install "$sim" "$app"
xcrun simctl launch --terminate-running-process "$sim" org.telegram.ChatListHarness
