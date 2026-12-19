# Pulse 通用产品分析平台 · 技术设计

[需求与协议](spec.md) · [实施计划](plan.md) · [测试](test.md) · [任务](task.md)

状态为拟议设计。本文只规划独立服务、SDK、管理端和两个业务项目的接入。当前变更不创建服务、不接通生产环境、不改动任何业务代码。

## 1. 现状与架构取舍

参考光序提交 `b69f046d`、MarketOurs 提交 `ee1bcc4` 及调研时工作树。MarketOurs 的路径均相对于其自身仓库，实施时需要按实际分支复核。

| 事实 | 设计决定 | 成本与替代条件 |
|---|---|---|
| 光序使用 Flutter、Riverpod、GoRouter，MarketOurs 移动端有相同基础 | 共用 pulse_flutter，路由与状态管理适配可选，业务事件放各自项目 | SDK 必须在两套依赖锁下独立编译 |
| Luminous 是 Go/Gin，MarketOurs 是 ASP.NET Core；两个管理后台账号边界不同 | 建独立服务与后台，HTTP 协议先行。现有后台可放带项目路径的入口，目标站重新鉴权 | 增加部署和账号管理，避免复制两套分析代码 |
| 原有[接入评估](../../docs/posthog-integration-plan.md)以 PostHog 为目标 | 沿用匿名优先、独立授权、路由去重原则；不安装其 SDK，不继承其特殊字段或托管依赖 | SDK 队列、配置、隐私处理与计算正确性由本平台承担 |
| 首期缺少生产事件量基线 | 单个 Go 模块化服务 + PostgreSQL + 可独立运行的 worker + 静态 Dashboard | 首期不依赖消息队列、Redis 或 ClickHouse；在实测出现瓶颈后拆分 |

```mermaid
flowchart LR
    L[光序 Flutter] --> F[Flutter SDK]
    M[MarketOurs Flutter] --> F
    W[MarketOurs Web] --> J[Browser SDK]
    B[业务后端] --> O[持久化待投递事实]
    F --> I[采集 API]
    J --> I
    O --> I
    I --> V[解析凭据和定义校验]
    V --> DB[(PostgreSQL)]
    DB --> A[聚合与保留 Worker]
    A --> DB
    UI[独立 Dashboard] --> C[管理和分析 API]
    C --> DB
    C --> R[发布配置]
    R --> F
    R --> J
```

### 建议的独立仓库边界

| 目录 | 责任 |
|---|---|
| `apps/server/cmd/{api,worker,migrate}` | 进程入口、优雅停机、迁移锁与版本检查 |
| `apps/server/internal/{iam,project,ingest,registry,privacy}` | 管理身份、范围授权、事件校验、删除 |
| `apps/server/internal/{analytics,aggregation,storage,config}` | 查询编译、重算、仓储接口和配置发布 |
| `apps/dashboard` | React、TypeScript、Vite、shadcn/ui、TanStack Query/Table、ECharts |
| `sdks/{flutter,javascript}` | 共享语义、独立实现。后续按需求增加 react、go、dotnet |
| `packages/{protocol,schema,fixtures,codegen}` | OpenAPI、事件定义格式、正反样例、生成 Dart/TS/Go 定义 |
| `templates/{general,utility,community}` | 可复制模板，项目保存自己的快照和指标映射 |
| `deploy、examples、docs` | Compose、网关、备份恢复、示例与发布手册 |

平台协议定义类型和字段限制。各业务仓库保存项目事件源文件及版本，发布到平台字典。后台可调整名称说明、启停、采样与展示配置，不直接编辑已发布类型。生成物包含 schema 摘要，CI 校验生成前后差异。新增第三个项目只提供事件和指标定义，不向分析引擎添加项目条件分支。

## 2. 客户端数据流（S02–S05、S15）

### 2.1 授权与身份状态机

```text
unknown ──明确同意──> granted ──撤回──> denied
   └────跳过或拒绝───────────────────> denied
denied ──再次同意──> granted（新一代队列、标识和会话）
```

