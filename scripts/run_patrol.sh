#!/bin/bash

# 在专用模拟器上运行一个 Patrol 测试文件。
#
# Android：E2E_DEVICE=emulator-5584 scripts/run_patrol.sh patrol_test/startup_test.dart
# iOS：    E2E_DEVICE=lumaris-patrol-base scripts/run_patrol.sh patrol_test/startup_test.dart
#
# 每次都从干净状态开始：Android 在运行前后恢复快照 patrol-clean，模拟器上的
# 其他改动会丢失；iOS 克隆基准模拟器，用完删除，基准模拟器本身不会改动。
# 不要指向日常使用的设备。准备方法见 docs/patrol-test-plan.md。

set -euo pipefail

cd "$(dirname "$0")/.."

SNAPSHOT=patrol-clean
IOS_BASE_PREFIX=lumaris-patrol-
ONLINE_TEST=patrol_test/xauat_session_test.dart
PATROL="${PATROL:-patrol}"

: "${E2E_DEVICE:?请用 E2E_DEVICE 指定专用模拟器，例如 emulator-5584 或 lumaris-patrol-base}"
target="${1:?请指定测试文件，例如 patrol_test/startup_test.dart}"

case "$E2E_DEVICE" in
  emulator-*) platform=android ;;
  "$IOS_BASE_PREFIX"*) platform=ios ;;
  *)
    echo "只能使用 Android 模拟器或名称以 $IOS_BASE_PREFIX 开头的 iOS 模拟器：$E2E_DEVICE" >&2
    exit 1
    ;;
esac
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

restore_android() {
  # 模拟器控制台失败时只输出 KO，返回码仍为 0。
  local output
  output="$(adb -s "$E2E_DEVICE" emu avd snapshot load "$SNAPSHOT" 2>&1)" || true
  if [[ "$output" != *OK* || "$output" == *KO* ]]; then
    echo "恢复快照 $SNAPSHOT 失败：$output" >&2
    return 1
  fi
  adb -s "$E2E_DEVICE" wait-for-device
}

ios_clone=""

prepare_ios() {
  local base ios_version language
  read -r base ios_version < <(
    xcrun simctl list devices --json | python3 -I -c '
import json, sys
for runtime, devices in json.load(sys.stdin)["devices"].items():
    for device in devices:
        if device["name"] == sys.argv[1] and device.get("isAvailable"):
            version = runtime.split("iOS-")[-1].split("-")
            print(device["udid"], ".".join(version[:2]))
            raise SystemExit
' "$E2E_DEVICE"
  ) || true
  if [[ -z "${base:-}" ]]; then
    echo "找不到 iOS 模拟器：$E2E_DEVICE" >&2
    return 1
  fi

  ios_clone="$(xcrun simctl clone "$base" "$E2E_DEVICE-run-$$")"
  xcrun simctl bootstatus "$ios_clone" -b >/dev/null
  # Patrol 只能识别部分系统语言的权限弹窗，不包括中文。
  language="$(xcrun simctl spawn "$ios_clone" defaults read -g AppleLanguages | tr -d '() \n"')"
  if [[ "$language" != en* ]]; then
    echo "iOS 模拟器的系统语言必须是英语，当前为 $language" >&2
    return 1
  fi
  device_args=(--device "$ios_clone" --ios "$ios_version")
}

cleanup() {
  local status=$?
  trap - EXIT
  rm -f .patrol.env
  if [[ "$platform" == android ]]; then
    restore_android || status=1
  elif [[ -n "$ios_clone" ]]; then
    xcrun simctl shutdown "$ios_clone" >/dev/null 2>&1 || true
    xcrun simctl delete "$ios_clone" || status=1
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

device_args=(--device "$E2E_DEVICE")
if [[ "$platform" == android ]]; then
  restore_android
else
  prepare_ios
fi

"$PATROL" test \
  "${device_args[@]}" \
  --target "$target" \
  --dart-define=UPDATE_CHANNEL=appstore
