#!/usr/bin/env bash

# Build Flutter artifacts and optionally upload them to a server or App Store Connect.
# Credentials are read from environment variables; nothing sensitive belongs in git.

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUTPUT_DIR="${RELEASE_OUTPUT_DIR:-${PROJECT_ROOT}/dist}"
UPDATE_CHANNEL="${UPDATE_CHANNEL:-gitee}"
DRY_RUN="false"
SKIP_CLEAN="false"
ASC_CLOUD_SIGNING="false"
LOCAL_SIGNING="false"
ASC_SIGNING_ARGS=()
BUILD_LOCK_DIR="${PROJECT_ROOT}/.build/release.lock"

log() { printf '[release] %s\n' "$*"; }
warn() { printf '[release] WARNING: %s\n' "$*" >&2; }
die() { printf '[release] ERROR: %s\n' "$*" >&2; exit 1; }

run() {
  if [[ "${DRY_RUN}" == "true" ]]; then
    printf '+ '
    printf '%q ' "$@"
    printf '\n'
  else
    "$@"
  fi
}

# flutter clean and generated platform files are shared by every target in a
# checkout. Lock before either is touched, even when --skip-clean is used.
acquire_build_lock() {
  [[ "${DRY_RUN}" != "true" ]] || return 0
  mkdir -p "$(dirname "${BUILD_LOCK_DIR}")"
  if ! mkdir "${BUILD_LOCK_DIR}" 2>/dev/null; then
    local owner="unknown"
    [[ ! -f "${BUILD_LOCK_DIR}/pid" ]] || owner="$(cat "${BUILD_LOCK_DIR}/pid")"
    die "已有发布构建锁（PID ${owner}）：${BUILD_LOCK_DIR}。请等待构建结束；若进程已退出，确认没有构建运行后再删除该锁目录。"
  fi
  trap 'rm -f "${BUILD_LOCK_DIR}/pid"; rmdir "${BUILD_LOCK_DIR}"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  printf '%s\n' "$$" > "${BUILD_LOCK_DIR}/pid"
}

run_logged() {
  local log_path="$1"; shift
  if [[ "${DRY_RUN}" == "true" ]]; then
    run "$@"
    return 0
  fi
  local status
  if "$@" 2>&1 | tee "${log_path}"; then
    return 0
  else
    status=$?
    warn "构建命令失败（退出码 ${status}），完整日志：${log_path}"
    if grep -Eq 'build\.db.*(disk I/O error|database is locked)|database is locked' "${log_path}"; then
      warn "Xcode 构建数据库读写失败。请检查磁盘空间、目录权限，以及是否有其他构建或清理任务正在操作缓存；本次独立缓存已保留在日志同级目录。"
    fi
    return "${status}"
  fi
}

copy_artifacts() {
  if [[ "${DRY_RUN}" == "true" ]]; then
    printf '+ copy artifacts to %q\n' "${OUTPUT_DIR}"
    return 0
  fi
  mkdir -p "${OUTPUT_DIR}"
  "$@"
}