1. 业务设置保存选择、说明版本、时间和授权代次。SDK 启动先读取本地选择。未获准时空实现不建立分析库、不生成身份、不获取配置、不联网。业务协议、教务登录、注册成功都不隐含分析授权。
2. 已同意时，首帧之后异步准备存储、加载未过期配置和恢复队列；首次登记删除凭证可离线等待。启动前已获授权的计时点可以本地暂存。SDK 初始化幂等，同一应用仅有一个发送器。
3. 每次异步工作捕获授权代次。入队、开始发送及提交回调都复核。撤回时先关闭入口、递增代次，取消定时器及未完成请求，清除队列、缓存、身份映射和会话。已抵达服务端的数据可另行删除。保留的删除回执或凭证与采集存储分离，仅供用户请求。
4. 重新同意不恢复旧事件。旧版客户端若无当前所需授权版本则暂停。设置页提供说明、开关、删除入口和状态，Flutter 通过 ARB 与 gen-l10n，Web 使用项目现有 i18n。
5. SDK 身份、队列与配置缓存按 endpoint、项目应用环境的稳定别名及授权代次隔离。Key 轮换需验证仍为同一范围。应用升级保留发生时 SDK 版本、构建号和配置快照。

### 2.2 SDK 公开面与可靠性

| API | 语义 |
|---|---|
| initialize / optIn / optOut / clear | 初始化与选择；clear 仅清本地待发送内容，不替代撤回或服务端删除 |
| track / page / startTimer / endTimer | 本地非阻塞提交。按定义检查、采样、生成 UUID 和序号；计时器以尝试 ID 区分并发 |
| setContext / setUserProperties | 仅复制允许属性；上下文后续变化不修改队列历史 |
| identify / reset | P1 项目开关 + 业务端验证；reset 切换本地身份，与撤回及删除分离 |
| flush / refreshConfig | 有界等待，返回批次结果摘要；失败不向业务 UI 抛出未处理异常 |

Flutter 存 SQLite，Web 存 IndexedDB。队列表至少包含 local_id、scope、consent_epoch、event_id、occurred_at、context_snapshot、payload、attempts、next_retry_at、lease_until。写入后才算本地可靠接收。若禁用浏览器持久化，退到受限内存并显示本地诊断，不阻塞应用。

- 前台每 30 秒或积累 20 条时触发，恢复网络、转后台、下次启动时补发。单次上限见[协议](spec.md)。单请求超时 10 秒。后台只做尽力而为的 flush，不能依赖退出回调。
- 每实例最多 2000 条，7 天过期。满时先删过期，再淘汰最旧低优先级曝光和性能，最后淘汰最旧普通事件；记录各类丢弃计数。重要业务结果优先，仍不承诺故障下零丢失。
- 事务领取一批并放置 30 秒租约。多 Tab 或多 isolate 只允许一个持有者。超时回收，重发原 ID。Web 通知其他标签页撤回，发送前再读持久化授权代次。sendBeacon 无逐条响应时不得标成功。
- Web 每标签页独立 session，匿名实例可共享。SPA 只听最终可见路由；后台标签不累计停留。移动端前台时长累加可验证的可见区间，崩溃缺失的尾段不补足 30 分钟。
- 客户端允许列表 ∩ 已发布事件 ∩ 远程启用 ∩ 当前授权才可采集。核心漏斗默认 100%。高频诊断按项目、环境、采样组、实例固定分桶，曝光与匹配点击使用相同分桶；记采样版本。未采样的详情访问可独立计算浏览量。混合采样版本分组展示，不直接放大去重人数。

### 2.3 真实接入位置

