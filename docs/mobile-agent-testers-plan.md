# 光序 mobile-agent-testers 探索式测试接入方案

当前采用**独立本地目录**运行 [mobile-agent-testers](https://github.com/pierridotite/mobile-agent-testers)。不向光序添加 SDK 或发布依赖，不自动运行 GitHub Actions。下方的云端方案仅供将来评估。

## 本地验证记录

从光序项目根目录进入同级的 `../lumaris-agent-testers`。本地操作说明在该目录的 `LUMARIS.md`，首轮结果在 `runs/guest-20261229/SUMMARY.md`。这两个路径属于独立本地副本。截图及报告不进入主仓库。

- 使用 Flutter 3.47.9 在干净源码副本构建 Android x64、ARM64 及 iOS Simulator Debug 包。原始锁文件的 `luamris_ui` 指向本地相邻目录，严格安装失败。临时副本执行 `flutter pub get` 后按 pubspec.yaml 解析到 Git v0.7.0，再次严格安装通过。主仓锁文件及本机覆盖配置未改。
- 四台模拟器完成游客态检查。Android 两台均为 API 34，iPhone SE 和 iPad Air 使用本机 iOS 27.2。结果来自无模型机器人和本地点按。现有密钥被 Gemini API 拒绝，未生成 Gemini 报告。
- 在独立目录执行 `python3 scripts/lumaris_review.py runs/guest-20261229` 可离线核对截图清单。显式添加 `--send` 才会把这四组截图发给 Gemini 复核，可能产生模型费用。上游 Gemini CLI 的权限测试在本机未通过，本轮不让模型执行本机命令。
- 实际使用的画像、任务和工作流配置以独立目录为准。以下示例适用于新建的上游模板副本。

## 与现有测试体系的分工

| 层级 | 工具 | 运行时机 | 是否阻塞 | 覆盖目标 |
| --- | --- | --- | --- | --- |
| 单元 / 组件 / 性能 | `flutter test`（[ci.yml](../.github/workflows/ci.yml)） | 每次 PR | 是 | 业务逻辑、Store 状态、组件回归 |
| 确定性端到端 | Patrol（[patrol-test-plan.md](patrol-test-plan.md)） | 本地 / 后续独立 CI | 逐步必过 | 启动权限、登录/退出、课表刷新、安全存储 |
| 探索式 UI / 多语言体检 | `mobile-agent-testers`（本方案） | 发版前手动触发 | **否** | 多语言截断、大字体溢出、深浅色对比度、小屏/平板适配、无障碍热区、陌生用户交互死角 |

> 说明：AI 探索结果具有非确定性，可能存在误报，**不可替代 Patrol，也不可作为 PR 合并门禁**。同时，光序冷启动会弹出通知权限弹窗，其实验性 Android Replay（转 Maestro）容易被首次弹窗阻断，暂不依赖 Replay 功能。

## 前置条件

1. **Flutter 版本对齐**：主仓库 [.fvmrc](../.fvmrc) 已固定为 `3.47.9`（与 [ci.yml](../.github/workflows/ci.yml) 及 [release.yml](../.github/workflows/release.yml) 一致）。推送到 `LumarisTeam/LumarisApp` 后，`mobile-agent-testers` 的内置脚本会自动拉取官方 `flutter/flutter` 的 `3.47.9` tag 并完成 Android（debug APK）与 iOS Simulator（debug `.app`）构建，无需额外自定义构建脚本。
2. **关闭启动更新检查**：触发工作流时必须传 `build_args="--dart-define=UPDATE_CHANNEL=appstore"`，防止线上新版本弹窗干扰所有 Agent。
3. **测试账号约束（仅阶段二）**：严禁使用真实学生学号和密码。仅允许使用后端内置测试账号（见 [patrol-test-plan.md](patrol-test-plan.md#账号和日志)，需服务端开启 `TEST_ACCOUNT_ENABLED=true`），并提前确认海外 GitHub Runner 可正常访问 `xauatapi.xauat.site` 与 `luminous.xauat.site`。

---

## 可选云端方案 · 第一步：创建独立公开测试仓

不要把 `mobile-agent-testers` 的脚本混入主仓库，直接基于其模板新建一个公开仓库（如 `LumarisTeam/lumaris-agent-testers` 或个人名下）：

```bash
gh repo create lumaris-agent-testers --public \
  --template pierridotite/mobile-agent-testers --clone
cd lumaris-agent-testers

# 生成加密密钥对、写入 GitHub Secrets 与模型凭据
./setup.sh
```

建议在测试仓库的 **Settings -> Secrets and variables -> Actions -> Variables** 中先配置预算与防循环护栏：

| Variable | 推荐值 | 说明 |
| --- | --- | --- |
| `MAX_BUDGET_USD` | `1.5` | Claude Code 单个 Agent 的预算参数，不限制 Gemini API 费用 |
| `LOOP_LIMIT` | `10` | 连续无新页面变化的最大截图数 |

> 如需使用更低成本的模型（如 Claude Haiku、Gemini CLI、Codex CLI 或 DeepSeek/Qwen/Kimi 等兼容接口），可在触发时通过 `-f model=...` 与对应 API Key Secret 配置，详见上游 `docs/cheaper-models.md`。

---

## 第二步：定制 `personas.json`

上游自带的 20 个 Persona 缺少中文，且包含光序未支持的语种（阿拉伯语 RTL、印地语等）。建议在测试仓中替换 `personas.json` 为以下 6 个贴合光序的画像（均严格遵循上游 `scripts/matrix.py` 格式）：

```json
[
  {
    "id": "zh_small_large",
    "platform": "android",
    "profile": "西建大本科新生，使用小屏 Android 手机并调大了系统字体（130%），第一次打开校园软件。",
    "goal": "浏览首页、课表与设置，检查中文界面是否有文字溢出、按钮遮挡或难以理解的入口。",
    "locale": "zh-CN",
    "geo": [34.2345, 108.9693],
    "device": {
      "name": "Small phone, Android 11, 130% font",
      "profile": "Nexus 5",
      "android_api": 30,
      "font_scale": 1.3,
      "theme": "light"
    }
  },
  {
    "id": "zh_dark_a11y",
    "platform": "android",
    "profile": "视力较弱的高校学生，开启深色模式、高对比度与最大字体（200%）。",
    "goal": "在 200% 字体和深色模式下逐页查看核心界面，确认卡片、底部栏与弹窗按钮均可读可点。",
    "locale": "zh-CN",
    "geo": [34.2345, 108.9693],
    "device": {
      "name": "Pixel 7, Android 14, 200% font, dark",
      "profile": "pixel_7",
      "android_api": 34,
      "font_scale": 2.0,
      "theme": "dark",
      "increase_contrast": true
    }
  },
  {
    "id": "de_long_copy",
    "platform": "android",
    "profile": "德语母语交换生，对生硬翻译、未翻译的中文残留和按钮文案截断非常敏感。",
    "goal": "遍历主标签页与设置子页面，专门排查德语长文案截断、重叠和未本地化的字符串。",
    "locale": "de-DE",
    "geo": [34.2345, 108.9693],
    "device": {
      "name": "Pixel 6, Android 13, 115% font",
      "profile": "pixel_6",
      "android_api": 33,
      "font_scale": 1.15,
      "theme": "light"
    }
  },
  {
    "id": "zh_tablet_android",
    "platform": "android",
    "profile": "习惯用安卓平板看课表和成绩的大学生。",
    "goal": "在宽屏平板布局下检查侧边导航栏（NavigationRail）、课表网格和设置页面的空间利用与对齐。",
    "locale": "zh-CN",
    "geo": [34.2345, 108.9693],
    "device": {
      "name": "Pixel Tablet, Android 14",
      "profile": "pixel_tablet",
      "android_api": 34,
      "font_scale": 1.0,
      "theme": "light"
    }
  },
  {
    "id": "zh_iphone_se",
    "platform": "ios",
    "profile": "使用小屏 iPhone SE 且开启无障碍大字号的在校生，关注底部导航栏与弹窗交互体验。",
    "goal": "在紧凑的 iOS 屏幕上探索首页、课表、成绩和个人页，检查按钮是否被截断或无法点击。",
    "locale": "zh-CN",
    "geo": [34.2345, 108.9693],
    "device": {
      "simulator": "iPhone SE (3rd generation)",
      "ios": 18,
      "text_size": "accessibility-extra-large",
      "theme": "light"
    }
  },
  {
    "id": "en_ipad_dark",
    "platform": "ios",
    "profile": "英语母语国际学生，在深色模式的 iPad 上使用应用，关注排版与英文翻译质量。",
    "goal": "在 iPad 深色模式下走完游客可见的所有主要页面和设置项，记录英文缺失、错位或低对比度问题。",
    "locale": "en-US",
    "geo": [34.2345, 108.9693],
    "device": {
      "simulator": "iPad Air 11-inch (M2)",
      "ios": 18,
      "text_size": "large",
      "theme": "dark"
    }
  }
]
```

---

## 第三步：准备定制 Brief

在测试仓库的 `briefs/` 目录下新增以下文件，分两个阶段推进。

### 阶段一：游客态探索 Brief（`briefs/lumaris-guest.md`）

用于首轮低成本试水，无需配置任何账号 Secret：

```markdown
# Exploratory QA: Lumaris (光序) — Guest Mode

You are testing **Lumaris (光序)**, a campus utility app for students at Xi'an University of Architecture and Technology (XAUAT).

## Startup notes
- On cold launch, the app requests notification permission. Dismiss or deny it and continue.
- You do NOT have a real student account in this run. Never enter credentials, sign in, agree to terms, or submit forms.

## Areas to explore
1. **Bottom / Rail navigation**: Visit all main tabs (Home, Schedule, Score, Profile) and confirm tab switching works cleanly without clipped labels or overlapping floating bars.
2. **Home & Campus tools**: Open guest-accessible tiles, campus map (if prompted for location, test denying permission and verify the page still renders cleanly), and any visible sheets/dialogs.
3. **Schedule**: Check guest empty/local schedule view, custom course creation bottom sheet (open and cancel without saving), and schedule settings.
4. **Login page (validation only)**: Open the login page from Profile. Verify that the submit button is disabled before checking the user agreement, inspect school selector / student mode segmented control / layout under your text size, and leave without submitting.
5. **Profile & Settings**: Explore theme/appearance, language, schedule personalization, about/license/protocol pages.

## Reporting
Read AGENT_BRIEF.md for the device commands, screenshot rules and final report schema. Do not follow generic sign-up or credential retry instructions. Write report.md and findings.json in results/<persona>/.

## What to focus on
- Flutter yellow/black overflow stripes, clipped text, overlapping controls at large text sizes.
- Missing translations or untranslated Chinese/English strings for your device locale.
- Dark mode contrast issues (unreadable text, invisible borders or icons).
- Bottom sheets obscured by the keyboard or system navigation bar.
- Unresponsive taps, dead-end screens, or unexpected crashes.
```

### 阶段二：登录前置 Brief（`briefs/lumaris-sign-in.md`）与登录后探索（`briefs/lumaris-signed-in.md`）

确认阶段一报告质量值得投入后，再启用登录态：

1. 在测试仓 **Secrets** 添加 `TEST_ACCOUNT`（仅放后端内置测试账号，示例格式）：

```text
School: 西安建筑科技大学 (XAUAT)
Mode: 本科生 (Undergraduate)
Username: <BACKEND_TEST_ACCOUNT_USERNAME>
Password: <BACKEND_TEST_ACCOUNT_PASSWORD>
Notes: Built-in backend test account only. Submit the login form at most ONCE. Never include the username or password in any report.
```

2. 仅在登录测试中启用 `SETUP_BRIEF=briefs/lumaris-sign-in.md` 与 `TEST_ACCOUNT`。原版工作流的仓库变量和 Secret 会影响游客任务，切回游客测试前必须移除。

3. `briefs/lumaris-sign-in.md`：

```markdown
# Pre-run setup: sign in to Lumaris (光序) with the test account

Move the app past the notification permission dialog and sign in once using `test_account.md`, then return to the signed-in Home tab so the QA tester's `01.png` starts logged in. Do not write a QA report.

## Controller (use the full script path from your prompt)
- `python3 scripts/setup_ctl.py --platform <android|ios> inspect`
- `python3 scripts/setup_ctl.py --platform <android|ios> tap X Y`
- `python3 scripts/setup_ctl.py --platform <android|ios> tap-type X Y "text"`
- `python3 scripts/setup_ctl.py --platform <android|ios> type "text"`
- `python3 scripts/setup_ctl.py --platform <android|ios> scroll down` (or `scroll up` | `back` | `dismiss-sheet` | `enter` | `wait 2`)
- `python3 scripts/setup_ctl.py --platform <android|ios> done "Home"`
- `python3 scripts/setup_ctl.py --platform <android|ios> blocked "short reason"`

## Steps
1. Run `inspect`. If a system notification permission dialog is shown, tap Deny / Don't allow.
2. Navigate to the **Profile** (个人 / 我的) tab and tap the guest sign-in entry to open the Login page.
3. Read `test_account.md`.
4. Verify XAUAT (西安建筑科技大学), Undergraduate (本科生) and the service URL https://xauatapi.xauat.site/v1. If any cannot be verified, stop with `blocked` before entering credentials.
5. Fill Username and Password with `tap-type`, scroll down if needed, check the user agreement checkbox, and tap Sign In **ONCE**.
6. Wait (`wait 5`, up to 4 times) until the Login page closes and Profile shows the signed-in state.
   - If an authentication error or captcha appears, stop immediately with `blocked` — do NOT retry signing in.
7. Switch back to the **Home** (首页) tab, verify it is unobstructed, then run `done "Home"` and stop immediately.
```

4. `briefs/lumaris-signed-in.md`：

```markdown
# Exploratory QA: Lumaris (光序) — Signed-in Experience

You start on the signed-in Home screen of **Lumaris (光序)** using a built-in backend test account.

## Safety rules
- NEVER write the account username, password, tokens, or raw API responses in your report.
- Do NOT sign out until the very end (or skip signing out so you can finish exploring all tabs).
- Do NOT create, revoke, or modify user access keys (密钥管理).

## Areas to explore
1. **Home**: Check today's courses card, campus bus / electricity / payment / study cards, tile layout, and pull-to-refresh behavior.
2. **Schedule**: Switch to the Schedule tab, trigger manual refresh once (if the grid starts empty, refreshing loads the test account's courses), switch weeks, tap a course card to inspect the detail bottom sheet, and test schedule styling/settings.
3. **Score & Academic progress**: Open Score / GPA / Program completion / Exam views and check charts, cards, and long course names under your locale and text size.
4. **Profile & Settings**: Check signed-in account header, appearance/liquid-glass toggle, theme colors, and sub-pages.

## Reporting
Read AGENT_BRIEF.md for the device commands, screenshot rules and final report schema. Do not follow generic sign-up or credential retry instructions. Write report.md and findings.json in results/<persona>/.

## What to focus on
- Overflow, clipped course titles, unreadable dark-mode colors, broken tablet layouts, missing translations, and stuck loading indicators.
```

---

## 第四步：触发运行与查看报告

### 阶段一：4 台设备试跑游客态（推荐先跑这一条）

```bash
gh workflow run agent-testers.yml \
  -f source_repo=LumarisTeam/LumarisApp \
  -f app_dir=. \
  -f ref=master \
  -f app_id=com.example.ios_club_app \
  -f android_personas=zh_small_large,zh_dark_a11y \
  -f ios_personas=zh_iphone_se,en_ipad_dark \
  -f map=none \
  -f brief=briefs/lumaris-guest.md \
  -f build_args="--dart-define=UPDATE_CHANNEL=appstore"
```

> iOS 的 Bundle ID（`com.example.iosClubApp`）与 Android 包名（`com.example.ios_club_app`）不同，上游工作流会自动从构建出的 `.app` 中读取 iOS Bundle ID，无需分开传参。

### 阶段二：4 台设备跑登录态（发版前手动执行）

> 并发控制在 2~4 台，避免短时间高并发登录触发测试后端限流。

```bash
gh workflow run agent-testers.yml \
  -f source_repo=LumarisTeam/LumarisApp \
  -f app_dir=. \
  -f ref=master \
  -f app_id=com.example.ios_club_app \
  -f android_personas=zh_small_large,de_long_copy \
  -f ios_personas=zh_iphone_se,en_ipad_dark \
  -f map=none \
  -f brief=briefs/lumaris-signed-in.md \
  -f build_args="--dart-define=UPDATE_CHANNEL=appstore"
```

### 回收解密报告与查看可视化页面地图

```bash
# 1. 下载并本地解密所有报告与截图，生成 runs/<run_id>/SUMMARY.md
bash scripts/collect.sh <run_id>

# 2. 在本机浏览器打开所有截屏与点击热力图（数据仅留在本机）
python3 scripts/dashboard.py runs/<run_id>

# 3. 可选：预览要提给主仓库的 GitHub Issue 草案（默认 dry-run）
python3 scripts/draft_issues.py runs/<run_id>
```

---

## 兜底：若需要指定自定义构建命令

内置构建脚本会读取主仓库的 `.fvmrc`。自定义命令会跳过内置 SDK 安装，以下示例仅适用于已将正确版本的 flutter 放入 PATH 的 Runner。若将来主仓库切回非官方 Flutter 分支，可在触发时改用自定义构建命令（注意此时 `build_args` 会被忽略，需把 `--dart-define` 直接写进构建命令）：

```bash
gh workflow run agent-testers.yml \
  -f source_repo=LumarisTeam/LumarisApp \
  -f app_dir=. \
  -f app_id=com.example.ios_club_app \
  -f android_personas=zh_small_large \
  -f ios_personas=none \
  -f android_build="flutter pub get --enforce-lockfile && flutter build apk --debug --target-platform android-x64 --dart-define=UPDATE_CHANNEL=appstore" \
  -f apk_path="build/app/outputs/flutter-apk/app-debug.apk"
```

## 试跑复盘与退出成本

- 跑完 1~2 轮后重点看 3 个指标：**真实有效 UI/多语言 Bug 数量**、**误报比例**、**单轮模型花费**。
- 如果投入产出比不理想，直接删除独立测试仓库和对应 Secrets 即可完全撤出，对主仓库零影响。
