# Pulse 通用产品分析平台 · 需求与数据契约

[技术设计](design.md) · [交付计划](plan.md) · [测试规程](test.md) · [任务清单](task.md)

状态为待评审、未实施。Pulse 是工作代号。本文是 v1 行为和协议的依据，默认值是拟议值。P0 为双 Flutter 试点，P1 覆盖 MarketOurs Web、服务端和标准分析，P2 提供高级分析。所有阶段均自建，不依赖 PostHog。

## 1. 产品边界

运营人员要能回答“哪个入口真正带来了功能使用”“哪一步流失”“新版本是否退化”。开发者要能在不接触用户内容的情况下查出 SDK 丢数、重复、延迟和字段错误。项目管理员要能独立接入新应用、停止采集并处理删除申请。

| 编号 | 必须满足的可观察行为 | 阶段 |
|---|---|---|
| S01 | 在同一工作空间创建光序和 MarketOurs，分别创建应用、开发与生产环境，选择项目后所有查询、下载和配置均限制到授权范围；接入第三个项目无需改平台代码 | P0 |
| S02 | 两款 Flutter 客户端消费同一个 SDK；未选择、拒绝、撤回时不产生分析请求、队列和新分析身份，撤回前已发出的请求单独说明 | P0 |
| S03 | 事件有版本、来源和类型约束；客户端和服务端按同一契约校验，错误按条返回，未知字段不得落库 | P0 |
| S04 | 离线、重试、超时、进程重启、分批和乱序下，已提交事件在重试窗口内只统计一次；业务不等待发送 | P0 |
| S05 | 统一会话、页面和操作语义，区分用户行为、自动刷新、后台任务与服务端事实 | P0 |
| S06 | 光序首批 25 个事件能复原主动登录、首次课表、导入、校园服务和快捷入口使用情况 | P0 |
| S07 | MarketOurs 首批覆盖注册、消费、发布及互动；移动端和 Web 遵循相同业务定义，管理端不混入用户统计 | P0 移动 / P1 Web |
| S08 | 支持服务端可信事件、经授权的项目内身份关联；项目间不建身份关系 | P1 |
| S09 | 首版后台支持新建项目、接入引导、实时事件、概览、字典、配置版本和质量统计 | P0 |
| S10 | 按事件发生时间生成可复算的活跃、功能、结果和性能统计，处理迟到数据与版本变更 | P0 基础 / P1 完整 |
| S11 | 支持趋势、漏斗、留存、项目指标及保存分析；高级阶段支持路径、分群、拖拽看板 | P1 / P2 |
| S12 | 服务端按角色限制管理、明细、导出与凭据操作；审计成功和拒绝的敏感操作 | P0 |
| S13 | 支持数据到期、经验证的删除、派生数据清理及恢复后防止数据重新出现 | P0 |
| S14 | 能观测项目用量、延迟、错误与资源消耗；单一项目过载时其他项目仍可用 | P0 基础 / P2 告警 |
| S15 | 配置可按应用环境发布和回滚，旧 SDK 继续工作；远程配置只能缩小本地允许范围 | P0 |
| S16 | 支持无业务依赖的升级、分批启用、故障关闭和可重复部署；每次放量有证据 | P0 起持续 |

首版不做会话回放、自动抓取控件文本、广告归因、设备指纹、跨项目用户画像、通用 SQL 控制台、推荐排序或支付对账。业务库继续负责帖子点击量、关注数、审核与交易真值。分析系统不可决定登录、发帖、课表同步是否成功。

## 2. 项目与身份（S01、S02、S05、S08）