| 应用与位置 | 接入动作与边界 |
|---|---|
| 光序 [main.dart](../../lib/main.dart)、[main_app.dart](../../lib/main_app.dart)、[PerfTracer](../../lib/core/utils/perf_tracer.dart) | 读取选择、首帧后初始化；提取允许的阶段差值，不传日志。原生后台任务不创建用户会话 |
| [router.dart](../../lib/routes/router.dart)、[移动导航](../../lib/platform/mobile/bottom_navigation.dart) | 根路由与分支、返回、深链和桌面详情统一生成一个可见页面流。按路由实例在本地去重，外发固定名称，QuickPayment 重定向不双计 |
| [ActionExecutor](../../lib/features/actions/action_executor.dart) | run 入口和所有终态由同一包装记录，登录拦截、重复触发及浏览器降级保留枚举。小组件点击和业务到达为两件事 |
| [登录页](../../lib/ui/pages/login_page/login_page.dart)、[ScheduleStore](../../lib/state/schedule_store.dart) | 表单本地校验后记录提交，20 秒超时只结束一次；课表等待有效请求发布，组件同步、通知安排失败不推翻已发布结果 |
| [HTML 导入](../../lib/ui/pages/schedule_list_page/html_import_webview_page.dart)、[仓库导入](../../lib/ui/pages/schedule_list_page/warehouse_import_webview_page.dart) | 解析为空、映射失败、保存错误与应用失败分段；禁止转发 URL、脚本结果、诊断报告 |
| [付款码](../../lib/ui/pages/payment_page/payment_qr_page.dart)、[设置](../../lib/ui/pages/setting_page/setting_page.dart) | 用户打开与 ticker 刷新分开；提醒和分析设置各自处理，撤回本身不作分析事件 |
| MarketOurs `app/mobile_app/lib/router/app_router.dart`、`pages/home/home_screen.dart`、`pages/post/{create_post_screen,post_detail_screen}.dart` | 跳过启动、OAuth 与身份回调；可见卡片计时；编辑草稿恢复和真正发布分开 |
| MarketOurs `app/webapp/src/App.tsx`、`pages/{home,hot,post,admin}`、`services/{postService,fileService}.ts` | /admin 在初始化和路由监听两处排除，SPA StrictMode 重挂不双计，列表虚拟化按本地内容键去重。业务请求拦截器不复制 headers 或响应 |
| MarketOurs `api/MarketOurs.WebAPI/MarketOurs.DataAPI/Services/PostService.cs` | 在实际写入事务中登记允许的事实，提交后异步发送。开发 SQLite 和生产候选 PostgreSQL 分别验证事务回滚 |

## 3. 数据接收与可靠写入（S01、S03、S04、S08）

1. 网关分开采集与管理域名，限制传输体、解压体、请求时间和并发。Web 仅放行已登记站点的采集跨域请求，不共用后台 Cookie。限流按项目、应用、Key 与临时来源桶组合，校园共享出口不能只按 IP 全局限制。
2. 解析 Key 得到不可变 scope，检查来源、环境状态和配额。公开 Key 可以被复制，客户端数据永远是自报行为，不作为计费、权限或可信事实。忽略任何伪造可信身份的尝试并拒绝对应事件。
3. 校验信封，按位置解析事件。检查主体登记和删除状态、定义版本与字段。日志只有请求 ID、受控错误码、数量、耗时。非法事件不写原文隔离库。
4. 单个有效批次在事务中按稳定顺序检查主体删除锁、插入去重记录、写入新事件、登记待重算范围。并发冲突读取已有摘要返回 duplicate 或 id_conflict。同批重复 ID 也按输入位置明确区分。事务回滚返回临时错误。
5. 提交成功后才回 200。去重摘要覆盖规范化事件和发生时上下文，不包含 sent_at、batch_id、传输顺序。已确认记录在定义退役后仍能安全识别。服务端 14 天去重期长于客户端 7 天重试期。
6. Worker 领取脏分区，在同一快照下按受影响实例、日期重新计算，原子替换结果。使用任务版本号，处理期间出现新事件不得误清新任务。重跑不累加。查询端显示数据水位和最后一次成功聚合时间。

### 3.1 服务端事件与身份关联

MarketOurs 后端先校验分析授权与主体，然后把经允许的最小事实与业务数据在同一数据库事务中保存到本地 outbox。仅对需要此保证的项目启用；不得在该事务中调用 Pulse。平台停机不阻止正常发帖。若 outbox 本地写入风险无法满足业务可用性，先关闭该功能，明确舍弃服务端事实完整性。

- 每个事实以项目、事实类型和 operation_id 保证业务唯一，投递重试复用 event_id。业务端必须校验客户端传入的操作关联，不能单凭 operation_id 认领他人操作。未授权或撤回后的积压任务丢弃。7 天未确认转到脱敏运维计数并停止重放。
- 可信 API 使用服务端 Key 调用 `POST /v1/identities/link`，提交已验证的项目随机 subject_ref、安装绑定证明、有效起点和一次性请求 ID。`/v1/identities/unlink` 关闭区间。关联与撤销均幂等。业务端校验当前账号，平台验证该项目允许的来源关系，同一安装同一时刻最多一个账号。
- 服务端事件信封使用 subject_ref，允许省略 anonymous_id、session_id、sequence。发生时关联生效且可验证时按 person 统计，否则按匿名实例或排除在已识别视图之外。受信来源不参与前台 DAU。身份表按项目环境隔离，跨产品不匹配。

