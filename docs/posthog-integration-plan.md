# 光序 PostHog 接入评估与实施计划

评估日期：2026-12-04。范围：现有 Flutter 客户端的产品使用分析。

**结论：可以接入，建议先做匿名产品分析，再按需求扩展。** 项目具备统一入口、Riverpod 状态管理和集中路由，无需重构业务架构。首期建议覆盖 Android、iOS、macOS；Windows/Linux 单独验证后启用，Web 跟随应用自身的 Web 适配进度。本计划不包含实际 SDK 安装或数据上报。

## 1. 可行性与项目现状

| 检查项 | 项目证据 | 判断与后续动作 |
| --- | --- | --- |
| Flutter / Dart | 本机 SDK 缓存显示 Flutter 3.47.9、Dart 3.13.7；`pubspec.yaml` 要求 Dart >=3.11；发布工作流固定 Flutter 3.47.9 | 本机及发布配置满足 PostHog 6.x 的 Flutter >=3.41 要求 |
| Apple 工具链 | 本机 Xcode 27.2；iOS/macOS 工程均引用 `FlutterGeneratedPluginSwiftPackage`；无 Podfile | 已采用 SPM，符合 6.x 的 SPM 和 Xcode >=26 要求 |
| 系统最低版本 | iOS 工程存在 15.0、18.6 和推荐版本配置；生成的插件包声明 iOS 17.0；macOS 工程为 12.0 | 已见配置不低于 SDK 所需 iOS 15 / macOS 12，但应核对各 Target 和构建配置的实际生效值，避免误认为应用当前支持 iOS 15 |
| Android | `android/app/build.gradle` 使用 Java/Kotlin 17、Flutter 默认 minSdk；本机 Flutter 默认 minSdk 为 24；主 Manifest 有网络权限 | 高于 SDK 6.x 的 minSdk 23；仍需依赖解析及实际构建验证 |
| 平台范围 | 存在 Android、iOS、macOS、Windows、Linux、Web 相关配置或判断 | SDK 覆盖上述平台；Windows/Linux 核心分析仍为实验性支持；SDK 支持 Web 不代表应用已完成 Web 兼容 |
| 依赖现状 | `pubspec.yaml` / `pubspec.lock` 未包含 PostHog；已有匿名反馈 SDK | 未见直接依赖冲突；反馈 SDK 继续承担反馈功能，分析单独封装 |
| 路由 | `MaterialApp.router`、`GoRouter`、`StatefulShellRoute.indexedStack`；macOS 详情页的 Navigator 策略不同 | 页面统计需覆盖分支切换与详情页，不能只挂一个根 Navigator observer |
| 隐私与授权 | 有 `hasAcceptedAgreement` 和协议页，未见独立分析开关；`docs/privacy.md` 未说明 PostHog | 增加独立分析选择及版本记录，升级用户也默认关闭 |