usage() {
  cat <<'EOF'
Usage:
  scripts/release.sh build <target> [options]
  scripts/release.sh upload-server [options]
  scripts/release.sh upload-asc [target] [options]
  scripts/release.sh release <target> [options]

Targets:
  android-apk   Android APK (split per ABI)
  android-aab   Android App Bundle
  ios           iOS IPA (requires macOS, Xcode and signing)
  macos         macOS application
  windows       Windows MSIX (run on Windows)
  linux         Linux application (run on Linux)
  web           WebAssembly web build
  all           Build every target supported by the current host

Options:
  --output-dir DIR       Artifact directory (default: ./dist)
  --channel NAME         UPDATE_CHANNEL dart define (default: gitee)
  --skip-clean           Do not run flutter clean before building
  --asc-cloud-signing    Build ios/macos via xcodebuild cloud signing (CI, needs an ASC API key)
  --local-signing        Build ios/macos with the Mac's keychain + Xcode account (local release)
  --dry-run              Print commands without executing them
  --help                 Show this help

Server API upload environment variables:
  RELEASE_SERVER_API       API root (default: http://localhost:5046)
  RELEASE_SERVER_API_KEY   Publish API key from the admin console (sent as X-API-Key)
  RELEASE_APP_ID           Application id, copy it from the admin console
  RELEASE_CHANNEL_ID       Channel id, copy it from the admin console
  RELEASE_ID               Release id shown to users (default: pubspec version)
  RELEASE_NAME             Release name (default: <platform> <version>)
  RELEASE_DESCRIPTION      Release description (optional)
  RELEASE_UPLOAD_PATTERNS  Space separated globs to publish, e.g. '*.apk *.aab'
                           (default: *.apk — the release server serves Android APK only)

App Store Connect environment variables:
  ASC_API_KEY_ID         App Store Connect API key ID
  ASC_ISSUER_ID          App Store Connect issuer ID
  ASC_API_KEY_PATH       Path to the .p8 private key file
  ASC_BUNDLE_TYPE        Override the altool --type value (ios or osx)
  ASC_TEAM_ID            Apple team id (default: read from the Xcode project)

upload-asc targets:
  ios                    Upload the .ipa (default)
  macos                  Upload the .pkg produced by an App Store export

Distribution channels:
  release android-apk    Build, then publish to the release server
  release ios | macos    Build, then upload to App Store Connect
  release <other>        Build only — those targets are distributed elsewhere

Examples:
  scripts/release.sh build android-aab --channel appstore
  scripts/release.sh release ios --output-dir ./dist
  RELEASE_SERVER_API_KEY='dlk_...' \
    RELEASE_APP_ID=... RELEASE_CHANNEL_ID=... \
    scripts/release.sh upload-server
  ASC_API_KEY_ID=ABC ASC_ISSUER_ID=... ASC_API_KEY_PATH=./private/AuthKey_ABC.p8 \
    scripts/release.sh upload-asc ios

  ASC_API_KEY_ID=ABC ASC_ISSUER_ID=... ASC_API_KEY_PATH=./private/AuthKey_ABC.p8 \
    scripts/release.sh build ios --asc-cloud-signing --channel appstore

  # 本地发版（证书在钥匙串里，Xcode 已登录开发者账号）：
  scripts/release-apple.sh ios --upload
EOF
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

flutter_args=(--no-tree-shake-icons "--dart-define=UPDATE_CHANNEL=${UPDATE_CHANNEL}")

require_asc_key() {
  [[ -n "${ASC_API_KEY_ID:-}" ]] || die "Set ASC_API_KEY_ID before using --asc-cloud-signing"
  [[ -n "${ASC_ISSUER_ID:-}" ]] || die "Set ASC_ISSUER_ID before using --asc-cloud-signing"
  [[ -n "${ASC_API_KEY_PATH:-}" ]] || die "Set ASC_API_KEY_PATH before using --asc-cloud-signing"
  [[ -f "${ASC_API_KEY_PATH}" ]] || die "ASC API key file not found: ${ASC_API_KEY_PATH}"
  ASC_SIGNING_ARGS=(
    -allowProvisioningUpdates
    -authenticationKeyPath "$(cd "$(dirname "${ASC_API_KEY_PATH}")" && pwd)/$(basename "${ASC_API_KEY_PATH}")"
    -authenticationKeyID "${ASC_API_KEY_ID}"
    -authenticationKeyIssuerID "${ASC_ISSUER_ID}"
  )
}

apple_team_id() {
  local platform_dir="$1" team="${ASC_TEAM_ID:-}"
  if [[ -z "${team}" ]]; then
    team="$(sed -n 's/.*DEVELOPMENT_TEAM = \([A-Za-z0-9]*\);.*/\1/p' "${PROJECT_ROOT}/${platform_dir}/Runner.xcodeproj/project.pbxproj" | head -1)"
  fi
  [[ -n "${team}" ]] || die "Could not determine the Apple team id, set ASC_TEAM_ID"
  printf '%s' "${team}"
}

# 本地签名不向 App Store Connect 要证书：证书和私钥必须已经在钥匙串里，
# 描述文件由 Xcode 用登录的开发者账号自动创建/刷新（-allowProvisioningUpdates）。
require_local_signing_identity() {
  local identities
  command -v security >/dev/null 2>&1 || die "security is required to check local signing identities"
  identities="$(security find-identity -v -p codesigning 2>/dev/null || true)"
  if ! grep -q 'Apple Distribution' <<<"${identities}"; then
    die "钥匙串里没有 Apple Distribution 证书：先在 Xcode → Settings → Accounts 登录开发者账号并下载证书，或改用 --asc-cloud-signing"
  fi
  log "本地签名证书：$(grep 'Apple Distribution' <<<"${identities}" | head -1 | sed 's/^ *[0-9]*) //')"
}

write_export_options() {
  local plist="$1" team="$2"
  cat > "${plist}" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>teamID</key>
	<string>${team}</string>
	<key>destination</key>
	<string>export</string>
	<key>uploadSymbols</key>
	<true/>
</dict>
</plist>
PLIST
}

# Archive + export driven by xcodebuild directly: flutter build ipa cannot pass
# the -authenticationKey* flags through. Cloud signing asks App Store Connect to
# create/refresh certificates from the API key (CI); local signing uses the
# keychain and the Xcode account instead (release from a Mac).
build_apple_signed() {
  local target="$1"
  local platform_dir="${target}"
  local workspace="${PROJECT_ROOT}/${platform_dir}/Runner.xcworkspace"
  local archive_path="${PROJECT_ROOT}/build/${platform_dir}/Runner.xcarchive"
  local export_dir="${PROJECT_ROOT}/build/${platform_dir}/asc-export"
  local options_plist="${PROJECT_ROOT}/build/${platform_dir}/ExportOptions.plist"
  local destination build_session

  [[ "$(uname -s)" == "Darwin" ]] || die "${target} builds require macOS and Xcode"
  require_command flutter
  require_command xcodebuild

  if [[ "${LOCAL_SIGNING}" == "true" ]]; then
    require_local_signing_identity
    ASC_SIGNING_ARGS=(-allowProvisioningUpdates)
  else
    require_asc_key
  fi

  if [[ "${target}" == "ios" ]]; then
    destination="generic/platform=iOS"
  else
    destination="generic/platform=macOS"
  fi

  # Avoid sharing Xcode's default Runner database with IDE builds or a previous
  # failed archive. Keep logs outside build/ so flutter clean cannot erase them.
  if [[ "${DRY_RUN}" == "true" ]]; then
    build_session="${PROJECT_ROOT}/.build/apple-release/${target}.DRY_RUN"
  else
    mkdir -p "${PROJECT_ROOT}/.build/apple-release"
    build_session="$(mktemp -d "${PROJECT_ROOT}/.build/apple-release/${target}.XXXXXX")"
  fi
  log "Apple 构建日志与独立缓存：${build_session}"

  # --config-only still runs pod install and writes Generated.xcconfig; the
  # archive below performs the actual build, including the Dart AOT step.
  run_logged "${build_session}/configure.log" flutter build "${target}" --release --config-only "${flutter_args[@]}"

  if [[ "${DRY_RUN}" != "true" ]]; then
    mkdir -p "$(dirname "${archive_path}")"
    write_export_options "${options_plist}" "$(apple_team_id "${platform_dir}")"
  fi
  run_logged "${build_session}/archive.log" xcodebuild -workspace "${workspace}" -scheme Runner -configuration Release \
    -destination "${destination}" -archivePath "${archive_path}" \
    -derivedDataPath "${build_session}/DerivedData" \
    -resultBundlePath "${build_session}/Archive.xcresult" \
    archive "${ASC_SIGNING_ARGS[@]}"

  if [[ "${DRY_RUN}" != "true" ]]; then
    rm -rf "${export_dir}"
    mkdir -p "${export_dir}"
  fi
  run_logged "${build_session}/export.log" xcodebuild -exportArchive -archivePath "${archive_path}" \
    -exportOptionsPlist "${options_plist}" -exportPath "${export_dir}" \
    "${ASC_SIGNING_ARGS[@]}"

  if [[ "${DRY_RUN}" == "true" ]]; then
    printf '+ copy %s artifact from %q to %q\n' "${target}" "${export_dir}" "${OUTPUT_DIR}"
    return 0
  fi

  local artifact
  if [[ "${target}" == "ios" ]]; then
    artifact="$(find "${export_dir}" -type f -name '*.ipa' -print -quit)"
    [[ -n "${artifact}" ]] || die "No .ipa produced in ${export_dir}"
    cp "${artifact}" "${OUTPUT_DIR}/"
  else
    # An App Store export for macOS emits a signed .pkg; keep an ASCII name for CI.
    artifact="$(find "${export_dir}" -type f -name '*.pkg' -print -quit)"
    [[ -n "${artifact}" ]] || die "No .pkg produced in ${export_dir}"
    cp "${artifact}" "${OUTPUT_DIR}/ios_club_app-macos.pkg"
  fi
  rm -rf "${build_session}/DerivedData"
  log "Exported $(basename "${artifact}")"
}

build_target() {
  local target="$1"
  mkdir -p "${OUTPUT_DIR}"

  if [[ ( "${ASC_CLOUD_SIGNING}" == "true" || "${LOCAL_SIGNING}" == "true" ) &&
        ( "${target}" == "ios" || "${target}" == "macos" ) ]]; then
    build_apple_signed "${target}"
    log "Built ${target} artifacts in ${OUTPUT_DIR}"
    return 0
  fi

  case "${target}" in
    android-apk)
      require_command flutter
      run flutter build apk --release "${flutter_args[@]}" --split-per-abi
      copy_artifacts find "${PROJECT_ROOT}/build/app/outputs/flutter-apk" -maxdepth 1 -type f -name '*.apk' -exec cp {} "${OUTPUT_DIR}/" \;
      ;;
    android-aab)
      require_command flutter
      run flutter build appbundle --release "${flutter_args[@]}"
      copy_artifacts cp "${PROJECT_ROOT}/build/app/outputs/bundle/release/app-release.aab" "${OUTPUT_DIR}/"
      ;;
    ios)
      [[ "$(uname -s)" == "Darwin" ]] || die "iOS builds require macOS and Xcode"
      require_command flutter
      run flutter build ipa --release "${flutter_args[@]}"
      copy_artifacts cp "${PROJECT_ROOT}/build/ios/ipa/"*.ipa "${OUTPUT_DIR}/"
      ;;
    macos)
      [[ "$(uname -s)" == "Darwin" ]] || die "macOS builds require macOS"
      require_command flutter
      run flutter build macos --release "${flutter_args[@]}"
      # The bundle is named after PRODUCT_NAME (macos/Runner/Configs/AppInfo.xcconfig),
      # so look it up instead of assuming a fixed file name.
      local app_path
      app_path="$(find "${PROJECT_ROOT}/build/macos/Build/Products/Release" -maxdepth 1 -type d -name '*.app' -print -quit 2>/dev/null || true)"
      if [[ "${DRY_RUN}" == "true" ]]; then
        printf '+ zip -qry %q %q\n' "${OUTPUT_DIR}/ios_club_app-macos.zip" "${app_path:-<product>.app}"
      else
        [[ -n "${app_path}" ]] || die "macOS app bundle not found under build/macos/Build/Products/Release"
        (cd "$(dirname "${app_path}")" && run zip -qry "${OUTPUT_DIR}/ios_club_app-macos.zip" "$(basename "${app_path}")")
      fi
      ;;
    windows)
      [[ "$(uname -s)" == "MINGW"* || "$(uname -s)" == "MSYS"* || "$(uname -s)" == "CYGWIN"* ]] || die "Windows builds require Windows"
      require_command flutter
      run flutter build windows --release "${flutter_args[@]}"
      require_command dart
      (cd "${PROJECT_ROOT}" && run dart run msix:create --store)
      copy_artifacts find "${PROJECT_ROOT}/build/windows" -type f -name '*.msix' -exec cp {} "${OUTPUT_DIR}/" \;
      ;;
    linux)
      [[ "$(uname -s)" == "Linux" ]] || die "Linux builds require Linux"
      require_command flutter
      run flutter build linux --release "${flutter_args[@]}"
      if [[ "${DRY_RUN}" == "true" ]]; then
        printf '+ tar -czf %q %q\n' "${OUTPUT_DIR}/ios_club_app-linux-x64.tar.gz" "${PROJECT_ROOT}/build/linux/x64/release/bundle"
      else
        (cd "${PROJECT_ROOT}/build/linux/x64/release/bundle" && run tar -czf "${OUTPUT_DIR}/ios_club_app-linux-x64.tar.gz" .)
      fi
      ;;
    web)
      require_command flutter
      run flutter build web --release --wasm "${flutter_args[@]}"
      if [[ "${DRY_RUN}" == "true" ]]; then
        printf '+ zip -qry %q %q\n' "${OUTPUT_DIR}/ios_club_app-web.zip" "${PROJECT_ROOT}/build/web"
      else
        (cd "${PROJECT_ROOT}/build/web" && run zip -qry "${OUTPUT_DIR}/ios_club_app-web.zip" .)
      fi
      ;;
    *) die "Unknown target: ${target}" ;;
  esac
  log "Built ${target} artifacts in ${OUTPUT_DIR}"
}