## 4. PostgreSQL 逻辑模型（S01、S04、S10、S13）

所有业务时间为 timestamptz，统计日期为项目当地 date，ID 默认 UUID，明细内部流水可用 bigint。下表“范围”指 project_id + environment_id，来源范围额外含 application_id。环境属于项目，应用通过 application_environments 绑定允许的环境，保证同项目跨端使用同一环境 ID。

| 表组 | 关键列与约束 | 主要访问方式 |
|---|---|---|
| workspaces、accounts、workspace_members | workspace_id、account_id、role；成员组合唯一 | 列出可进入的工作空间 |
| projects、project_members | workspace_id、slug、timezone、identity_mode、status；空间内 slug 唯一 | 项目权限、时区、禁用状态 |
| applications、environments、application_environments | 项目内应用和环境各有唯一 slug；组合外键限定同项目 | 识别 SDK 与可信来源 |
| api_keys | 来源范围、key_id、摘要、kind、prefix、expires_at、revoked_at | 凭据轮换，明文只在创建时展示 |
| event_definitions、property_definitions | 项目、event_name、event_version 唯一；属性名、类型、条件、枚举、来源、状态 | 发布校验器和 SDK 类型 |
| config_versions | 来源范围、revision 唯一、parent、schema_digest、effective_at、author、snapshot | 发布只读快照，回滚创建更高修订号 |
| installations、persons、person_identities | 来源范围、anonymous_id、删除验证值、首次/最后活动；范围内 subject_ref 唯一；绑定区间互斥 | 身份解析、按主体清理 |
| events | occurred_at、internal_id 联合主键，来源范围、event_id、event_name、event_version、received_at、匿名或主体引用、session_id、sequence、platform、app_version、result、duration_ms、properties JSONB | 月分区，事件名+时间、实例+时间、会话+序号均加范围前缀；按真实慢查询增索引 |
| event_dedup | 来源范围 + event_id 唯一、摘要、expires_at，独立于事件月份 | 跨月并发去重，过期批量清理 |
| sessions | 来源范围、安装、session_id 唯一；起止、已知前台时长、入口、最后页面、有效标记 | 会话级分析；跨日会话不重复计开始次数 |
| dirty_windows、job_runs | 范围、日期、任务类型、主体、generation、lease_until、last_error_code | 并发领取、过期重试、延迟测量 |
| daily_active、daily_events、daily_features | 来源范围、统计日、实例或事件维度、计数、成功数、样本量、定义版本 | 去重人数以成员集合重算，不能把每日 UV 求和 |
| daily_performance、retention_cohorts | 范围、日期、指标、版本、桶边界及频数或队列人数及回访日差 | 分位数从明细或可合并分布计算，标注近似误差 |
| metric_definitions、insights、cohorts | 项目、修订号、查询结构、授权范围、创建人 | 查询收藏、筛选、模板克隆 |
| dashboards、dashboard_widgets | 项目、看板、分析修订、布局、排序、可见范围 | 一张看板复用多个分析 |
| audit_logs、deletion_requests、alert_rules | 范围、操作者、对象引用、状态、时间、结果码 | 管理审计、删除任务、告警规则 |

明细查询强制范围和时间边界，使用独立的写入、查询、迁移角色。对项目数据启用行级限制并做连接池复用测试。归档按完整过期分区移除，月中超龄记录每日分批清理；删除申请不等待分区到期。

## 5. 管理系统（S09、S11、S12、S15）

### 5.1 页面与交互

工作空间首页显示项目卡、应用数、最近收数时间、事件量、存储用量与异常提示。项目切换器和环境标记常驻顶栏。项目内共享时间、时区、平台、应用、版本筛选。切换项目立即取消旧请求、清空明细抽屉和不兼容筛选，不能短暂展示前项目数据。