当前公开包页面显示 `posthog_flutter 6.3.0`。实施时重新核对版本，优先选择验证通过的 6.x 并提交锁文件；同时检查原生传递依赖解析结果。[官方包与平台说明](https://pub.dev/packages/posthog_flutter)、[6.x 工具链和系统要求](https://posthog.com/docs/libraries/flutter/migration)。

本评估依据源代码、配置和本机工具版本；尚未添加依赖、构建应用或连接真实 PostHog 项目，最终兼容性以阶段一验证结果为准。

## 2. 首期目标与边界

首期回答三个问题：用户常用哪些功能，教务登录/课表导入在哪一步失败，以及版本更新后使用情况是否变化。

- 采集稳定页面名和少量明确的业务结果事件，支持活跃趋势、功能使用、导入漏斗和回访分析。
- 使用 SDK 的随机安装标识，不用学号、邮箱、姓名、设备广告标识，也不调用账号 `identify`。同一用户跨设备不会自动合并；活跃和回访指标代表同意分析的安装实例。
- 首期关闭会话回放、自动交互采集、异常自动上传、日志上传、问卷和推送相关采集；功能开关与 A/B 测试另行评估。
- 不在后台任务、小组件进程或教务自动重登中重复初始化和统计前台行为。

## 3. 接入设计

### 3.1 服务与配置

新增可替换的 `AnalyticsService` 接口、PostHog 实现和空实现，通过 Riverpod 注入。页面与业务层只依赖接口，集中维护事件名称、属性类型和允许上报的字段，单元测试使用 fake。

构建参数建议为 `POSTHOG_ENABLED`、`POSTHOG_PROJECT_TOKEN`、`POSTHOG_HOST`、`APP_ENV`。默认关闭，缺少配置或不在平台允许列表时使用空实现。测试与生产使用独立 PostHog 项目；普通 debug 构建不上报生产数据。客户端只放可公开的项目 token，不放个人 API key 或管理凭据。同步改造 `.github/workflows/release.yml` 和 `scripts/release-apple.sh` 的参数传递。

在 `PrefsService` 可用后读取分析选择；已同意用户在首帧后的独立任务中初始化，初始化失败捕获并记录简短上下文，不阻塞主流程。新用户同意后再初始化。初始化幂等，处理并发开关、初始化途中撤回、页面销毁和重复监听；不缓存或补传同意前发生的事件。初始化完成后可记录当时可见页面。

按锁定版本逐项审查 SDK 的默认网络行为，关闭非首期功能及不需要的 flags 预加载；采用手动初始化并关闭原生自动初始化。Apple 端还要检查推送预热的原生配置，避免仅关闭 Dart 层后仍有自动行为。配置 API 以[官方 Flutter 文档](https://posthog.com/docs/libraries/flutter)为准。

### 3.2 分析选择与撤回

增加独立的分析设置，建议状态为 `unknown / granted / denied`，同时保存同意版本和时间。现有 `hasAcceptedAgreement` 只表示已有协议状态，不能直接迁移为 `granted`。

首次适当时机展示可跳过的使用分析说明，设置页始终提供开关。拒绝或撤回后仍可使用全部业务功能。拒绝时不初始化 SDK，也不发网络请求；撤回先关闭业务发送入口，再执行 SDK 停止采集和清理流程，验证离线队列不会在下次启动或重新同意后补发。不要把 `reset()` 当作清空队列的保证；若 SDK 没有满足要求的清理方式，该项必须在上线前解决。撤回不自动删除已上传数据，应提供单独的服务端删除处理流程。

`docs/privacy.md` 应补充分析目的、字段、SDK、服务区域、保存期限和撤回/删除方式。`lib/ui/pages/protocol_page/protocol_page.dart` 实际打开 `app.xauat.site/protocols/...` 的线上正文，因此还要同步发布线上协议；只改本地文件不会改变应用内显示。发版前按最终配置核对商店隐私声明和 SDK 隐私清单。

### 3.3 页面与业务事件

优先从 GoRouter 当前可见路由统一映射稳定页面名，集中上报 `$screen`；覆盖根路由、分支切换、返回、替换、深链和 macOS 分支详情。相邻相同页面去重，后台页面不计数。若使用 observer，需要分别验证各 Navigator，不能同时保留另一套自动页面采集。禁止把完整 URI、query、`extra` 或内嵌 WebView URL作为页面属性。

业务事件在实际操作或结果确定的位置发出，避免放进 `build()`。对教务自动恢复登录、后台刷新和用户主动操作区分来源；初期登录漏斗只统计用户主动登录。

| 事件 | 触发时机 | 允许的业务属性 |
| --- | --- | --- |
| `$screen` | 前台可见页面变化 | 固定页面名，如 `home`、`schedule`、`score`、`settings` |
| `login_started` | 用户提交登录 | `login_method` 固定枚举 |
| `login_completed` | 主动登录结果确定 | `result`、白名单 `failure_reason` |
| `course_import_started` | 用户开始导入 | `source`：`education_api / html / warehouse` |
| `course_import_completed` | 数据成功写入或最终失败 | `source`、`result`、`duration_bucket`、`course_count_bucket`、白名单 `failure_reason` |
| `campus_feature_opened` | 用户打开校园功能 | `feature`：电费/校园卡/校车/地图等固定枚举 |
| `course_reminder_changed` | 用户成功修改提醒设置 | `enabled` |

业务公共属性仅允许 `app_version`、`build_number`、`environment`、`schema_version` 和必要的平台枚举。失败原因只用 `network / auth / parse / unsupported / unknown` 等固定值，不传原始异常。

禁止上报学号、密码、token、Cookie、姓名、联系方式、成绩、课程正文、卡号、二维码、宿舍号、精确位置、反馈正文和网页内容。学校维度首期不采集，确有分析需求时再评估。SDK 自动附带的设备/系统属性及服务端 IP/地理处理也要单独审查；业务字段白名单不能替代这项检查。

### 3.4 标识生命周期

首期以安装实例为统计单位，退出登录不视为新安装，不主动按账号合并用户。撤回再同意、清除数据和重装后的标识行为须在平台实测，并在指标说明中记录。若后续需要账号分析，再设计服务端提供的非敏感随机账号 ID、账号切换和退出时的 `reset`，避免把两个账号的数据归到一起。

## 4. 分阶段任务与预计工作量

以下为单人开发粗估，不含商店审核、线上协议发布协调和网络基础设施调整。

| 阶段 | 交付内容 | 预计 |
| --- | --- | --- |
| 一：兼容性验证 | 测试项目 token/host；临时分支安装 SDK；依赖解析；Android、iOS、macOS 构建；各平台发送一条测试事件；国内校园网与移动网络连通性测试 | 0.5–1 天 |
| 二：基础设施与授权 | 服务接口/空实现；配置注入；手动初始化；独立开关与持久化；撤回与队列处理；协议文案及多语言资源 | 1–2 天 |
| 三：首批统计 | 页面映射和去重；上述业务事件；事件字典；测试项目中的仪表盘与漏斗 | 1–1.5 天 |
| 四：验证与灰度 | 自动测试；隐私抓包；性能及离线验证；测试渠道发布；观察事件质量后逐步扩大 | 1–1.5 天 |

合计约 3.5–6 个工作日。Windows/Linux 作为后续独立验收项，验证成功才加入平台允许列表；Web 需额外处理 JS 初始化及与应用 Web 兼容有关的问题，不纳入上述估算。

主要修改位置：

- 新增 `lib/core/services/analytics_service.dart`、PostHog/空实现和事件定义，必要时独立为 `core/analytics/` 目录。
- `lib/main.dart`：首帧后初始化入口；`lib/routes/router.dart`、`lib/main_app.dart`：可见页面统计。
- `lib/state/app_states.dart`、`settings_store.dart`、`prefs_keys.dart`：分析选择与版本；重新生成相关 Freezed 文件。
- `lib/ui/pages/setting_page/setting_page.dart` 及适当的授权入口：说明和开关；`lib/l10n/*.arb`：各支持语言文案，通过 `flutter gen-l10n` 生成代码。
- 登录提交入口、课表导入入口和完成回调、提醒设置入口：按事件字典接入，业务服务自动登录流程不混入主动登录漏斗。
- `pubspec.yaml` / 锁文件、Android Manifest、Apple plist、发布脚本与工作流：依赖、原生默认行为和构建参数。
- `docs/privacy.md`、线上隐私政策、事件字典与测试文件：同步维护。

## 5. 验证与上线标准

1. **授权门控**：新安装、旧用户升级、拒绝、撤回后重启，抓包均没有 PostHog 请求；包括 SDK 默认配置、原生预热和 flags 请求。初始化途中撤回也满足要求。
2. **数据边界**：登录、成绩、校园卡、地图、WebView 导入场景逐一检查请求体；没有敏感字段、完整 URL 或原始异常；检查 SDK 默认设备属性和服务端位置处理。
3. **页面准确性**：首屏、Tab 往返、详情 push/pop、macOS 侧栏、深链、前后台切换的事件数量符合预期，重建不重复计数。
4. **业务准确性**：成功/失败各一条结果；自动重登不进入主动登录漏斗；导入结果以本地写入完成为准；取消操作另行定义，不当作未知错误。
5. **稳定性与队列**：断网、超时、错误 host/token 不影响业务；断网恢复不会无限重试或积压；撤回后旧队列不再上传；退出桌面应用的关闭流程有时间上限。
6. **自动化与构建**：`test/unit/` 验证门控、属性过滤和幂等初始化；`test/widget/` 验证开关和路由计数。测试名遵循 `should_ when_` 规则；运行相关测试、`flutter analyze` 和各目标平台构建，再按项目规范运行全量测试及覆盖率检查，目标 80%+。
7. **性能**：与未接入版本比较启动、页面切换、流量和包体；记录差异，不让分析请求阻塞首帧或功能操作。
8. **灰度和回退**：先在测试渠道观察至少一个完整使用周期，再扩大发布；保留构建总开关和空实现。紧急停采需要可用的独立运行时策略或发布关闭版，不能只依赖编译参数立即影响已安装客户端，也不依赖 PostHog 自身网络下发停采命令。

仪表盘先建立：同意分析安装实例的活跃/回访趋势、页面使用分布、主动登录漏斗、分来源课表导入漏斗；统一按环境与版本过滤。估算月事件量为“参与统计的日活安装数 × 每日人均事件数 × 30”，根据实测调整事件频率、保存期限和预算，再核对[当前官方计费](https://posthog.com/pricing)。

## 6. 实施前需确定的配置

- PostHog 项目及其准确的 ingestion host；测试和生产项目 token。
- 数据服务区域与保存期限；校园网可达性不佳时是否需要代理。代理仅改善连接，不改变数据最终存储地区，使用 6.x 时需正确转发新采集端点和认证头，参见[迁移说明](https://posthog.com/docs/libraries/flutter/migration)。
- 首期是否采用上述默认方案：Android/iOS/macOS、独立自愿授权、安装实例分析、关闭回放与账号识别。
- 线上隐私政策的维护入口，以及服务端查询/删除数据的执行负责人。

这些配置影响实施和上线，本轮可行性评估与计划编写不依赖账号凭据。