build_all() {
  local targets=(android-apk android-aab web)
  case "$(uname -s)" in
    Darwin) targets+=(ios macos) ;;
    Linux) targets+=(linux) ;;
    MINGW*|MSYS*|CYGWIN*) targets+=(windows) ;;
  esac
  local target
  for target in "${targets[@]}"; do
    build_target "${target}"
  done
}

# 发布平台用 X-API-Key 认证，不再是登录换 JWT。
# 这里把状态码和响应体分开取出，好把「密钥无效」「权限不足」和平台自身故障区分开——
# 这三种情况在 CI 里的排查方向完全不同，混成一句 curl 退出码会很难定位。
api_post() {
  local url="$1"; shift
  local response http_code body
  response="$(curl -sS -X POST -w $'\n%{http_code}' "${url}" \
    -H "X-API-Key: ${RELEASE_SERVER_API_KEY}" "$@")" || die "Could not reach ${url}"
  http_code="${response##*$'\n'}"
  body="${response%$'\n'*}"
  case "${http_code}" in
    2*) printf '%s' "${body}" ;;
    401) die "Publish server rejected the API key (401): the key is wrong, disabled or expired. Check RELEASE_SERVER_API_KEY" ;;
    403) die "API key is not allowed to publish (403): it is not a publish-scoped key, check the admin console" ;;
    405) die "POST ${url} returned 405: RELEASE_SERVER_API does not point at the Downloader backend. Use the API root such as https://appapi.xauat.site (no /api suffix, not the frontend site)" ;;
    *) die "POST ${url} failed (HTTP ${http_code}): ${body}" ;;
  esac
}