| 路由（相对于 /p/:projectId） | 主要内容 | 操作与异常状态 |
|---|---|---|
| /setup | 项目类型、应用、环境、SDK 选择、初始化示例、首条验证 | 区分无请求、认证失败、格式错误、已落库、聚合中；示例不展示服务端密钥 |
| /overview | DAU、WAU、MAU、新增、趋势、版本、平台、功能、质量 | 点击卡片继承时间与过滤条件进入分析。无上期基线显示“暂无对比” |
| /live | 时间、事件、来源、版本、结果、耗时、延迟 | 每 5 秒游标轮询，支持暂停、过滤和脱敏抽屉；默认最近 15 分钟，最长 24 小时 |
| /events | 名称、描述、来源、版本、触发点、最近到达、拒绝率、状态 | 查看字段、合法样例、使用该事件的看板；退役前列受影响项 |
| /quality | 接收、重复、拒绝、延迟、无数据事件、字段错误 | 只显示允许的字段名和原因，未知内容按类别聚合 |
| /config | 环境、SDK 范围、启停、采样率、批量参数 | 草稿校验、差异预览、生产确认、发布历史、回滚、审计 |
| /insights | 事件、条件、分组、粒度、图形、结果表 | 保存版本、复制链接、受控导出；无权字段在 API 也必须拒绝 |
| /funnels、/retention | 可调步骤、窗口、队列、回访事件 | 显示分母、步骤流失、未成熟格、数据截止日期 |
| /performance、/versions | 版本采用率、失败分类、P50/P95、样本数 | 同平台相同时间窗对比；样本不足不评价升降 |
| /dashboards | 模板、指标卡、折线、排行、漏斗、热图、表格 | P1 固定模板和保存分析，P2 拖拽与调整尺寸，提供键盘排序和表格替代 |
| /settings | 应用、成员、凭据、时区、保留策略、删除、用量 | 敏感操作二次确认并记录审计；生产默认禁止原始导出 |

模板实例化时校验事件与字段。缺失时显示待接入，不能显示成 0。光序默认展示课表可用、入口排行、登录与导入、提醒和付款码；MarketOurs 展示新增、曝光、详情、编辑到发布、互动、跨端分布。第三项目只需建空模板并绑定已登记事件。

### 5.2 管理 API

基础路径 `/api/v1`，管理会话独立于业务登录。列表采用稳定游标，limit 默认 50、最大 200。错误返回 code、request_id、受控字段路径和安全提示。401 未登录，403 无权限，跨项目不可见对象统一 404，409 版本冲突，422 查询不合法，429 超限。

| 路径 | 方法与语义 |
|---|---|
| /workspaces、/projects、/projects/:id | GET 列表/详情，POST 创建，PATCH 更新；列表仅返回可访问对象 |
| /projects/:id/apps、/environments、/keys | 以下省略项目根前缀；GET/POST 登记，POST /keys/:keyId/revoke 吊销 |
| /members、/audit-logs、/usage | 成员授权和撤销，审计及项目用量只读 |
| /overview、/events/live、/quality、/performance、/versions/compare | GET 带环境与时间窗，返回 data、as_of、timezone、sample_size、warnings 和 next_cursor? |
| /definitions、/definitions/:name/versions、/metrics | GET 字典与版本，POST 新定义或版本，PATCH 展示说明；已发布定义不可原地改语义 |
| /config、/config/publish、/config/rollback | GET/PUT 草稿需 If-Match，POST 发布或从历史创建新版本 |
| /insights/{trends,breakdown,funnels,retention,paths} | POST 结构化查询，限制字段和复杂度。paths 为 P2 |
| /insights、/dashboards、/dashboards/:dashboardId/widgets | GET/POST/PATCH/DELETE 管理保存视图和布局，资源访问按当前权限重新求交 |
| /exports、/deletions | POST 申请，GET 查看任务状态。导出只给短时、单项目、可撤销下载，删除需额外归属核验 |

### 5.3 权限矩阵

| 操作 | 空间所有者 | 项目管理员 | 开发 | 分析 | 只读 |
|---|---|---|---|---|---|
| 项目聚合与已共享看板 | 授权项目 | 是 | 是 | 是 | 是 |
| 自定义分析、保存 | 授权项目 | 是 | 是 | 是 | 否 |
| 查看脱敏实时明细 | 另行授权 | 是 | 按环境授权 | 否 | 否 |
| 定义与配置草稿 | 授权项目 | 是 | 是 | 否 | 否 |
| 生产发布、轮换、成员管理 | 授权项目 | 是 | 否 | 否 | 否 |
| 聚合导出、处理删除 | 单独授权 | 分别授权 | 否 | 仅可申请导出 | 否 |
| 建项目、管理空间与配额 | 是 | 否 | 否 | 否 | 否 |

