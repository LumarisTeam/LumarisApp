#!/bin/bash

# 在专用 Android 模拟器上运行一个 Patrol 测试文件。
#
# 用法：E2E_DEVICE=emulator-5584 scripts/run_patrol.sh patrol_test/startup_test.dart
#
# 每次运行前后都恢复快照 patrol-clean，模拟器上的其他改动会丢失，
# 因此只接受模拟器，不要指向日常使用的设备。准备方法见 docs/patrol-test-plan.md。

set -euo pipefail

cd "$(dirname "$0")/.."

SNAPSHOT=patrol-clean
ONLINE_TEST=patrol_test/xauat_session_test.dart
PATROL="${PATROL:-patrol}"

: "${E2E_DEVICE:?请用 E2E_DEVICE 指定专用模拟器，例如 emulator-5584}"
target="${1:?请指定测试文件，例如 patrol_test/startup_test.dart}"

if [[ "$E2E_DEVICE" != emulator-* ]]; then
  echo "只能在模拟器上运行：$E2E_DEVICE" >&2
  exit 1
fi
if [[ ! -f "$target" ]]; then
  echo "找不到测试文件：$target" >&2
  exit 1
fi
# patrol 每次都会读取 .patrol.env 并编译进测试包，免账号用例运行时不得存在。
if [[ "$target" == "$ONLINE_TEST" && ! -f .patrol.env ]]; then
  echo "在线用例需要 .patrol.env" >&2
  exit 1
fi
if [[ "$target" != "$ONLINE_TEST" && -e .patrol.env ]]; then
  echo "免账号用例运行时不得存在 .patrol.env" >&2
  exit 1
fi

restore() {
  # 模拟器控制台失败时只输出 KO，返回码仍为 0。
  local output
  output="$(adb -s "$E2E_DEVICE" emu avd snapshot load "$SNAPSHOT" 2>&1)" || true
  if [[ "$output" != *OK* || "$output" == *KO* ]]; then
    echo "恢复快照 $SNAPSHOT 失败：$output" >&2
    return 1
  fi
  adb -s "$E2E_DEVICE" wait-for-device
}

cleanup() {
  local status=$?
  trap - EXIT
  rm -f .patrol.env
  restore || status=1
  exit "$status"
}

restore
trap cleanup EXIT
trap 'exit 130' INT TERM

"$PATROL" test \
  --device "$E2E_DEVICE" \
  --target "$target" \
  --dart-define=UPDATE_CHANNEL=appstore