- 工作空间管理成员与资源。项目代表产品，应用代表数据来源，环境代表数据边界。iOS 与 Android 同属一个 Flutter 应用。平台由事件上下文区分。
- 首次建立 `lumaris/flutter`、`marketours/flutter`，后续建立 `marketours/web`、`marketours/api`，预留 `lumaris/luminous`。每个应用至少分 `development`、`production`，允许 `staging`。同一项目相同环境可跨应用分析。
- 采集凭据唯一绑定项目、应用、环境和来源类别。客户端公钥只允许客户端事件与配置读取，服务端密钥只允许约定事实。不能凭采集 Key 查数据、改定义或删除任意身份。
- 匿名 ID 为每个应用环境授权后独立生成的随机 UUID。卸载、重置或撤回再授权可能产生新实例。D1、DAU 等按实例展示，人数不可解释为自然人。Web 按浏览器存储范围计数。
- 光序不启用账号关联。MarketOurs 默认匿名，后续显式启用关联时由业务端证明当前账号与本次安装绑定关系。客户端自报账号 ID 不可信。关联从确认时刻向后生效，不追溯合并其他账号或历史匿名活动。退出、切号更换会话和匿名标识，已排队事件保留原身份。
- 会话从首个获准的前台活动开始，连续 30 分钟无前台活动后，下一次前台活动新建会话。短暂切后台继续原会话。自动请求、系统任务及服务端事件不创建前台会话。进程被杀可没有结束事件；没有可靠停留数据时显示未知。
- `app_first_opened` 代表首次可统计打开。用户在应用中途同意时从此刻开始，可记录当前可见页面，不补传授权前启动耗时、路径和操作。`app_opened` 每个新前台会话一次；Web 对应可统计访问。

## 3. HTTP 采集契约（S03、S04、S15）

### 3.1 接口

| 请求 | 访问条件 | 成功语义 |
|---|---|---|
| POST `/v1/batch` | `X-Pulse-Key`，JSON，支持 gzip | 200，已完成事务，逐条确认 |
| POST `/v1/capture` | 同上，仅允许 events 长度为 1 | 与 batch 完全相同 |
| GET `/v1/config` | 客户端 Key，支持 If-None-Match | 200 返回生效版本或 304 继续使用 |
| POST `/v1/privacy/enroll` | 已授权安装，项目 Key + 随机删除凭证的验证值 | 201，绑定安装，重复同一绑定返回 200；冲突拒绝 |
| POST `/v1/privacy/delete` | 安装归属证明或受信任的项目账号删除流程 | 202，返回不透明回执，幂等 |
| GET `/v1/privacy/status` | 专用回执凭证放请求头 | 200，仅返回阶段与完成时间 |

凭证均不得放 URL。删除是用户主动请求，撤回后仍可单独发起。服务端事实走受限 Key，禁止混合来源。采集端不传项目 ID、生产环境开关或教务认证头。

### 3.2 合法批次示例

```json
{
  "schema_version": 1,
  "batch_id": "5785ed35-672a-42f1-88df-d60ac390e9c8",
  "sent_at": "2026-12-19T08:00:00Z",
  "context": {
    "sdk": {"name": "pulse_flutter", "version": "1.0.0"},
    "app": {"version": "1.5.0", "build": "128"},
    "device": {"platform": "ios", "os_version": "26", "device_type": "phone", "locale": "zh_CN"},
    "config_version": 12
  },
  "events": [
    {
      "event_id": "f7292ac3-b991-4249-aa30-3a2941279688",
      "event_version": 1,
      "anonymous_id": "76b5d782-eca7-41ef-8ff7-c4bd2082ff29",
      "session_id": "99a053a3-9064-4138-8a90-e6733f72cda5",
      "sequence": 7,
      "event": "schedule_refresh_completed",
      "type": "track",
      "occurred_at": "2026-12-19T07:59:58Z",
      "properties": {
        "attempt_id": "808f549b-46b0-4504-920b-d1bb11ab8619",
        "result": "success",
        "duration_ms": 820,
        "trigger": "manual",
        "data_source": "education_api"
      }
    }
  ]
}
```

### 3.3 字段约束

