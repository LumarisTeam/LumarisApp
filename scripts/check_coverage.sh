#!/usr/bin/env bash
# 运行测试并校验本次生成的 LCOV 报告，再按需判定 80% 覆盖率阈值。
# 不依赖 lcov 或 bc；在临时目录隔离每次运行的报告，测试失败或报告无效时不修改本地报告。
set -u -o pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR" || exit 2

FLUTTER_BIN="${FLUTTER_BIN:-flutter}"
DART_BIN="${DART_BIN:-dart}"
THRESHOLD="${COVERAGE_THRESHOLD:-80}"
REPORT_ONLY="${COVERAGE_REPORT_ONLY:-0}"

FLUTTER_ARGS=()
for arg in "$@"; do
  if [ "$arg" = "--report-only" ]; then
    REPORT_ONLY=1
  else
    FLUTTER_ARGS+=("$arg")
  fi
done

TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ios-club-coverage.XXXXXX")" || {
  echo "无法创建临时目录，覆盖率未验证。" >&2
  exit 2
}
trap 'rm -rf "$TEMP_DIR"' EXIT

REPORT_FILE="$TEMP_DIR/lcov.info"

echo "运行测试并收集覆盖率（独立报告：${TEMP_DIR}）..."
"$FLUTTER_BIN" test --coverage --coverage-path="$REPORT_FILE" ${FLUTTER_ARGS[@]+"${FLUTTER_ARGS[@]}"}
TEST_STATUS=$?
if [ "$TEST_STATUS" -ne 0 ]; then
  echo "测试失败（退出码 ${TEST_STATUS}），未读取或更新本地覆盖率报告。" >&2
  exit "$TEST_STATUS"
fi

CHECK_ARGS=(tool/coverage/coverage_check.dart --report "$REPORT_FILE" --threshold "$THRESHOLD" --root "$ROOT_DIR")
if [ "$REPORT_ONLY" = "1" ]; then
  CHECK_ARGS+=(--report-only)
fi

"$DART_BIN" "${CHECK_ARGS[@]}"
CHECK_STATUS=$?
if [ "$CHECK_STATUS" -eq 2 ]; then
  echo "本次覆盖率报告无效，未更新 coverage/lcov.info。" >&2
  exit 2
fi
if [ "$CHECK_STATUS" -ne 0 ] && [ "$CHECK_STATUS" -ne 1 ]; then
  echo "覆盖率检查异常退出（退出码 ${CHECK_STATUS}），未更新 coverage/lcov.info。" >&2
  exit "$CHECK_STATUS"
fi

# 只有本次报告通过校验才更新本地报告；阈值不足时保留报告以便查看差距。
mkdir -p "$ROOT_DIR/coverage"
TEMP_TARGET="$ROOT_DIR/coverage/lcov.info.tmp.$$"
if cp "$REPORT_FILE" "$TEMP_TARGET" && mv "$TEMP_TARGET" "$ROOT_DIR/coverage/lcov.info"; then
  :
else
  rm -f "$TEMP_TARGET"
  echo "无法写入 coverage/lcov.info。" >&2
  exit 2
fi

exit "$CHECK_STATUS"