upload_server() {
  local api="${RELEASE_SERVER_API:-http://localhost:5046}"
  [[ -n "${RELEASE_SERVER_API_KEY:-}" ]] || die "Set RELEASE_SERVER_API_KEY before uploading"
  [[ -n "${RELEASE_APP_ID:-}" ]] || die "Set RELEASE_APP_ID before uploading"
  [[ -n "${RELEASE_CHANNEL_ID:-}" ]] || die "Set RELEASE_CHANNEL_ID before uploading"
  # 自建平台只服务 Android APK：App 内更新下载的就是 APK，AAB 只发 Google Play，
  # Apple 的 ipa/pkg 只送 App Store Connect。要改收哪些产物时用下面这个变量。
  local -a patterns=()
  if [[ -n "${RELEASE_UPLOAD_PATTERNS:-}" ]]; then
    read -r -a patterns <<<"${RELEASE_UPLOAD_PATTERNS}"
  else
    patterns=('*.apk')
  fi
  local files=() pattern
  for pattern in "${patterns[@]}"; do
    while IFS= read -r -d '' file; do files+=("${file}"); done \
      < <(find "${OUTPUT_DIR}" -maxdepth 1 -type f -name "${pattern}" -print0)
  done
  # --dry-run 不产出任何产物，空目录不该在这里报错（和 upload_asc 的处理保持一致）。
  if ((${#files[@]} == 0)) && [[ "${DRY_RUN}" != "true" ]]; then
    die "No artifact matching ${patterns[*]} in ${OUTPUT_DIR}; run build first"
  fi
  require_command curl
  require_command jq

  # 先确认 base URL 指向的确实是 Downloader 后端。填成前端站点时 POST 会得到
  # 405（静态托管只允许 GET/HEAD），报错信息里却看不出是地址问题，所以在这里拦。
  if [[ "${DRY_RUN}" != "true" ]]; then
    local probe_file probe_code
    probe_file="$(mktemp "${TMPDIR:-/tmp}/release-probe.XXXXXX")"
    probe_code="$(curl -sS -o "${probe_file}" -w '%{http_code}' --max-time 20 \
      -H 'Accept: application/json' "${api%/}/api/Release" 2>/dev/null || true)"
    if [[ "${probe_code}" != "200" ]] || ! jq -e 'type == "array"' "${probe_file}" >/dev/null 2>&1; then
      rm -f "${probe_file}"
      die "RELEASE_SERVER_API=${api%/} is not the Downloader backend: GET /api/Release returned HTTP ${probe_code:-000} and was not a JSON array. Use the API root such as https://appapi.xauat.site"
    fi
    rm -f "${probe_file}"
  fi

  local release_id="${RELEASE_ID:-}"
  if [[ -z "${release_id}" ]]; then
    release_id="$(sed -n 's/^version:[[:space:]]*\([^+[:space:]]*\).*/\1/p' "${PROJECT_ROOT}/pubspec.yaml" | head -1)"
  fi
  [[ -n "${release_id}" ]] || die "Set RELEASE_ID or add a version to pubspec.yaml"
  local release_name="${RELEASE_NAME:-}"
  [[ -n "${release_name}" ]] || release_name="${release_id}"

  if [[ "${DRY_RUN}" == "true" ]]; then
    printf '+ POST %s/api/Release (X-API-Key redacted, appId=%q releaseId=%q)\n' "${api%/}" "${RELEASE_APP_ID}" "${release_id}"
    printf '+ POST %s/api/Soft/upload for %d artifact(s) matching %s (channelId=%q)\n' "${api%/}" "${#files[@]}" "${patterns[*]}" "${RELEASE_CHANNEL_ID}"
    return 0
  fi

  local release_json release_db_id file platform upload_name
  release_json="$(api_post "${api%/}/api/Release" \
    -H 'Content-Type: application/json' \
    -d "$(jq -nc --arg name "${release_name}" --arg description "${RELEASE_DESCRIPTION:-}" \
      --arg releaseId "${release_id}" --arg appId "${RELEASE_APP_ID}" \
      '{name:$name,description:$description,releaseId:$releaseId,appId:$appId}')")"
  release_db_id="$(jq -r '.id // empty' <<<"${release_json}")"
  [[ -n "${release_db_id}" && "${release_db_id}" != "null" ]] || die "Server did not return a release id"

  for file in "${files[@]}"; do
    platform="$(basename "${file}")"
    upload_name="${RELEASE_UPLOAD_NAME_PREFIX:-Downloader} ${platform}"
    api_post "${api%/}/api/Soft/upload" \
      -F "name=${upload_name}" \
      -F "description=${RELEASE_SOFT_DESCRIPTION:-${platform}}" \
      -F "releaseId=${release_db_id}" \
      -F "channelId=${RELEASE_CHANNEL_ID}" \
      -F "file=@${file}" | jq .
  done
  log "Uploaded ${#files[@]} artifact(s) to ${api%/}"
}

upload_asc() {
  local target="${1:-ios}" pattern bundle_type artifact
  case "${target}" in
    ios) pattern='*.ipa'; bundle_type='ios' ;;
    macos) pattern='*.pkg'; bundle_type='osx' ;;
    *) die "upload-asc supports ios or macos, got: ${target}" ;;
  esac

  [[ -n "${ASC_API_KEY_ID:-}" ]] || die "Set ASC_API_KEY_ID before uploading"
  [[ -n "${ASC_ISSUER_ID:-}" ]] || die "Set ASC_ISSUER_ID before uploading"
  [[ -n "${ASC_API_KEY_PATH:-}" ]] || die "Set ASC_API_KEY_PATH before uploading"
  [[ -f "${ASC_API_KEY_PATH}" ]] || die "ASC API key file not found: ${ASC_API_KEY_PATH}"
  require_command xcrun
  artifact="$(find "${OUTPUT_DIR}" -maxdepth 1 -type f -name "${pattern}" -print -quit 2>/dev/null || true)"
  if [[ -z "${artifact}" ]]; then
    # --dry-run 不产出 .pkg，这里不该因此报错。
    if [[ "${DRY_RUN}" == "true" ]]; then
      printf '+ upload the first %s in %q to App Store Connect (not built in dry-run)\n' "${pattern}" "${OUTPUT_DIR}"
      return 0
    fi
    if [[ "${target}" == "macos" ]]; then
      die "No ${pattern} artifact found in ${OUTPUT_DIR}; macOS needs --asc-cloud-signing to export a .pkg"
    fi
    die "No ${pattern} artifact found in ${OUTPUT_DIR}; build ${target} first"
  fi
  # altool discovers AuthKey_<ID>.p8 from a fixed private_keys directory.
  # Use a temporary directory so callers can keep keys anywhere on disk.
  local auth_dir key_name
  auth_dir="$(mktemp -d "${TMPDIR:-/tmp}/ios-club-asc.XXXXXX")"
  key_name="AuthKey_${ASC_API_KEY_ID}.p8"
  mkdir -p "${auth_dir}/private_keys"
  ln -s "$(cd "$(dirname "${ASC_API_KEY_PATH}")" && pwd)/$(basename "${ASC_API_KEY_PATH}")" "${auth_dir}/private_keys/${key_name}"
  local upload_status=0
  (cd "${auth_dir}" && run xcrun altool --upload-app --type "${ASC_BUNDLE_TYPE:-${bundle_type}}" --file "${artifact}" \
    --api-key "${ASC_API_KEY_ID}" --api-issuer "${ASC_ISSUER_ID}") || upload_status=$?
  rm -rf "${auth_dir}"
  ((upload_status == 0)) || return "${upload_status}"
  log "Uploaded ${artifact} to App Store Connect"
}