| 字段 | 格式、必填条件与范围 |
|---|---|
| schema_version / event_version | 正整数，分别表示传输协议、事件定义版本，初始均为 1 |
| batch_id / event_id | UUID；批次仅追踪传输，重试拆包可改 batch_id，事件 ID 永不变 |
| sent_at / occurred_at | UTC RFC 3339 时间。接收端另记 received_at；过去超过 7 天或未来超过 5 分钟拒绝，不静默改写时间 |
| context | 同一批次共用发生时上下文。升级、切环境、切身份或采样版本变化必须分批。禁止设备名称和完整 UA |
| sdk.name / version | 已登记 SDK 名，版本最长 32 字符。手写 HTTP 适配器使用登记名 |
| app.version / build | 版本最长 32 字符，构建号为短字符串，Web 可用发布编号 |
| device | 客户端必填 platform，其余可选。platform 为 ios/android/macos/windows/linux/web；os_version 仅主版本，device_type 为 phone/tablet/desktop/other，locale 限支持列表。服务端省略 device，由 Key 派生 server |
| config_version | 客户端必填，非负整数，0 代表内置默认值 |
| anonymous_id / session_id / sequence | 前台必填 UUID、UUID、会话内递增非负整数，允许间隙。后台可无会话与序号。服务端采用已验证的可删除主体引用，不伪造客户端会话 |
| event / type | 名称匹配 `^[a-z][a-z0-9_]{0,63}$`；类型为 lifecycle/page/track/exposure/performance/error，必须与已发布定义一致 |
| properties | 最多 30 个已声明属性。只允许布尔值、有限数值、枚举或明确声明的随机关联 ID。无自由文本、数组、嵌套对象或未声明 null |
| 体积 | 每条序列化 UTF-8 最多 8 KiB，批次 1–100 条，压缩前传输体和解压后 JSON 各限 512 KiB，流式限制解压 |

### 3.4 响应与客户端决策

```json
{
  "batch_id": "5785ed35-672a-42f1-88df-d60ac390e9c8",
  "accepted": 1,
  "duplicated": 0,
  "rejected": 0,
  "results": [
    {"index": 0, "event_id": "f7292ac3-b991-4249-aa30-3a2941279688", "status": "accepted"}
  ]
}
```

每个输入位置都对应一个结果，索引从 0 开始。无法解析 ID 时只返回索引及原因。200 下 accepted、duplicated、rejected 之和等于输入数。rejected 为永久拒绝并带 reason，如 unknown_event、unsupported_version、missing_property、invalid_type、invalid_enum、forbidden_field、invalid_time、disabled、deleted_subject。只返回错误码与已登记字段名。不能确认的条目保留重试。

| 情况 | SDK 处理 |
|---|---|
| 200 且结果完整 | 删除成功和重复记录，永久拒绝只累计原因后丢弃 |
| 响应损坏、断网、408、5xx | 原 ID 重试，指数退避加随机抖动，首轮约 2 秒，上限 15 分钟 |
| 400 / 415 / 422 | 信封或格式不可用，停止同一错误包无限重放，记录不含载荷的诊断计数 |
| 401 / 403 | 暂停该应用环境并报告本地状态，不借其他项目 Key 发送；等待有效配置或升级 |
| 413 | 二分批次，单条仍超限则永久丢弃 |
| 429 | 至少等待 Retry-After，缺省使用退避，其他项目独立调度 |

同一项目、应用、环境和 event_id 在去重期内只能落一条。重放相同 ID 且事件内容变化返回 id_conflict，不能覆盖原始事件。批次级临时失败不得假报成功。

## 4. 事件字典（S05–S08）

下表是 v1 模板。字段栏为必填项，带 ? 的可选。开始和结束共享 attempt_id；写“结果”统一展开为 attempt_id、result、duration_ms，失败必带 failure_reason，多阶段失败必带 failure_stage。单次完整业务尝试只产生一个终态，合法重试生成新尝试，内部网络重试不新增用户操作。