推荐接入独立 OIDC 管理身份，由服务端建立受限会话。管理 Cookie 使用 Secure、HttpOnly 和合适的 SameSite，写请求验证来源与 CSRF；不在 SPA 打包项目管理令牌。撤销成员立即失效，后台任务执行和下载时再次鉴权。审计记录操作者、对象、环境、动作、版本差异摘要、时间与结果，不存凭据值。

### 5.4 配置实例与回滚

```json
{
  "revision": 12,
  "enabled": true,
  "ttl_seconds": 21600,
  "flush_interval_seconds": 30,
  "batch_size": 20,
  "events": {
    "app_opened": {"enabled": true, "sample_rate": 1},
    "screen_viewed": {"enabled": true, "sample_rate": 1},
    "performance_measured": {"enabled": true, "sample_rate": 0.2}
  }
}
```

配置是完整允许列表，上例只开启三项。支持按来源、版本范围和平台解析为单一快照。客户端 6 小时刷新并加随机抖动，首次无配置仅允许构建时批准的最小集合。过期未续期暂停新增采集，允许已授权的配置检查。旧修订不覆盖新版本。服务端停用即时生效，旧设备迟到事件拒绝并清理；离线客户端本地停止最迟发生在配置过期时。回滚只影响未来行为，已丢弃事件不补造。

## 6. 分析引擎（S10、S11）

### 6.1 查询例与边界

```json
{
  "environment": "production",
  "from": "2026-12-01T00:00:00+08:00",
  "to": "2026-12-08T00:00:00+08:00",
  "event": "schedule_refresh_completed",
  "aggregation": "unique_installations",
  "interval": "day",
  "breakdown": "platform",
  "filters": [{"property": "result", "operator": "eq", "value": "success"}]
}
```

按 [from,to) 处理。事件、枚举、过滤操作、聚合和分组由定义编译到固定 SQL 表达式，值使用绑定参数。禁止任意字段拼接、原始 SQL 和用户提供的脚本。首版限制 10 个过滤、2 个分组、Top 20 + 其他、明细 90 天、聚合 730 天、单查询 10 秒；不能满足的查询返回可缩小时段的提示。缓存键覆盖项目、环境、授权级别、时区、定义版本、查询摘要和数据水位。

### 6.2 指标口径

| 指标 | 分子、分母和边界 |
|---|---|
| DAU / WAU / MAU | 截至当地统计日含当天的 1 / 7 / 30 个自然日内，至少一次前台会话开始、实际可见页面或主动交互的去重实例；跨午夜仍有前台交互可以计次日。服务端、后台和单纯性能事件不计 |
| 新增与激活 | 新增取首次可统计日期。光序激活取首次 schedule_ready 且 has_courses=true；MarketOurs 首次看到详情或成功互动。指标修订需注明生效日 |
| 有效活跃 | 项目定义的成功核心事件集合按实例求并集。光序含非空课表、成绩成功或付款码就绪等；MarketOurs 含有效详情、发布成功、评论成功或点赞确认 |
| 功能使用率 | 使用该功能的可用实例 / 同期已知可用活跃实例。缺少能力集合时只展示全体活跃占比，不能假称可用人群比例 |
| 业务成功率 | 按 attempt_id 去重，success / (success + failed)，另列空、取消、权限拒绝、替代、无终态。无分母显示无数据。付款码按互斥 ready / (ready + failed) |
| 曝光点击率 | 窗口内有详情点击的不同 exposure_id / 有效曝光 ID，同来源、同会话、同采样组，点击须在曝光之后；无匹配的详情只计浏览 |
| 发帖与创作者 | 客户端发布成功数按 attempt_id；可信发帖数按 operation_id。创作者只在有可信主体时按 subject_ref 去重，标注授权覆盖范围 |
| 性能 | 使用 duration_ms 有效样本，按版本与来源分组；默认成功终态，失败另列。精确 P95 采用排序后第 ceil(0.95×N) 项，不能平均各日 P95 |
| 版本采用率 | 统计窗每实例最后一次前台使用的版本 / 活跃实例，确保互斥；按版本使用过的人数可重叠，另行标注 |
| 数据质量 | 重复、拒绝分别除以可解析事件输入数，信封拒绝按请求另计；接收延迟为 received_at − occurred_at，负值列时钟偏差 |

