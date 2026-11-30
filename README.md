# 光序

这是一个基于 Flutter 的跨平台移动应用程序，旨在提供课程信息、日程安排、成绩查询、校园服务等功能。

## 主要功能

- **课程管理**：展示课程列表，包括课程名称、时间、地点等信息。
- **日程安排**：提供日程设置和展示功能。
- **考试信息**：显示考试安排。
- **待办事项**：管理日常任务。
- **成绩查询**：查看个人成绩。
- **校园巴士信息**：提供校园巴士时刻表。
- **个人资料页面**：展示用户个人信息。
- **链接页面**：提供有用的外部链接。
- **其他功能**：包括电力图表、通知服务等。

## Android 特定功能

- **TodayCoursesWidgetProvider**：提供了一个 AppWidget，用于在 Android 桌面上显示当天的课程。
- **CourseListRemoteViewsService** 和 **CourseListRemoteViewsFactory**：支持 AppWidget 的远程视图服务和数据绑定。
- **暗色主题支持**：所有Android组件均支持暗色主题，能够根据系统设置自动适配亮色和暗色主题。

## 开发环境

- Flutter SDK
- Android Studio / Xcode（根据目标平台）
- Git

## 安装步骤

1. 确保你已经安装了 [Flutter SDK](https://flutter.dev/docs/get-started/install)。
2. 克隆仓库：
   ```bash
   git clone https://gitee.com/luckyfishisdashen/iOSClub.AppMobile.git
   ```
3. 进入项目目录：
   ```bash
   cd iOSClub.AppMobile
   ```
4. 获取依赖：
   ```bash
   flutter pub get
   ```
5. 运行应用：
   ```bash
   flutter run
   ```

## 鸿蒙调试

当前项目使用 `.fvmrc` 指定的鸿蒙 Flutter SDK。鸿蒙开发时，先在项目根目录
启用独立的依赖覆盖配置（若已有自定义 `pubspec_overrides.yaml`，请合并覆盖
映射，保留原有配置）：

```bash
cp ohos/flutter_overrides.yaml pubspec_overrides.yaml
```

该配置将 `material_ui` 和 `cupertino_ui` 指向 CPF-Flutter 的适配版本，固定
提交 `d974d417c718d761ae6b9c341f01bd21350962ac`（`oh-3.47.7-dev`）。
同时接入 `shared_preferences`、`path_provider`、`package_info_plus` 和
`permission_handler` 的鸿蒙实现。安全存储通过
`third_party/flutter_secure_storage_ohos_bridge` 转发到原生加密实现，保留现有
Dart 调用入口。各插件均固定 Git 提交，具体配置见 `ohos/flutter_overrides.yaml`。

`pubspec_overrides.yaml` 已被 Git 忽略，标准 Flutter 的 CI 仍使用 pub.dev 依赖。
切回标准 Flutter SDK 时，移除鸿蒙专用的本地覆盖（未合并其他配置时可直接删除
该文件），再用标准 SDK 运行 `flutter pub get`。适配包直接引用
`TargetPlatform.ohos`，不能用于普通 Flutter SDK。

在 macOS 上安装 DevEco Studio 后，为当前终端配置工具路径：

```bash
export DEVECO_HOME="/Applications/DevEco-Studio.app/Contents"
export DEVECO_SDK_HOME="$DEVECO_HOME/sdk"
export PATH="$DEVECO_HOME/tools/node/bin:$DEVECO_HOME/tools/ohpm/bin:$DEVECO_HOME/tools/hvigor/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"

fvm flutter doctor -v
fvm flutter pub get
hdc list targets
fvm flutter devices
fvm flutter run --debug -d <设备ID>
```

真机需要开启 USB 调试并接受授权；也可以在 DevEco Studio 中启动模拟器。
用 DevEco Studio 打开 `ohos/`，在 Signing Configs 中配置本机调试签名。
签名证书、密码和设备授权信息应保留在本机。

当前已验证的模拟器可以安装未签名 Debug HAP：

```bash
fvm flutter build hap --debug --no-codesign
hdc install ohos/entry/build/default/outputs/default/entry-default-unsigned.hap
hdc shell aa start -a EntryAbility -b com.example.ios_club_app
```

模拟器上的原生集成测试（Python 3 + DevEco Studio + 项目 FVM SDK）：

```bash
python3 scripts/test_ohos.py
# 多设备时显式指定模拟器
python3 scripts/test_ohos.py --device 127.0.0.1:5555
```

脚本构建未签名测试入口、安装到模拟器，并通过 VM Service 运行 Flutter Driver。
测试覆盖偏好存储重载、Hive 关闭后重开、文件读写、安全存储读写删除、应用版本
和首页/我的导航。测试只写入并清理临时测试键、文件和 Box，保留现有账号及课表。
测试结束后安装包仍是测试入口；恢复正常应用时重新执行上面的常规构建与安装命令。
测试入口 `test_driver/app.dart` 另提供 legacy Flutter Driver 交互调试扩展，
生产 `lib/main.dart` 不启用 Driver 扩展。

Dart 断点使用 VS Code / Flutter 调试器；ArkTS 断点和系统日志使用
DevEco Studio 的 Debug / HiLog。只检查构建时使用 `fvm flutter build hap --debug`。

`feedback_sdk` 使用 `third_party/feedback_sdk` 的本地补丁，来源和修改说明见
该目录的 `UPSTREAM.md`。未适配平台跳过设备型号和系统版本采集。
启动必需的基础存储已在模拟器验证。WebView、定位、选图、通知及鸿蒙桌面卡片等
独立功能仍需分别验证和适配；现有 Android/iOS 桌面小组件在鸿蒙上跳过调用。

## env注意

```env
# 可选值: 
# - gitee (默认，使用Gitee发行版更新)
# - appstore (应用商店版本，不检查更新)
UPDATE_CHANNEL=gitee
```

## 打包与发布

1. Windows (msix):

   ```bash
   dart run msix:create --store
   ```

2. Android (apk):
   ```bash
   flutter build apk --obfuscate --split-debug-info=xx --target-platform android-arm64 --split-per-abi
   ```
   
可以加入 `--dart-define=UPDATE_CHANNEL=appstore` 来表明使用应用商店版本
   
3. Android (aab):
   ```bash
   flutter build appbundle --obfuscate --split-debug-info=xx --no-tree-shake-icons --target-platform android-arm64
   ```

4. Web (wasm):

   ```bash
   flutter build web --no-tree-shake-icons --wasm
   ```

5. macOS

   ```bash
   flutter build macos --no-tree-shake-icons --release
   ```
   
6. iOS (ipa):
   ```bash
   flutter build ipa --no-tree-shake-icons
   ```

7. Linux
   ```bash
   flutter build linux
   ```


统一入口是 `scripts/release.sh`。脚本会先执行 `flutter clean` 和 `flutter pub get`，再把产物复制到 `dist/`（可用 `--skip-clean` 跳过清理）。

```bash
# 查看帮助
scripts/release.sh --help

# 构建单个平台，或构建当前主机支持的全部平台
scripts/release.sh build android-apk
scripts/release.sh build android-aab --channel appstore
scripts/release.sh build all --output-dir ./dist
```

支持的目标：`android-apk`、`android-aab`、`ios`、`macos`、`windows`、`linux`、`web` 和 `all`。`all` 会构建 Android、Web 以及当前主机的原生平台；iOS/macOS 需要 macOS + Xcode，Windows/Linux 需要对应操作系统。Windows 目标会在 `flutter build windows` 后运行 `msix:create --store`，Web 目标生成 WASM 压缩包。

`release <target>` 会构建后按渠道分派：`android-apk` 传自建平台，`ios` / `macos` 传 App Store Connect，其余目标只构建不上传。

### 上传到服务器

产物上传到自建发布平台：用 API Key 认证（请求头 `X-API-Key`），先创建 Release，再逐个上传文件。默认只上传 Android APK——App 内更新下载的就是 APK，AAB 只发 Google Play，Apple 的 `.ipa` / `.pkg` 只走 App Store Connect。需要的环境变量：

| 变量 | 说明 |
| --- | --- |
| `RELEASE_SERVER_API` | API 根地址，默认 `http://localhost:5046` |
| `RELEASE_SERVER_API_KEY` | 发布用 API Key（`dlk_` 开头），在管理后台「分发配置 → API 密钥」创建 |
| `RELEASE_APP_ID` | 应用 id，在管理后台应用详情页复制 |
| `RELEASE_CHANNEL_ID` | 渠道 id，在管理后台「渠道管理」复制 |
| `RELEASE_ID` | 展示给用户的版本号，默认取 `pubspec.yaml` 里的 version |
| `RELEASE_NAME` | Release 名称，默认为 `RELEASE_ID` |
| `RELEASE_DESCRIPTION` | Release 说明，可留空 |
| `RELEASE_UPLOAD_NAME_PREFIX` | 上传文件名的前缀，默认 `Downloader` |
| `RELEASE_UPLOAD_PATTERNS` | 上传哪些产物，空格分隔的 glob，默认 `*.apk`；填 `'*'` 可恢复成上传 `dist/` 里的全部文件 |

```bash
RELEASE_SERVER_API='https://appapi.xauat.site' \
RELEASE_SERVER_API_KEY='dlk_...' \
RELEASE_APP_ID='...' \
RELEASE_CHANNEL_ID='...' \
  scripts/release.sh upload-server --output-dir ./dist
```

上传依赖 `curl` 和 `jq`。脚本会先 `GET /api/Release` 确认地址指向 Downloader 后端（返回 JSON 数组），避免把前端站点填进 `RELEASE_SERVER_API`——那种情况下 POST 只会得到 405。每次执行都会在平台上新建一条 Release，重复执行会产生重复记录。

API Key 只具备发布权限：能创建版本、上传安装包，**不能**删除或修改应用/版本/渠道，也不能管理用户，拿不到后台的管理能力。`RELEASE_APP_ID` 和 `RELEASE_CHANNEL_ID` 因此需要从管理后台复制，而不能用这把 Key 去查。创建时明文只显示一次，请立即存进 Secrets；泄露或轮换时，到管理后台停用或删除即可立即失效。

### 上传到 App Store Connect

需要在 App Store Connect 创建 API Key，并准备 `.p8` 文件。脚本通过临时目录让 `xcrun altool` 找到密钥，不会复制或提交密钥到仓库：

```bash
ASC_API_KEY_ID='ABC1234567' \
ASC_ISSUER_ID='YOUR_ISSUER_UUID' \
ASC_API_KEY_PATH="$HOME/keys/AuthKey_ABC1234567.p8" \
  scripts/release.sh release ios
```

`release ios` 会构建 IPA 后直接上传 App Store Connect，不经过自建平台。`release macos` 同理，但必须加 `--asc-cloud-signing`——不加时产物是 `.app` 打的 `.zip`，没有可上传的 `.pkg`，脚本会直接报错。整个流程可先加 `--dry-run` 检查命令而不执行。

只上传已有产物时用 `upload-asc`，它按目标挑选文件并决定 altool 的 `--type`：

| 目标 | 上传的文件 | `altool --type` |
| --- | --- | --- |
| `ios`（默认） | `dist/*.ipa` | `ios` |
| `macos` | `dist/*.pkg` | `osx` |

macOS 上架 App Store 必须先打成 `.pkg`（App Store 导出产物），`flutter build macos` 直接产出的 `.app` 不能提交。

```bash
ASC_API_KEY_ID='ABC1234567' ASC_ISSUER_ID='YOUR_ISSUER_UUID' \
ASC_API_KEY_PATH="$HOME/keys/AuthKey_ABC1234567.p8" \
  scripts/release.sh upload-asc macos --output-dir ./dist
```

#### 先验证 API Key

拿到 Key ID 和 Issuer ID 不等于能用：真正决定成败的是三者是否配对，以及 Key 的角色够不够云端签名。`scripts/verify_asc_key.sh` 直接用 `.p8` 签一个 ES256 JWT 去问 App Store Connect，除了 `openssl` / `curl` / `jq` 不需要额外工具：

```bash
ASC_API_KEY_ID='ABC1234567' \
ASC_ISSUER_ID='YOUR_ISSUER_UUID' \
ASC_API_KEY_PATH="$HOME/keys/AuthKey_ABC1234567.p8" \
  scripts/verify_asc_key.sh com.example.iosClubApp
```

它依次报告三件事，任一项预示失败就以非零码退出：

1. **认证**：Key ID / Issuer ID / `.p8` 是否配对（`401` 即三者不匹配）
2. **签名资源权限**：能否读取证书与描述文件。`403` 可以确定角色不足；但反过来读取成功不代表够用——Developer 角色同样能读，创建描述文件的权限无法在不产生副作用的前提下探测，所以 Key 的角色请直接在 ASC 的 Integrations 页面核对（角色在创建 Key 时选定且不可修改，是 Developer 就得吊销重建）
3. **app 记录**：传入 bundle id 时检查 ASC 里是否存在对应记录，缺失则上传会被拒

本地 `scripts/release-apple.sh --upload` 会在上传前用当前 Key 对真实 Bundle ID 跑一遍这个脚本，app 记录缺失时几秒内就能看到，而不是等构建完再失败。注意脚本只能预测，不能替代真跑一次：签名是否真能签下来，只有 `xcodebuild archive` 走完才算数。

#### 本地签名与上传（Apple 发布走这里）

Apple 的签名依赖本机证书和 Xcode 登录的开发者账号，CI 不再构建 iOS/macOS。用 `scripts/release-apple.sh` 在 macOS 上完成：

```bash
# 只构建：dist/ 下得到 .ipa / .pkg
scripts/release-apple.sh ios macos

# 构建并上传 App Store Connect（进入 TestFlight，不会自动提交审核）
ASC_API_KEY_ID='ABC1234567' ASC_ISSUER_ID='YOUR_ISSUER_UUID' \
  scripts/release-apple.sh ios macos --upload
```

本地签名使用钥匙串里的 `Apple Distribution` 证书；`-allowProvisioningUpdates` 让 Xcode 用登录的账号自动创建/刷新描述文件。因此 API Key 只负责上传，不再需要 Admin / App Manager 级别的签名权限。`.p8` 不放在仓库里，脚本默认到 `~/.appstoreconnect/private_keys/AuthKey_<ID>.p8` 和 `~/keys/AuthKey_<ID>.p8` 查找。

前提：

- 钥匙串里有 Apple Distribution 证书（Xcode → Settings → Accounts 下载）
- 当前 Bundle ID（`com.example.iosClubApp`）对应的 App ID 已在 Developer Portal 注册，且 ASC 里存在 app 记录；Widget 扩展（`...TodayCoursesWidget`）和 App Group（`group.com.example.iosClubApp.widget`）同理
- 上传用的 API Key 能访问该 app

如果坚持在 CI 上云端签名，`scripts/release.sh build ios --asc-cloud-signing` 仍然可用，但要求 Team Key 角色为 Admin 或 App Manager，并且账户里没有签名资产时也能申请到证书。签名用的团队 id 默认从 `*/Runner.xcodeproj/project.pbxproj` 的 `DEVELOPMENT_TEAM` 读取，可用 `ASC_TEAM_ID` 覆盖。

### 推 tag 自动发布（GitHub Actions）

推送 tag（`1.2.1` 或 `v1.2.1`）时，`.github/workflows/release.yml` 会调用 `scripts/release.sh` 完成打包与发布：`prepare` 先解析 tag 并校验版本，随后 `build-android`、`build-linux` 并行构建。Android 的 APK 汇总后上传 Downloader 平台并创建 GitHub Release，Linux 产物只挂 GitHub Release。

Apple 不在 CI 里构建：签名需要本机证书和 Xcode 账号，见上一节的 `scripts/release-apple.sh`。它用 `--channel appstore` 构建（App Store 版本关闭应用内更新检查），产物只送 App Store Connect，不上传 Downloader——自建平台只收 Android APK，AAB 与 Linux 压缩包也不进（`RELEASE_UPLOAD_PATTERNS` 可调整）。

```bash
git tag -a 1.2.2 -m '修复若干已知问题'   # tag 说明会作为发布说明同步到平台和 GitHub
git push github 1.2.2
```

工作流只比较版本号里 `+` 之前的部分（`1.2.2` 对应 `1.2.2+2026090421`）。如果 tag 与 `pubspec.yaml` 的 `version` 不一致，会在任何上传发生之前直接失败——平台上的 `releaseId` 取自 tag、App 内上报的版本取自 `pubspec.yaml`，两者不一致会让更新检查失效。

构建产物：`app-arm64-v8a-release.apk`、`app-armeabi-v7a-release.apk`、`app-x86_64-release.apk`、`app-release.aab`、`ios_club_app-linux-x64.tar.gz`。挂到 GitHub Release 上时会加上版本号前缀（如 `ios_club_app-1.2.2-android-arm64-v8a.apk`），传给 Downloader 的仍是原始文件名（平台只收 APK）。Apple 的 `.ipa` / `.pkg` 由本地脚本产出，只送 App Store Connect，不进 GitHub Release。

需要在仓库 Settings → Secrets and variables → Actions 中配置：

| Secret | 说明 |
| --- | --- |
| `RELEASE_SERVER_API` | Downloader 后端 API 根地址，如 `https://appapi.xauat.site`（不要带 `/api`，也不要填前端站点） |
| `RELEASE_SERVER_API_KEY` | 发布用 API Key（`dlk_` 开头），管理后台创建 |
| `RELEASE_APP_ID` | 应用 id |
| `RELEASE_CHANNEL_ID` | 渠道 id |
| `ANDROID_KEYSTORE_BASE64` | `android/keys/upload-keystore.jks` 的 base64 |
| `ANDROID_KEYSTORE_PASSWORD` | 密钥库密码（`storePassword`） |
| `ANDROID_KEY_ALIAS` | 密钥别名（`keyAlias`，如 `upload`） |
| `ANDROID_KEY_PASSWORD` | 密钥密码（`keyPassword`） |

`ASC_*` 不再需要在 Actions 里配置：Apple 构建与上传都在本地完成，相关凭据通过本机环境变量传入。

生成密钥库的 base64（macOS 用 `base64 -i`，Linux 用 `base64 -w0`）：

```bash
base64 -i android/keys/upload-keystore.jks | tr -d '\n' | pbcopy
```

发布顺序是先上传自建平台、成功之后才创建 GitHub Release。平台上传失败时工作流会失败并且不会创建 Release，避免出现「GitHub 上能看到版本、App 内却检查不到更新」的状态。修复后在 Actions 页面 Re-run 即可；注意重跑会再建一条平台 Release 记录，如果上次已经建过需要先去平台删掉。

也可以手动触发：Actions → Release → Run workflow，但必须选中一个 tag，选分支会在发布前直接报错。

注意：上传到 App Store Connect 只是把构建送进 TestFlight/构建列表，**不会自动提交审核或发布**，这一步仍需在 App Store Connect 里手动完成。

## 贡献指南

欢迎贡献代码和报告问题。请遵循以下步骤：

1. Fork 仓库。
2. 创建新分支。
3. 提交你的更改。
4. 创建 Pull Request。

## 许可证

本项目采用 MIT 许可证。详情请查看 [LICENSE](LICENSE) 文件。