| 约定 | 可选值与约束 |
|---|---|
| result | success / failed / cancelled / empty / partial / unsupported / denied / superseded，按事件收窄。过期请求归 superseded。空数据不必然是故障 |
| failure_reason | network / timeout / auth_failed / session_expired / server_error / parse_error / permission_denied / storage_error / invalid_input / unsupported / unknown |
| duration_ms | 0–600000 的整数，用单调时钟测操作耗时，超限记超时并封顶；会话时长另算 |
| entry_source | normal / home / bottom_tab / profile / widget / shortcut / notification / deep_link / control / launcher / external / feed / hot / search / detail / settings / other |
| trigger | manual / initial / automatic / background / retry；后台事件不计活跃 |
| data_source | cache / education_api / html / warehouse / custom / mixed / remote |
| count_bucket | 0 / 1_5 / 6_10 / 11_20 / 21_30 / 31_plus，禁止上传明细 |
| 标识 | attempt_id、operation_id 都是单次随机 UUID，前者关联操作，后者关联跨端事实；不从账号、帖子或时间推导 |
| 页面与枚举 | 按项目维护固定映射，业务新增枚举先登记再发布。未知入口归 other，未知路由跳过，禁止将输入值作为兜底 |

### 4.1 光序 P0，含 5 个公共事件

| # | 事件 | 触发边界 | 属性 |
|---|---|---|---|
| 01 | app_first_opened | 首次可统计前台会话，仅一次 | entry_source |
| 02 | app_opened | 新会话，含首次 | entry_source、launch_type=cold/resume/consent |
| 03 | app_updated | 已授权实例观察到版本变化 | previous_version，当前版取上下文 |
| 04 | app_startup_completed | 启动前已授权且首帧可测，冷启动一次 | duration_ms |
| 05 | screen_viewed | 顶层可见页面实际变化，返回也算 | screen_name、previous_screen?、entry_source |
| 06 | action_triggered | 统一入口接到有效操作 | attempt_id、action_id、action_source |
| 07 | action_completed | 执行器给出终态 | attempt_id、action_id、action_source、action_result、duration_ms |
| 08 | login_started | 主动提交且本地校验通过 | attempt_id、entry_source、login_mode |
| 09 | login_completed | 主动教务认证结束，排除凭据保存和刷新结果 | 结果、login_mode |
| 10 | guest_mode_entered | 明确进入游客流程 | entry_source |
| 11 | schedule_ready | 首次可见或显式返回课表且快照已可用，每次访问一次 | has_courses、data_source、duration_ms、entry_source |
| 12 | schedule_refresh_started | 开始一次刷新 | attempt_id、trigger |
| 13 | schedule_refresh_completed | 校验请求仍有效并发布快照，或失败、被替代 | 结果、trigger、data_source?、cache_available? |
| 14 | course_detail_opened | 详情真正可见 | course_type=imported/custom/education、entry_source |
| 15 | course_import_method_selected | 用户选择游客导入方式 | source=html/warehouse、entry_source |
| 16 | course_import_started | 正式提取网页或执行适配器 | attempt_id、source |
| 17 | course_import_completed | 保存并应用成功或得到最终失败 | 结果、source、course_count_bucket? |
| 18 | score_load_completed | 成绩请求结果发布，一轮逻辑请求一次 | 结果、trigger、data_source? |
| 19 | payment_qr_ready | 用户打开后的首次有效展示 | attempt_id、entry_source、duration_ms |
| 20 | payment_qr_failed | 本次主动打开未能展示 | attempt_id、entry_source、duration_ms、failure_reason |
| 21 | electricity_query_completed | 电费查询结束 | 结果、trigger |
| 22 | bus_schedule_loaded | 校车加载结束 | 结果、trigger |
| 23 | classroom_query_completed | 空教室查询结束 | 结果、trigger、has_result? |
| 24 | course_reminder_changed | 用户修改且持久化成功 | enabled |
| 25 | widget_opened | 经验证的小组件入口被前台处理 | widget_type、target |

01–03 为 lifecycle，04 为 performance，05 为 page，其余默认 track。卡片自动更新不触发 19–20；未完成打开不能据此推断支付或失败。11 的 has_courses 以实际可见快照为准，缓存后网络刷新不重算访问；同次访问从空课表首次变为非空时，另发一次非空就绪并按会话及页面访问去重。首次教务同步用 12–13 和 11，避免重复计入 16–17。