- 漏斗按实例、会话或操作选择单位。默认按实例取窗口内首次合格入口，后续步骤按发生时间、会话序号排序，允许插入其他事件。严格模式禁止插入非目标业务步骤。重复提交按 attempt_id 关联，不能拿另一次的成功补第一次。允许在入口区间结束后继续观察完整窗口，未成熟单列。默认 24 小时，统计转化人数、上步流失、累计转化和中位耗时。
- 留存按首个起始事件当地日分组，Dn 是第 n 个自然日有返回事件的实例 / 该批起始实例。D1、D3、D7、D14、D30 仅计算已完整度过的日期。周留存按周一开始。首日修正需重算旧组与新组。
- 路径仅用同会话有效可见页面与指定操作，连续相同节点折叠，默认深度 5、最多 10，低频分支并入其他。不存在结束回调时标记最后观察点，不声称用户主动退出。
- 每分钟更新近期活跃，每 5 分钟刷新功能和性能，凌晨核对前一日，每小时复核迟到窗口。迟到第 d 天的数据影响 d 的明细、d 到 d+29 的滚动指标、相关会话及留存起始组。时区更改创建新口径版本，不默默移动历史日期。

## 7. 保留、删除与故障处理（S13–S16）

| 数据 | 拟定保留 | 到期和删除行为 |
|---|---|---|
| 本地队列、服务端 outbox | 7 天 | 到期丢弃并仅保留原因计数 |
| 事件去重、删除防重放记录 | 14 天 | 仅保留必要验证摘要；重放窗口外仍按事件时间与登记状态拒绝 |
| 原始事件、会话 | 90 天 | 日清理及分区回收，主体删除立即启动专项任务 |
| 每日实例、可关联分群、身份 | 活动明细 180 天，身份末次活跃后 180 天 | 超出重算期仅保留不可回溯到主体的汇总，重新出现需重新登记 |
| 去标识汇总、质量诊断、管理审计 | 分别 730、30、365 天 | 低样本敏感维度合并展示，禁止保存可还原的个体标识 |
| 加密备份 | 30 天轮转 | 恢复前重放独立删除清单，验证完成前禁止开放读写 |

授权后安装本地生成不可猜测的独立删除凭证，服务端只留验证值，绑定首次登记，不接受覆盖。丢失凭证时走可验证的账号流程；纯匿名且无法证明归属则告知无法定位，按保留期到期。删除凭证与用户账号均不能用于查询事件。密钥轮换不应使删除凭证失效。

删除工作流为 requested → verified → blocked → purging → recomputing → completed。失败停在可重试状态，回执展示进度。先封锁写入并撤销有效绑定，再删除热库、队列、任务、缓存、导出、身份和可关联派生数据。90 天内从剩余事件重算；91–180 天基于仍保留的成员贡献扣减，不能可靠扣减的关联统计撤下。已不可逆匿名化的历史汇总不承诺逐人扣减，应在说明中披露。恢复清单与备份保留同周期或更长，独立于 14 天在线拦截记录。目标为 24 小时内完成在线删除，备份按周期退出。

运行监控按来源范围汇总接收量、拒绝原因、处理延迟、最老待处理窗口、队列深度、连接池占用和存储增长。初始建议连续两个 5 分钟窗口样本各 ≥100 且拒绝率 >5% 时告警；聚合落后 15 分钟、存储 ≥80% 独立告警。相同规则冷却 30 分钟，连续两个健康窗口恢复。告警只含项目别名、指标、窗口与看板链接。

按 1000 个光序实例 ×40 条、1000 个社区实例 ×150 条估算每天 19 万条，按 500 B/条、30 天约 2.85 GB 原始载荷。两者各 5000 时约 95 万条/天、14.25 GB/月。运行容量须另测索引、WAL、备份、峰值曝光和压缩比。优先分离读写连接预算、限制查询与优化聚合；连续压测未达标才评估独立事件仓库。迁移须有双读核对、积压补写、切换水位及撤回方案。