# release all 时缺某个平台的产物是正常的，缺就跳过；显式指定单个目标时不走这里，
# 交给 upload_asc 报错，免得静默漏掉一次发布。
upload_asc_if_built() {
  local target="$1" pattern
  case "${target}" in
    ios) pattern='*.ipa' ;;
    macos) pattern='*.pkg' ;;
    *) die "upload_asc_if_built only handles ios or macos, got: ${target}" ;;
  esac
  if [[ -n "$(find "${OUTPUT_DIR}" -maxdepth 1 -type f -name "${pattern}" -print -quit)" ]]; then
    upload_asc "${target}"
  else
    log "Skipping App Store Connect upload: no ${pattern} in ${OUTPUT_DIR}"
  fi
}

parse_options() {
  while (($#)); do
    case "$1" in
      --output-dir) (($# >= 2)) || die "--output-dir requires a value"; OUTPUT_DIR="$2"; shift 2 ;;
      --channel) (($# >= 2)) || die "--channel requires a value"; UPDATE_CHANNEL="$2"; flutter_args=(--no-tree-shake-icons "--dart-define=UPDATE_CHANNEL=${UPDATE_CHANNEL}"); shift 2 ;;
      --skip-clean) SKIP_CLEAN="true"; shift ;;
      --asc-cloud-signing) ASC_CLOUD_SIGNING="true"; shift ;;
      --local-signing) LOCAL_SIGNING="true"; shift ;;
      --dry-run) DRY_RUN="true"; shift ;;
      --help|-h) usage; exit 0 ;;
      *) die "Unknown option: $1" ;;
    esac
  done
}