- action_source 取 home / launcher / external / control；action_result 保留 opened / active / browser / denied / cancelled / unavailable / failed。action_id 仅允许内置固定 ID，动态学校链接归 school_tool。login_mode 仅 undergraduate / graduate。
- 光序页面登记 home、schedule、score、profile、login、settings、schedule_settings、schedule_personalization、custom_course_manage、html_import、html_import_webview、warehouse_import、warehouse_import_webview、payment、payment_qrcode、electricity、school_bus、campus_map、empty_classroom、program、reservation、link、permissions、actions、feedback、helper、mcp、about、agreement。WebView 内地址不属于页面。
- 导入阶段允许 registry_load、adapter_load、webview_load、authentication、script_execution、html_extract、course_parse、course_mapping、course_save、schedule_apply。开始前的加载失败由下表独立事件报告，不伪造已开始的导入。
- P0 缺少付款码请求分母，先显示有终态的展示比例；P1 增加请求后再展示放弃率。首页功能入口的执行成功不等于对应功能成功。

### 4.2 光序后续事件池

按分析问题选取，必须先补齐每项的字段约束与测试再启用。涉及连续滑动、排序和样式修改只在提交后发送。

| 问题 | 候选事件 | 最小属性与边界 |
|---|---|---|
| 凭据与会话恢复是否可靠 | credential_save_completed、session_expired、session_restore_completed、logout_completed | result、trigger、failure_reason?；不混入用户登录 |
| 首页布局是否合理 | feature_exposed、home_layout_saved、home_tile_added、home_tile_removed、home_tile_resized、home_tile_reordered | feature、size?、position_bucket?；真正可见才曝光 |
| 如何查看课表 | schedule_week_changed、schedule_today_returned、course_conflict_opened、course_hidden、course_restored | direction?、course_type?、count_bucket? |
| 自定义课程采用率 | custom_course_create_started、custom_course_created、custom_course_updated、custom_course_deleted、custom_course_edit_cancelled | operation、entry_source；不传课程信息 |
| 导入哪步流失 | warehouse_load_completed、adapter_search_completed、adapter_selected、import_webview_loaded、course_parse_completed、course_import_abandoned | source、stage、result?、has_result?；主动取消与超时未完成分开 |
| 成绩、考试、培养计划 | score_detail_opened、score_label_changed、exam_card_opened、exam_load_completed、program_load_completed | entry_source、result?、enabled? |
| 校园卡与电费 | payment_load_completed、payment_setup_completed、payment_qr_requested、payment_qr_refresh_completed、electricity_setup_completed | attempt_id、trigger、result?；排除账户与金额 |
| 校园工具 | bus_route_changed、classroom_filter_changed、map_search_completed、map_poi_opened、map_navigation_completed、campus_tool_opened、reservation_opened | operation、has_result?、tool_category?；拉起外部应用不记预约成功 |
| 组件与权限 | widget_add_requested、widget_add_completed、widget_guide_opened、widget_sync_completed、reminder_schedule_completed、permission_requested、permission_result、notification_opened | method、permission_type?、result?；系统无法确认时标 unknown，不推断安装或送达 |
| 配置、帮助与反馈 | setting_changed、help_item_opened、feedback_started、feedback_submitted、mcp_connection_tested | setting_key、枚举新值或 enabled、result?；禁配置正文 |
| 更新与性能 | update_check_completed、update_prompt_shown、update_accepted、update_dismissed、performance_measured、api_request_completed | target_version?、metric?、endpoint_alias?、duration_ms?；不上传 URL |

### 4.3 MarketOurs 首批事件

Flutter 复用 01–05，Web 复用可见访问语义并排除管理端。服务端只发送最后一行的可信事实。浮层或编辑器的 show 回调必须确认已显示。下列类型默认 track，曝光用 exposure。

| 事件 | 触发边界 | 属性 |
|---|---|---|
| register_started / register_completed | 提交有效注册 / 完成注册 | attempt_id、entry_source / 结果 |
| login_started / login_completed | 主动登录 / 收到最终结果 | attempt_id、method / 结果、method |
| feed_loaded | 一次首批内容加载结束 | 结果、feed_type、has_result |
| feed_refreshed / feed_load_more | 手动刷新 / 分页结束 | 结果、feed_type |
| post_exposed | 单卡可见面积至少 50% 且连续 1000 ms | feed_type、position_bucket、exposure_id |
| post_detail_viewed | 帖子主体可见 | entry_source、exposure_id? |
| post_create_started | 新建编辑器可见 | attempt_id、entry_source |
| file_upload_completed | 单次上传终态 | 结果、purpose=post/avatar/other |
| post_publish_started | 提交本次发布 | attempt_id、operation_id、has_images、edit_id |
| post_publish_completed | 客户端拿到终态 | 结果、operation_id、edit_id |
| post_create_cancelled | 明确放弃编辑 | edit_id、stage=editing/upload/submission |
| post_liked / post_unliked | 业务端确认状态改变，排除乐观 UI 回滚 | entry_source |
| comment_created | 评论提交结束 | 结果、is_reply |
| user_followed / user_unfollowed | 关注关系变更已确认 | entry_source |
| notification_opened | 点击通知并处理 | notification_type=interaction/system/other |
| post_created | P1，帖子写入事务提交后的服务端事实 | operation_id、经验证的主体引用放事件信封 |

- method 为 password / oauth / other。feed_type 为 home / hot / tag / profile / other。position_bucket 为 1_3 / 4_10 / 11_plus。页面允许 home、hot、login、register、register_verify、post_detail、post_create、profile、tag、teacher_reviews、notifications、settings。OAuth 回调页、验证码内容、/admin 及动态路径均排除。
- 同一次列表展示中用本地内容键去重，不上传内容键。手动刷新生成新的列表展示，单纯滚动、重建、分页不重置。离屏、遮挡、进入后台重置未完成的计时。exposure_id 为本次曝光随机 UUID，点击透传；曝光前快点仍报告详情，排除在匹配点击率外。
- edit_id 引用编辑器开始时的 attempt_id；重新提交分配新 attempt_id，传输重试复用 operation_id。发布超时允许客户端 failed 与服务端 post_created 同时存在。后台分别展示请求体验和服务端确认数，不能相加。仅有授权且能验证主体的服务端事实参与分析。
- 扩展池包括 verification_requested、verification_completed、password_reset_completed、profile_setup_completed、search_completed、tag_opened、post_detail_exited、post_image_viewed、post_tag_selected、post_updated、post_deleted、comment_create_started、comment_deleted、user_profile_viewed、post_reported、user_blocked、teacher_search_completed、teacher_review_published、notification_read、notification_all_read。仅允许固定类别、成功状态、耗时、是否有结果等必要字段。

## 5. 数据和管理验收（S09–S16）

1. 管理员创建项目后可选通用、工具或社区模板。首条有效测试事件到达才点亮接入状态。所有页面保留项目与环境提示，展示统计时区、刷新时间、样本量、筛选条件和采样状态。
2. 事件字典显示名称、版本、归属、来源、描述、触发时机、必填条件、枚举、最低 SDK、最近到达、拒绝率、启停及采样率。定义变更有差异预览；破坏性变更升级事件版本，不重写历史。
3. 默认 UTC 存储，项目时区 Asia/Shanghai，以事件发生日计算。默认生产环境；无权限、无数据、数据迟到和真实零值必须能区分。去重单位、分母、窗口和数据来源在图表可见。
4. 日志、监控、原始存储与导出均禁止账号、邮箱、学号、凭据、完整 IP、精确定位、学校与宿舍、成绩、课表内容、付款数据、二维码、帖子正文、搜索词、教师姓名与评分、反馈正文、网页地址、截图和未处理异常。原始业务主键及其直接哈希不用于分析身份。
5. 远程调整不得绕过用户选择。默认禁止明细导出和跨项目身份搜索。项目角色、保留期、接口和告警阈值见[设计](design.md)，可重复验收数据见[测试](test.md)。