main() {
  (($# > 0)) || { usage; exit 2; }
  [[ "$1" == "--help" || "$1" == "-h" ]] && { usage; exit 0; }
  local action="$1"; shift
  local target=""
  if [[ "${action}" == "build" || "${action}" == "release" ]]; then
    (($# > 0)) || die "${action} requires a target"
    target="$1"; shift
  elif [[ "${action}" == "upload-asc" && $# -gt 0 && "$1" != -* ]]; then
    target="$1"; shift
  fi
  parse_options "$@"

  if [[ "${OUTPUT_DIR}" != /* ]]; then
    OUTPUT_DIR="${PROJECT_ROOT}/${OUTPUT_DIR}"
  fi

  # 允许从任意子目录调用（例如在 scripts/ 里执行）。注意 flutter 只会把「它自己
  # 进程」的 cwd 向上切到项目根，脚本进程的 cwd 不变，所以脚本要自己切；否则下面
  # 裸调 xcodebuild 的 "-workspace ios/Runner.xcworkspace" 会指向错误目录。
  # 相对的 ASC_API_KEY_PATH 语义属于调用者，必须先按调用时的 cwd 解析成绝对路径。
  if [[ -n "${ASC_API_KEY_PATH:-}" && "${ASC_API_KEY_PATH}" != /* && -e "${ASC_API_KEY_PATH}" ]]; then
    ASC_API_KEY_PATH="$(cd "$(dirname "${ASC_API_KEY_PATH}")" && pwd)/$(basename "${ASC_API_KEY_PATH}")"
  fi
  cd "${PROJECT_ROOT}"

  if [[ "${action}" == "build" || "${action}" == "release" ]]; then
    acquire_build_lock
  fi

  if [[ "${SKIP_CLEAN}" != "true" && ( "${action}" == "build" || "${action}" == "release" ) ]]; then
    require_command flutter
    run flutter clean
    run flutter pub get
  fi

  case "${action}" in
    build) [[ "${target}" == "all" ]] && build_all || build_target "${target}" ;;
    upload-server) upload_server ;;
    upload-asc) upload_asc "${target:-ios}" ;;
    release)
      if [[ "${target}" == "all" ]]; then build_all; else build_target "${target}"; fi
      # 两条渠道彼此独立：自建平台只收 Android APK，Apple 的产物只送 App Store Connect，
      # 其余目标只构建、不上传。
      if [[ "${target}" == "android-apk" || "${target}" == "all" ]]; then
        upload_server
      else
        log "Skipping release server upload: ${target} is not distributed there"
      fi
      case "${target}" in
        ios | macos) upload_asc "${target}" ;;
        all)
          upload_asc_if_built ios
          upload_asc_if_built macos
          ;;
      esac
      ;;
    help) usage ;;
    *) die "Unknown action: ${action}" ;;
  esac
}

main "$@"
