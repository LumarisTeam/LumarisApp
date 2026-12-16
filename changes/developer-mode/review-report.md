# 开发者模式独立代码审核报告

- **当前审核状态**：最终确认通过（第三轮小范围核验完成）
- **当前审核结论**：**最终确认通过（MF-1 至 MF-8 及 R2-OPT-1、R2-OPT-2 全部关闭，允许进入最终整套测试与提交门禁；F5 真机平台验证如实保留为未验证）**
- **首轮审核结论（历史保留）**：不通过（发现 8 项必修复问题）
- **审核基线 HEAD**：`eea97272a7caf87dec60d9a83be4f71b90361ec5`
- **工作树稳定性**：第二轮复审期间业务源码与测试稳定未变化，结果针对当前工作树有效。
- **排除文件**：`lib/ui/components/tiles/editable_tile_wrapper.dart`、`lib/ui/pages/home_page/tiles_widget.dart`（任务前已有修改，未纳入本次审核）。
- **参考文档**：`AGENTS.md`、`changes/developer-mode/{design,plan,task,data-source-coverage,implementation-report,fix-report}.md`

---

## 一、审核总结与未解决问题列表

整体架构分层清晰，7 个分区 35 个数据源均有真实只读读取路径，路由守卫、多语言（8 个 ARB 文件 113 个键完整对齐）及核心测试覆盖思路良好。但独立代码推理发现以下 **8 项必修复缺陷**（涉及敏感路径/URL 泄漏、未知字段脱敏绕过、Provider 观察器失败崩溃与常驻敏感引用、临时查看生命周期缺陷、学校切换失效缺口与静默截断）及 **4 项可选建议**，需由 `qodercli` 修复后复审：

### 未解决必修复项（Must-Fix）

| 编号 | 级别 | 概要 | 主要位置 |
| --- | --- | --- | --- |
| MF-1 | High | `entry.name` / `entry.key` / 异常分支 `meta` 未经统一脱敏，泄漏请求缓存 URL 参数与本机用户路径 | `storage_sources.dart:169-206`、`business_sources.dart:551`、`system_sources.dart:507,518`、`developer_collector.dart:203-204,234-236` |
| MF-2 | High | `storage.prefs` 对业务 JSON 键设置 `allowUnknownFields: true`，绕过未知字段保守隐藏规则 | `storage_sources.dart:260-275` |
| MF-3 | High | `DeveloperStateObserver` 在 Provider 失败时强转崩溃，且在静态单例中常驻强引用原始敏感 Store（含密码/Cookie） | `developer_state_observer.dart:38,42-246,299-309,341-352`、`main.dart:417` |
| MF-4 | High | `DeveloperRedactor` 多处规则失效/绕过（`_knownFields` 大小写不匹配、URL path/无 `=` 查询串未脱敏、超长 JSON 回退漏脱敏、嵌套 JSON 重置 `depth`、个人标量先于凭据判断） | `developer_redactor.dart:350-386,442-451,577-603,655-688,730-733` |
| MF-5 | High | 离开详情/切换条目/点“隐藏”清空整个 `_vault` 导致同快照其他条目无法再揭示，且行内“隐藏”按钮 `onTap` 为 `null` 无响应 | `developer_entry_detail.dart:53,62,66-70,113,612-625` |
| MF-6 | Medium | 切换学校/上下文失效存在缺口；`_discardAll()` 未清理 `lastExportPath`；`snapshot.contextKey` 拼接明文学号 | `edu_http_client_manager.dart:63-66`、`developer_diagnostics_controller.dart:132-142,175-181`、`developer_models.dart:143-145,161` |
| MF-7 | Medium | 多处集合/文件枚举及错误日志预览发生静默截断，未设置 `truncated` / `originalCount` / `originalSize` | `storage_sources.dart:104-120`、`system_sources.dart:133-139,351-380,548-575`、`log_sources.dart:30-47` |
| MF-8 | Medium | 含 `/` 的 `entryId` 直接拼入 `go_router` 路径段存在匹配风险；凭据空串检查前后不一致且普通快照采集阶段已读出凭据原文 | `router.dart:72-75,505-524`、`business_sources.dart:549,600`、`storage_sources.dart:176,191,293`、`secure_storage_service.dart:24,217-255`、`developer_credentials.dart:127-128,165` |

### 可选建议（Optional）

- **OPT-1（Low）**：搜索在 `build()` 内同步 `jsonEncode` 且概览搜索结果未分页，大数据下存在主线程卡顿风险。
- **OPT-2（Low）**：生命周期监听补充 `AppLifecycleState.inactive`；桌面双栏独立滚动与来源页刷新按钮防重入。
- **OPT-3（Low）**：`overview.app_info` 的 `runtime_summary` 推测了 `updatedAt: DateTime.now()`；诊断说明文案中英文混杂。
- **OPT-4（Low）**：F5 真机/目标平台验证与未跟踪 `coverage/` 产物隔离。

---

## 二、必修复项详情（Must-Fix）

### MF-1 [High] `entry.name` / `entry.key` 与异常分支 `meta` 未经过统一脱敏，泄漏 URL 参数与本机用户名路径

- **文件与行号**：
  - `lib/features/developer/sources/storage_sources.dart:169-206`
  - `lib/features/developer/sources/business_sources.dart:551,599-604`
  - `lib/features/developer/sources/system_sources.dart:507,518`
  - `lib/features/developer/services/developer_collector.dart:203-204,222-238`
- **触发步骤**：
  1. 在 `Hive/request_cache` 中存在含查询参数或凭据的旧缓存键（如 `https://edu.example.com/api?token=secret123`），打开 `storage.request_cache` 或执行搜索/导出。
  2. 在 `business.program` 等缓存源中存在含 `?token=secret123`（但不含 `%`）的缓存键。
  3. 在 macOS/Windows 上打开 `system.files` 或 `system.warehouse_files`，查看 `custom_background*` 或 `school_index` 条目并导出。
  4. 任一条目在 `_sanitizeEntry` 中 `redactEntry` 抛出异常进入 `catch` 分支。
- **影响**：
  - `storage_sources.dart:177,192,206` 虽然计算了 `safeKey`，却将原始未脱敏的 `keyText` 赋给了 `name: keyText`；`DeveloperCollector._sanitizeEntry` 直接保留 `raw.name` 和 `raw.key`，导致含查询参数/token 的原始缓存键明文进入 UI、搜索索引与导出 JSON。
  - `business_sources.dart:551` 仅在 `keyText.contains('%')` 时使用 `safeKey`，含 `?` 或超长缓存键会绕过替换直接写入 `entry.key`。
  - `system_sources.dart:507,518` 将原始 `file.path` 赋给 `key`，`rawValue['path']` 经脱敏变为 `/Users/<user>/...`，但 `entry.key` 仍保留原始操作系统用户名路径，随列表、详情、搜索和导出泄漏。
  - `developer_collector.dart:234-236` 在异常兜底分支中未对 `raw.meta` 脱敏即直接返回。
- **建议修复**：
  - 在 `DeveloperCollector._sanitizeEntry` 中对 `raw.name` 和 `raw.key` 统一执行 `_redactor.redactText(...)`（并对 `catch` 分支中的 `raw.meta` 同样脱敏或清空）。
  - `storage_sources.dart:177,192,206` 改用 `name: safeKey`。
  - `business_sources.dart:551` 统一改为 `key: safeKey`。
  - `system_sources.dart:507,518` 将 `key` 改为稳定逻辑键（如 `id`）或先经路径脱敏。
- **对应设计要求**：`design.md` §7（统一脱敏覆盖 URL 查询与路径；普通渲染器不得直接接收未审查原始值）、§8 验收标准 4。

---

### MF-2 [High] `storage.prefs` 对业务 JSON 键开启 `allowUnknownFields: true`，绕过未知字段保守隐藏规则

- **文件与行号**：`lib/features/developer/sources/storage_sources.dart:260-275`
- **触发步骤**：
  1. 本地 `SharedPreferences` 的 `COURSE_DATA`、`ALL_SCORE_DATA`、`EXAM_DATA`、`CUSTOM_COURSE_DATA`、`GUEST_COURSE_DATA`、`SCHOOL_DATA` 等键中存在后端新增或历史残留的未知字段（例如 `className`、`college`、`dormitory`、`idCardNo`、`advisor` 等不在 `_knownFields` 与 `_personalFields` 中的键）。
  2. 进入 `storage.prefs` 查看、搜索或导出快照。
- **影响**：
  - `storage_sources.dart:274` 写作 `allowUnknownFields: !isPersonalPref && !isDynamicPref`，使得上述所有业务 JSON 键均获得 `allowUnknownFields: true`。
  - 同一份数据在 `business.courses_legacy` / `business.scores_legacy` / `business.exams` 中未知字段会被隐藏为 `[hidden]`，但通过 `storage.prefs` 可直接明文读取、搜索并导出，形成脱敏旁路。
- **建议修复**：
  - 仅对明确受信任的纯应用设置/非业务嵌套 JSON 键允许 `allowUnknownFields`（或对 `storage.prefs` 统一默认 `allowUnknownFields: false`，将合法已知配置键补充到 `_knownFields`）。
  - 至少将 `COURSE_DATA`、`ALL_SCORE_DATA`、`EXAM_DATA`、`CUSTOM_COURSE_DATA`、`GUEST_COURSE_DATA`、`INFO_DATA`、`SCHOOL_DATA`、`SEMESTER_DATA`、`WAREHOUSE_IMPORT_DATA` 纳入 `allowUnknownFields: false`。
- **对应设计要求**：`design.md` §7（未知键/不可判定文本默认隐藏值或省略导出，避免仅靠关键词黑名单放行）、§8 验收标准 4。

---

### MF-3 [High] `DeveloperStateObserver` 存在 Provider 失败时强转崩溃，且在静态单例中常驻强引用原始敏感状态对象

- **文件与行号**：
  - `lib/features/developer/services/developer_state_observer.dart:38,42-246,299-309,341-352`
  - `lib/main.dart:417`
- **触发步骤**：
  1. **崩溃路径**：任意已登记 Store（如 `scheduleStoreProvider`、`userStoreProvider`、`paymentStoreProvider` 等）初始化或更新抛错，`providerDidFail` 记录到 `_failures`；随后在开发者模式采集 `runtime.stores`，调用 `store.toJson()` -> `_serializeState(key, value)`，其中 `value` 为 `Map<String, Object?>{'failed': true, 'errorType': ...}`，执行 `value! as ScheduleState` 等强转直接抛出 `TypeError`，导致整个 `runtime.stores` 采集失败。
  2. **敏感值常驻内存**：`main.dart:417` 无条件挂载 `DeveloperStateObserver()`，即使用户从未开启开发者模式，`DeveloperProviderObservation.instance._values` 也会把完整的原始 `PaymentState`（含明文 `password`）、`UserState`（含明文 `cookie`）以及其他大对象强引用缓存在全局静态 `Map` 中；会话失效/登出时若 Provider 未 dispose 或测试容器复用，旧对象仍滞留在全局单例中。
- **影响**：
  - 任意一个被观察 Store 失败就会拖垮整个 `runtime.stores`（破坏单条隔离）。
  - 全局静态单例在开发者模式关闭期间持续持有明文支付密码、会话 Cookie 及大状态对象引用，增加内存泄漏与敏感数据滞留风险。
- **建议修复**：
  - 在 `DeveloperObservedStore` 中增加 `isFailure` / `errorType` 字段（或在 `_serializeState` 入口先判断 `if (value is Map<String, Object?> && value['failed'] == true) return value;`），避免把失败占位 Map 强转为 State 类型。
  - 在 `onProvider` 记录状态时**立即做显式序列化并剔除凭据字段**（或仅存不含 `PaymentState.password` / `UserState.cookie` 的轻量脱敏摘要），不在静态全局 Map 中长期持有原始 `State` 对象；同时监听 `AuthSessionGuard.revision` 在会话变化时清理用户相关观察缓存。
- **对应设计要求**：`design.md` §4、§6、§7、§8 验收标准 4/5/6。

---

### MF-4 [High] `DeveloperRedactor` 多处规则失效与绕过

- **文件与行号**：
  - `lib/features/developer/services/developer_redactor.dart:350-386`
  - `lib/features/developer/services/developer_redactor.dart:442-451`
  - `lib/features/developer/services/developer_redactor.dart:577-603`
  - `lib/features/developer/services/developer_redactor.dart:655-688`
  - `lib/features/developer/services/developer_redactor.dart:730-733`
- **触发步骤与具体缺陷**：
  1. **`_knownFields` 含大写字符导致永不匹配（L350-386）**：`normalizeKey()` 将键转为全小写去符号，但 `_knownFields` 中有 17 个键包含大写字母（`reminderplanIds`、`pendingCount`、`platformVersion`、`versionCode`、`buildNumber`、`appName`、`schoolName`、`loginState`、`collectedAt`、`truncationNote`、`entryCount`、`sourceCount`、`failedCount`、`boxName`、`keyCount`、`boxPath`、`unavailableReason`）。当任何未开启 `allowUnknownFields` 的来源包含这些键时，会被误隐藏为 `[hidden]`。
  2. **URL 脱敏缺口（L577-580, L655-688）**：
     - 当 `isUrlKey(fieldKey)` 为真时，`_redactString` 仅调用 `redactUrlString(value)` 便返回，不再调用 `redactText`。
     - `redactUrlString` 在 `uri.userInfo.isEmpty && !uri.hasQuery && !uri.hasFragment` 时直接原样返回（L665-667），若 URL path 中包含长 token、邮箱或 `/Users/<user>/` 会直接泄漏。
     - 查询参数不含 `=` 时（如 `https://host/api?secret_token_value`），L674 `if (equals < 0) return part;` 原样放行。
  3. **超长 JSON 字符串回退与递归深度绕过（L582-603）**：
     - 长度超过 `maxJsonParseLength`（256KB）的 JSON 字符串会跳过 JSON 解析，直接走 `redactText`，而 `redactText` 不会脱敏 `studentId`、`realName`、`teachers`、`phone` 或未知字段，前 16384 字符内这些敏感字段会明文泄漏。
     - JSON 字符串递归解析时 L592 硬编码 `depth: 0`，多层嵌套 JSON 字符串可绕过 `maxDepth` 限制。
  4. **`_keyValuePattern` 截断与覆盖不全（L730-733）**：正则遇到含空格的密码（如 `"password": "my secret pass"`）会在第一个空格停止，泄漏剩余明文；且未覆盖 `*token`、`*password`、`*secret`、`luminous_mcp_token` 等变体。
  5. **个人标量分支优先级高于凭据键检查（L442-451）**：若条目标记为 `DeveloperSensitivity.personal` 且为标量，即使 `rootKey` 匹配 `isCredentialField`，也会先进入 personal 分支并把原值写入 `revealValues`。
- **影响**：敏感 URL 参数/path token、超长 JSON 中的个人信息与未知字段、含空格密码存在明文泄漏风险；17 个已知字段名规则失效。
- **建议修复**：
  - 将 `_knownFields` 全部改为纯小写（并可在单测中断言 `_knownFields.every((k) => k == normalizeKey(k))`）。
  - `redactUrlString` 中：无 `=` 的查询段替换为 `credentialMask`；对 `uri.path` 执行 `redactText`（邮箱/长 token/敏感键值/用户路径脱敏），并去掉 L665 早退。
  - `_redactString` 对超过 `maxJsonParseLength` 且 `_looksLikeJsonContainer(value)` 的大 JSON 字符串，改为返回保守隐藏占位符（或标记截断与不可判定）而非回退放行明文；递归调用 `_redactValue` 时透传 `depth + 1` 而非 `0`。
  - `redactEntry` 中将 `rootKey != null && isCredentialField(normalizeKey(rootKey))` 检查提升到 `sensitivity == personal` 分支之前。
  - 增强 `_keyValuePattern` 对带引号含空格值的匹配，并覆盖通用后缀模式。
- **对应设计要求**：`design.md` §7（嵌套 JSON、字符串内可解析 JSON、URL 查询、未知字段保守回退）、§8 验收标准 4。

---

### MF-5 [High] 临时揭示生命周期清库过宽导致同快照其他条目不可查看，且行内“隐藏”按钮点击无响应

- **文件与行号**：
  - `lib/ui/pages/developer_page/developer_entry_detail.dart:53,62,66-70,113`
  - `lib/ui/pages/developer_page/developer_entry_detail.dart:607-630`
- **触发步骤**：
  1. 在手机或桌面分栏打开 `business.user_profile` 查看 `studentId` 明文，然后点击顶部“隐藏”按钮或返回来源列表，再重新打开该条目（或打开另一条含个人字段的条目如 `session.auth`）点击“查看”。
  2. 在宽屏双栏模式下，先选中条目 A，再点击条目 B，然后尝试在条目 B 中点击“查看”个人字段。
  3. 在详情树中点击某个人字段右侧的“查看”，按钮文字变为“隐藏”，再次点击该行内“隐藏”按钮。
- **影响**：
  - `_hideReveals()`、`didUpdateWidget`、`dispose` 都会调用 `controller.revokeReveals()`，进而执行 `_vault.clear()` 清空**整份快照**所有条目的个人字段原文。用户只要离开过任意一个详情页、切换过双栏条目、或点过一次“隐藏”，整份快照内所有个人字段全部报“暂不可查看原文”，必须整轮刷新快照才能恢复。
  - 宽屏双栏从 A 切换到 B 时，A 的 `dispose` 通过 `scheduleMicrotask(controller.revokeReveals)` 在下一微任务执行，会直接把刚挂载的 B 的可揭示数据清掉。
  - 详情树行内“隐藏”按钮（L616-618）在 `isRevealed == true` 时把 `onTap` 设为 `null`，用户点击行内“隐藏”毫无反应。
- **建议修复**：
  - 区分“撤销当前界面展示的明文（仅清空页面局部 `_revealed` / `_revealedCredential` 并递增 `revealEpoch`）”与“彻底清空内存 `_vault`（仅在应用进入后台、会话/学校变化、刷新快照或关闭开发者模式时执行）”。
  - 离开详情页或切换条目时仅清空局部展示状态，不调用 `_vault.clear()`；真正退后台、会话变更、关闭模式时再执行 `_vault.clear()` + `revealEpoch++`。
  - 修复行内“隐藏”按钮：当 `isRevealed == true` 时 `onTap` 回调隐藏该单个 `pointer`（从 `_revealed` 移除并 `setState`），而非置 `null`。
- **对应设计要求**：`design.md` §3.6、§7（应用进入后台、离开敏感详情、退出登录、切换学校或关闭模式时撤销临时明文展示）。

---

### MF-6 [Medium] 跨学校/上下文切换失效链路存在缺口；`_discardAll()` 未清空导出路径；`contextKey` 含明文学号

- **文件与行号**：
  - `lib/features/education/services/edu_http_client_manager.dart:63-66`
  - `lib/features/developer/services/developer_diagnostics_controller.dart:132-142,175-181`
  - `lib/features/developer/models/developer_models.dart:142-165`
- **触发步骤**：
  1. 在开发者模式已加载快照状态下，触发 `SchoolStore.fetchSchool` 更新当前学校配置（或直接调用 `EduHttpClientManager.current.updateSchoolConfig(newSchool)`），观察快照是否立即被清空。
  2. 先导出一次快照生成 `state.lastExportPath`，随后退出登录或关闭开发者模式，检查 `state.lastExportPath`。
  3. 采集过程中上下文在未触发 `AuthSessionGuard.revision` 的情况下变化，进入 `refresh()` 的 `outcome.discarded` 分支，检查 `_vault.isEmpty`。
  4. 检查 `DeveloperSnapshot.contextKey` 的字符串内容。
- **影响**：
  - `EduHttpClientManager.updateSchoolConfig` 未调用 `AuthSessionGuard.notifyIdentityChanged()`，当学校配置变化未经过 `EducationCacheService.clearEduCache()` 时，旧快照和已展示明文不会自动撤销。
  - 游客/未初始化 `EduHttpClientManager` 场景下，`DeveloperCollectionContext.capture()` 仅读 `currentSchoolOrNull`（为 `null`），不读取 `PrefsKeys.SCHOOL_ID`，导致切换学校 ID 时 `schoolKey` 始终为 `''`。
  - `_discardAll()` 未传 `clearExportPath: true`，残留已删除的旧用户导出路径；`refresh()` 的 `outcome.discarded` 分支未调用 `_vault.clear()`，可能残留旧身份可揭示数据。
  - `DeveloperSnapshot.contextKey` 直接拼入明文 `studentId`（`'$epoch|$studentId|$schoolKey|$loginMode'`），虽然当前导出未输出 `contextKey`，但快照对象本身承载了未脱敏学号，违反“普通快照不携带原始敏感值”原则。
- **建议修复**：
  - 在 `EduHttpClientManager.updateSchoolConfig`（学校 code 或 website 变更时）调用 `AuthSessionGuard.notifyIdentityChanged()`。
  - `DeveloperCollectionContext.capture()` 在 `currentSchoolOrNull == null` 时回退读取 `PrefsKeys.SCHOOL_ID`；对 `studentId` 取哈希摘要（如 SHA-256 或 `Object.hash` 不可逆摘要）再拼入 `contextKey`，避免 `DeveloperSnapshot` 持有明文学号。
  - `_discardAll()` 补充 `clearExportPath: true`；`refresh()` 的 `outcome.discarded` 分支调用 `_vault.clear()`。
- **对应设计要求**：`design.md` §3.6、§6、§8 验收标准 5。

---

### MF-7 [Medium] 多处列表/文件枚举及日志预览发生静默截断，未标明截断与原始规模

- **文件与行号**：
  - `lib/features/developer/sources/storage_sources.dart:104-120`（`storage.hive_boxes`）
  - `lib/features/developer/sources/system_sources.dart:133-139`（`system.notifications`）
  - `lib/features/developer/sources/system_sources.dart:351-380`（`system.warehouse_files`）
  - `lib/features/developer/sources/system_sources.dart:548-575`（`system.files`）
  - `lib/features/developer/sources/log_sources.dart:30-47`（`logs.error_log`）
- **触发步骤**：
  1. `Hive` 任一 Box 键数 > 200，或待触发通知 > 200，或仓库目录文件 > 200，或应用文档/临时目录文件 > 50。
  2. `app_errors.log` 大小 > 32KB（如 100KB UTF-8 中文日志，解码后字符数 < 16384），采集并导出快照。
- **影响**：
  - 上述 4 处枚举均使用 `.take(limit)` 或 `if (count >= limit) break` 提前终止，但未在 `DeveloperRawEntry` 上设置 `truncated: true` 和 `originalCount`，且 `system.warehouse_files` / `system.files` 报告的 `fileCount`/`directFileCount`/`totalBytes` 实际只是被截断后的局部值，属于静默省略。
  - `logs.error_log` 未将 `preview.truncated` 与 `preview.sizeBytes` 透传给 `DeveloperRawEntry(truncated: preview.truncated, originalSize: preview.sizeBytes)`，导致详情页不显示截断提示、`snapshot.hasTruncation` 与导出 JSON 的 `truncation.truncated` 误报为 `false`（“无截断”）。
- **建议修复**：
  - `storage.hive_boxes`：`truncated: box.length > DeveloperCollectionLimits.maxCollectionItems`、`originalCount: box.length`。
  - `system.notifications`：`truncated: pending.length > DeveloperCollectionLimits.maxCollectionItems`、`originalCount: pending.length`。
  - `system.warehouse_files` 与 `system.files`：达到枚举上限后显式标记 `truncated: true`（并在字段中注明 `truncated: true` 或记录总条目数）。
  - `logs.error_log`：在 `DeveloperRawEntry` 上透传 `truncated: preview.truncated`、`originalSize: preview.sizeBytes`。
- **对应设计要求**：`design.md` §5（截断需显示原大小或数量及截断标记，不能静默省略）、§7（导出包含截断信息）。

---

### MF-8 [Medium] 含 `/` 的 `entryId` 路由参数风险；凭据空串状态不一致且普通快照采集阶段已读取凭据原文

- **文件与行号**：
  - `lib/routes/router.dart:72-75,505-524`
  - `lib/features/developer/sources/business_sources.dart:549,599-604`
  - `lib/features/developer/sources/storage_sources.dart:176,191,291-298`
  - `lib/core/services/secure_storage_service.dart:24,217-255`
  - `lib/features/developer/services/developer_credentials.dart:127-128,165`
- **触发步骤**：
  1. `Hive/request_cache` 中存在路径键（如 `/Program/list`、`GET:/Bus/today`），在手机端（窄屏）点击该条目触发 `AppRouter.push(AppRoutes.developerEntryPath(sourceId, entryId))`。
  2. Keychain 或 macOS fallback 中某凭据键存为空字符串 `""`，在 `session.credentials` 查看状态并尝试点击“查看凭据”。
  3. 进入开发者模式触发普通快照采集时，跟踪 `SecureStorageService.inspectReadOnly` 调用。
- **影响**：
  - `_safeCacheKey` / `_safeBoxKey` 未替换 `/`，导致 `entryId` 含 `/` 时 `Uri.encodeComponent` 生成 `%2F` 拼入路径段 `/Entry/:entryId`，在 `go_router` 不同平台/版本或深链还原中容易触发路径段拆分失败或无法匹配详情条目。
  - `SecureStorageInspection.configured` 仅判断 `!= null`（`developer_credentials.dart:127-128` 同理），而 `readValue()`（L165）判断 `isNotEmpty`，导致空串凭据被标记为“已配置”，点查看却提示“读取失败”。
  - `inspectReadOnly` 在普通快照采集阶段对全部 6 个凭据执行了 `_storage.read(key: key)` 与 `PrefsService.getString(fallbackPrefKey(key))`，虽然未写入快照，但已将所有凭据原文拉入 Dart 堆内存对象 `SecureStorageInspection`。
- **建议修复**：
  - 对进入路由的 `entryId`（如 `_safeCacheKey` / `_safeBoxKey`）将 `/`、`:` 等路径分隔符纳入替换或改用查询参数传递 `entryId`（如 `?entryId=...`），避免 `%2F` 进入路径段。
  - 统一非空判断：空字符串 `""` 在 `inspect()` 与 `readValue()` 中保持一致；并在 `inspectReadOnly` 中尽量使用 `containsKey`（`FlutterSecureStorage.containsKey` / `PrefsService.containsKey`）检查存在性，仅在用户主动触发单项查看 `readReadOnly` 时才读取凭据原文。
- **对应设计要求**：`design.md` §3.4、§4（默认不读取或传递凭据原文到普通快照）、§7。

---

## 三、可选建议（Optional Suggestions）

### OPT-1 [Low] 搜索与大数据渲染性能
- **位置**：`lib/ui/pages/developer_page/developer_overview_page.dart:132-136,401-430`、`lib/ui/pages/developer_page/developer_source_page.dart:101-104`、`lib/features/developer/services/developer_search_service.dart:68,85`
- **现象**：每次输入字符都在 `build()` 中同步遍历快照并对每条记录调用 `jsonEncode(entry.value)`；概览页搜索命中列表直接全量构建在 `SettingsGroup` 内无分页；`developer_source_page.dart:101` 直接实例化 `const DeveloperSearchService()` 而未复用 `developerSearchServiceProvider`。
- **建议**：在 `DeveloperSearchService` 或控制器层按快照缓存预编码搜索文本（或在输入侧加防抖），概览页搜索结果同样做分页/限量展示，并统一通过 `developerSearchServiceProvider` 读取。

### OPT-2 [Low] 生命周期补充 `inactive` 与桌面双栏体验优化
- **位置**：`lib/ui/pages/developer_page/developer_entry_detail.dart:73-79`、`developer_overview_page.dart:50-56`、`developer_source_page.dart:54-60,268-306,421`
- **现象**：
  - 生命周期仅监听 `paused`/`hidden`/`detached`，未包含 `AppLifecycleState.inactive`，iOS 切多任务预览时可能截屏到已揭示明文。
  - 宽屏 `McTwoPane` 外层包在单个 `SingleChildScrollView` 内，左侧条目列表滚到底部并选中条目时，右侧详情留在顶部视口之外。
  - 来源页描述卡中的刷新按钮（`developer_source_page.dart:421`）在 `state.isCollecting` 时未禁用，可重复点击。
- **建议**：监听 `AppLifecycleState.inactive` 撤销当前界面明文展示；宽屏 `McTwoPane` 两侧各自独立滚动；刷新按钮改为 `onPressed: state.isCollecting ? null : _refresh`。

### OPT-3 [Low] `overview.app_info` 推测更新时间与多语言文案一致性
- **位置**：`lib/features/developer/sources/overview_sources.dart:80`、`lib/features/developer/sources/*.dart`、`lib/features/developer/services/developer_export_service.dart:125-127`
- **现象**：`runtime_summary` 设置了 `updatedAt: DateTime.now()`，但该摘要并无独立业务更新时间（`design.md` §5 要求“没有更新时间时不推测”）；各源的 `sideEffectNotes`/`platformNotes` 为硬编码中文，而 `message`/`errorMessage` 为硬编码英文，非中文环境下同页混显。
- **建议**：移除 `overview_sources.dart:80` 的 `updatedAt: DateTime.now()`；后续可将 `sideEffectNotes`/`platformNotes` 与常见状态说明纳入 ARB。

### OPT-4 [Low] 真机平台验证（F5）与产物清理
- **位置**：`changes/developer-mode/task.md:60`、`coverage/`
- **现象**：F5（真机 Keychain/Keystore、HomeWidget、通知插件、沙盒路径、剪贴板与真机 UI）尚未执行（文档已如实标注，未冒充完成）；工作树存在未跟踪的 `coverage/` 目录。
- **建议**：在真机验证后补全 F5 或由验收方明确豁免；提交前移除未跟踪 `coverage/` 产物。

---

## 四、整套测试 9 项失败核对与最小修复审查

通过检查 `/tmp/full_test_coverage_final.log`、对应测试文件、业务源码及 `git log`，**确认 9 项失败全部属于基线 HEAD `eea97272a7caf87dec60d9a83be4f71b90361ec5` 的既有问题**，并非开发者模式改动引入。为满足用户“最终全套测试通过且不得跳过/删除/弱化测试”的要求，逐项给出根因与最小修复方案：

| # | 失败测试 | 确认根因 | 最小修复方案（不跳过/不删除/不弱化） |
| --- | --- | --- | --- |
| 1-2 | `test/unit/mcp_token_store_test.dart`:<br>- `saving an empty token clears the stored value`<br>- `clear removes the stored token` | 在 macOS 宿主上运行测试时，`SecureStorageService.delete()` / `write()` 调用 `_deleteFallback()` 访问 `PrefsService.instance`，但该测试未初始化 `PrefsService`，抛出 `Bad state: PrefsService 尚未初始化`，导致返回 `false`。 | 在 `test/unit/mcp_token_store_test.dart` 的 `setUp()` 中加入 `SharedPreferences.setMockInitialValues(<String, Object>{}); await PrefsService.init();`，保留全部既有断言（也可顺带验证 macOS fallback 清理行为）。 |
| 3-4 | `test/widget/macos_sidebar_test.dart`:<br>- `MacosSidebar should highlight only the selected item in light mode`<br>- `MacosSidebar should use the dark selection and label colors` | `test/widget/macos_sidebar_test.dart:63` 的 `_itemDecoration` 取 `find.ancestor(of: find.text(label), matching: find.byType(Container)).first` 并执行 `container.decoration! as ShapeDecoration`，因 `luamris_ui` 的 `McSidebar` 内部 widget 结构更新，最近一层 `Container` 的 `decoration` 为 `null`，触发空值异常。 | 对照当前 `luamris_ui` 中 `McSidebar` 实际承载选中态背景的 widget（例如带 `ShapeDecoration` 的 `Container`/`DecoratedBox`），修正 `_itemDecoration` 查找器定位到真正绘制选中背景的节点；若 `luamris_ui` 选中色确已按设计更新则同步核对预期值，保留亮/暗色选中高亮、未选中透明、图标与文字颜色全部断言。 |
| 5 | `test/widget/profile_page_test.dart`:<br>- `should_use_settings_styles_and_align_credits_when_signed_in` | 基线提交 `1e7a09a` 修改 `ProfilePage`（`profile_page.dart:137-142,163`）：宽度 `> 600`（桌面端）不再渲染 `PageAppBar`（`appBar: isMobile ? appBar : null`），且已登录账号卡片支持点击登出（`onTap: _logout`）。测试以 `800×1050` 桌面宽度运行，仍断言 `PageAppBar` 存在且 `accountTile.onTap` 为 `null`。 | 在 `profile_page_test.dart` 中按当前真实响应规则分别验证：桌面宽（`800×1050`）下无 `PageAppBar`、学分对齐与字号样式正确、且登录态账号卡片 `onTap` 非空（可触发登出）；并补充/保留窄屏（`<= 600`）下 `PageAppBar` 与标题 `'我的'` 22px 字号断言。 |
| 6 | `test/widget/mobile_navigation_accessibility_test.dart`:<br>- `should_render_frosted_glass_surface_with_top_border` | 基线提交 `7b7d0f8` 后 `lib/platform/mobile/bottom_navigation.dart:36` 显式传入 `showTopBorder: false`，与测试第 97 行 `expect(bar.showTopBorder, isTrue)` 冲突。 | 核对 `7b7d0f8` 的 UI 意图：若底部栏去顶边框是有意设计，则将测试第 97 行更新为 `expect(bar.showTopBorder, isFalse)` 并同步测试名（仍完整断言 `FrostedGlassBar`、`BackdropFilter`、`showTopBorder`、`showBottomBorder`）；若是误改则将 `bottom_navigation.dart:36` 恢复为 `showTopBorder: true`。 |
| 7 | `test/widget/schedule_personalization_test.dart`:<br>- `should render personalization sections and preview` | `ScheduleColorThemeCatalog.defaultThemeId`（`schedule_color_themes.dart:62`）已从 `macchiatoId` 改为 `lumarisId`（默认主题为 `Lumaris`），测试第 82 行仍断言 `find.text('Macchiato'), findsNWidgets(2)`。 | 将测试第 82 行默认主题名断言更新为 `expect(find.text('Lumaris'), findsNWidgets(2))`，保持浅色/深色两个颜色池默认主题名称的精确数量断言。 |
| 8-9 | `test/widget/course_detail_sheet_test.dart`:<br>- `should show the auto pool color on the swatch`<br>- `should use the dark pool when isDark is true` | 同上：默认主题改为 `Lumaris`（按课程名 HSL 算法生成 0.75 alpha 颜色），而测试第 65-71 行与第 92-98 行仍用旧默认色池 `scheduleDefaultLightColorPool` / `scheduleDefaultDarkColorPool`（Macchiato）计算期望颜色。 | 更新两项测试的期望值计算，调用当前真实默认解析逻辑（`ScheduleColorResolver` + `ScheduleColorThemeCatalog.defaultThemeId` / Lumaris 亮暗模式），同时可补充显式选择固定色池主题的用例，确保亮/暗模式自动配色逻辑均被严格断言。 |

> 说明：关于 `implementation-report.md` §2.3 提到的 `test/unit/education_state_manager_test.dart` 偶发时序问题（`PaymentStore.toggleTileShow` 异步 `loadData` 在 `ProviderContainer` dispose 后触发），建议在复核全套测试时一并检查 `PaymentStore` 的 mounted/ref 生命周期保护，避免 CI 偶发抖动。

---

## 五、首轮复审门禁（历史保留）

`qodercli` 完成以下工作后可提交复审：
1. 修复全部 **8 项必修复项（MF-1 至 MF-8）**，并为每项补充针对性的单元/组件回归测试（覆盖 `entry.name/key` 脱敏、`storage.prefs` 未知字段隐藏、Provider 失败状态序列化、`_knownFields` 全小写校验、URL path/无 `=` 参数与超长 JSON 脱敏、详情隐藏/切条目/返回后再次揭示与行内隐藏、`EduHttpClientManager.updateSchoolConfig` 触发失效、各源截断标记及含 `/` 的 `entryId` 路由）。
2. 按第四节最小修复方案修复 9 项既有测试失败，确保 `flutter analyze` 与完整 `flutter test` 全部通过（0 失败、0 跳过新增）。

---

## 六、第二轮独立复审（2026-12-16）

- **复审结论**：**通过，允许进入最终整套测试与提交门禁**。
- **复审方式**：逐行阅读修复后的业务源码、回归测试、9 项基线测试 diff、`PaymentStore` diff，并核验 `/tmp/developer_mode_*_phase2.log` 原始日志证据（不依赖 `fix-report.md` 自判）。
- **说明**：受沙盒隔离限制，本轮未在沙盒内直接调用外部 `flutter` 二进制，但已独立核验 `/tmp/developer_mode_*_phase2.log` 全部 5 份原始日志及对应源码/测试断言，且最终整套测试将按流程在审核通过后统一执行。

### 6.1 必修复项（MF-1 至 MF-8）关闭核实

| 编号 | 状态 | 独立核实的代码与测试证据 |
| --- | --- | --- |
| MF-1 | **已关闭** | `developer_collector.dart:191-192,214-215,227-252` 在正常与 `catch` 分支均通过 `_safeLabel`（`redactText` + 异常退回 `hiddenMask`）与 `_sanitizeMeta` 处理 `name`/`key`/`meta`；`storage_sources.dart:183-213` 与 `business_sources.dart:549-551,599-608` 均统一使用替换了 `%`/`?`/`/`/`:`/超长键的 `safeKey`；`system_sources.dart:520,531` 使用稳定逻辑 `id` 作为 `key`。`developer_review_regression_test.dart` 与 `developer_sources_regression_test.dart` 已覆盖正常及异常分支。 |
| MF-2 | **已关闭** | `storage_sources.dart:280-307` 新增 `_nestedBusinessPrefKeys`（覆盖全部 12 个业务 JSON Pref 键），`_prefEntryFor` 设为 `allowUnknownFields: !isPersonalPref && !isDynamicPref && !_nestedBusinessPrefKeys.contains(key)`，阻断 `storage.prefs` 未知字段旁路。`developer_sources_regression_test.dart` 已覆盖验证。 |
| MF-3 | **已关闭** | `developer_state_observer.dart:45-68,286-288,329-340`：`onProvider` 立即经 `_serializeState` -> `DeveloperRedactor().redactEntry` 转为不可变脱敏 `Map<String, Object?>` 存入 `_states`，不再持有原始 `PaymentState`/`UserState` 引用；`_serializeState` 优先识别 `value['failed'] == true` 并包裹 `try/catch`，消除强转崩溃；构造时监听 `AuthSessionGuard.revision` 触发 `clear()`。 |
| MF-4 | **已关闭** | `developer_redactor.dart:97-412` 全部 `_knownFields` 已标准化为小写；L466-473 将 `rootKey` 凭据判断提升至 `personal` 标量分支之前；L618-636 对超过 `maxJsonParseLength` 的 JSON 容器返回 `hiddenMask` 并记录截断/原始长度，嵌套 JSON 递归透传 `depth + 1`；L699-775 `redactUrlString` 恒脱敏 `uri.path`、无 `=` 查询段返回 `credentialMask`；L799-800 `_keyValuePattern` 覆盖带引号含空格密码与通用后缀键。 |
| MF-5 | **已关闭** | `developer_entry_detail.dart:46-61,101-111`：离开详情、切换条目、点击顶部“隐藏”与行内 `_hidePersonal(pointer)` 仅清理页面局部 `_revealed`/`_revealedCredential`，不再调用 `_vault.clear()`，同快照内切回或其他条目可继续揭示；L615-623 行内“隐藏”按钮 `onTap` 已绑定 `widget.onHide(widget.pointer)`；`inactive`/`paused`/`hidden`/`detached` 仍通过 `_controller?.revokeReveals()` 彻底清空 `_vault` 并递增 `revealEpoch`。 |
| MF-6 | **已关闭** | `edu_http_client_manager.dart:64-72` 在 `code` 或 `website` 实际变化时调用 `AuthSessionGuard.notifyIdentityChanged()`；`developer_models.dart:142-185` 在未初始化客户端时回退读取 `PrefsKeys.SCHOOL_ID`，`contextKey` 改用 16 位十六进制 `_stableDigest(studentId)` 不再含明文学号；`developer_diagnostics_controller.dart:132-143,172-186` 在 `_discardAll()` 与 `refresh()` 丢弃分支均清理 `_vault` 与 `lastExportPath`，并增加 `state.isCollecting` 重入保护。 |
| MF-7 | **已关闭** | `storage_sources.dart:104-125`（`storage.hive_boxes`）、`system_sources.dart:125-143`（`system.notifications`）、`system_sources.dart:354-393`（`system.warehouse_files`）、`system_sources.dart:559-597`（`system.files`）与 `log_sources.dart:46-47`（`logs.error_log`）均已显式传递 `truncated`、`originalCount`/`originalSize` 并在值中标注限制信息，消除静默截断。 |
| MF-8 | **已关闭** | `router.dart:74-75,246-258` 改为 `/Entry?entryId=...` 查询参数传参，避开 `%2F` 路径段拆分风险；`secure_storage_service.dart:34-72,246-331` 与 `developer_credentials.dart:107-196` 将普通快照检查改为 `containsKey`（不读取凭据原文），明确区分 `exists`/`contentStatus`（`valid`/`empty`/`unknown`/`absent`）与 `configured`，按需读取与空串语义一致。 |

### 6.2 可选建议（OPT-1 至 OPT-4）核实

- **OPT-1（已关闭）**：`developer_search_service.dart:30-78` 使用 `Expando<_SnapshotSearchCache>` 按快照身份缓存脱敏搜索文本；`developer_overview_page.dart:409-461` 增加搜索结果分页；`developer_source_page.dart` 复用 `developerSearchServiceProvider`。
- **OPT-2（已关闭）**：`inactive` 生命周期撤销、宽屏 `McTwoPane` 双独立 `SingleChildScrollView` 及来源页刷新按钮禁用/防重入均已落实。
- **OPT-3（部分关闭/合理延后）**：`overview_sources.dart:61-82` 已移除推测的 `updatedAt: DateTime.now()`；诊断说明文案多语言化作为非阻塞后续优化保留。
- **OPT-4（如实保留）**：F5 真机/目标平台验证仍未执行，已在 `task.md`、`implementation-report.md`、`fix-report.md` 如实标注未验证，未虚构通过；未跟踪 `coverage/` 目录需在提交前清理或排除。

### 6.3 9 项基线测试修复与 `PaymentStore` 防护审查

- **9 项既有基线测试调整**：逐项核对 `git diff` 确认全部准确反映当前既定产品行为，**未跳过、未删除、未削弱断言**（其中 `profile_page_test.dart` 补充了 `390×844` 窄屏 `PageAppBar` 用例，`macos_sidebar_test.dart` 精确断言滑动高亮层颜色与 Y 偏移）。
- **`PaymentStore` dispose 防护**：`lib/state/payment_store.dart:96-209` 增加 `_disposed` 标志并在 `build()` 注册 `ref.onDispose`，各异步点及 `finally`/`reload()` 前均正确保护；`test/unit/education_state_manager_test.dart:153-171` 通过 `Completer` 稳定复现并验证 dispose 后忽略异步结果。

### 6.4 阶段二日志证据核验

| 日志文件 | 核验结果 |
| --- | --- |
| `/tmp/developer_mode_analyze_phase2.log` | `No issues found! (ran in 6.3s)`（与报告一致） |
| `/tmp/developer_mode_gen_l10n_phase2.log` | 退出码 0，8 个 ARB 与生成文件一致 |
| `/tmp/developer_mode_targeted_phase2.log` | `+138: All tests passed!`（与报告一致） |
| `/tmp/developer_mode_baseline_phase2.log` | `+41: All tests passed!`（与报告一致） |
| `/tmp/developer_mode_full_test_phase2.log` | `+1103: All tests passed!`（与报告一致） |

### 6.5 本轮新增非阻塞建议（不阻断门禁）

1. **R2-OPT-1 [Low] `mcp_token_store_test.dart` 跨平台测试可移植性**
   - **位置**：`test/unit/mcp_token_store_test.dart:72-86`
   - **复现**：在 Linux 或 Windows 宿主运行 `flutter test test/unit/mcp_token_store_test.dart` 时，`SecureStorageService._shouldUseMacOsFallback` 为 `false`，`platform failures use the macOS preferences fallback` 会因期望 `save` 返回 `true` 而失败。
   - **影响**：仅影响非 macOS 宿主/Linux CI，不影响当前 macOS 验证。
   - **建议**：按 `Platform.isMacOS` 分支断言（macOS 验证 fallback 写入与读取，非 macOS 验证返回 `false` / `null`）。
2. **R2-OPT-2 [Low] 宽屏双栏高度下界保护**
   - **位置**：`lib/ui/pages/developer_page/developer_source_page.dart:305`
   - **复现**：宽屏模式下若可用高度极端缩小至小于 `McSpacing.md`（16px），`constraints.maxHeight - McSpacing.md` 可能为负值。
   - **影响**：极端小窗场景可能触发布局断言。
   - **建议**：改为 `(constraints.maxHeight - McSpacing.md).clamp(0.0, double.infinity)`。

### 6.6 最终门禁判定

- **是否允许进入最终整套测试与提交门禁**：**允许（通过）**。
- **进入提交前注意事项**：
  1. 按流程统一执行最终整套 `flutter analyze` 与 `flutter test`；
  2. 勿将未跟踪的 `coverage/` 产物及任务前已有修改的两个无关文件（`lib/ui/components/tiles/editable_tile_wrapper.dart`、`lib/ui/pages/home_page/tiles_widget.dart`）混入开发者模式提交；
  3. F5 真机/目标平台验证仍保持未验证状态，后续在真机补测后更新状态。

---

## 七、最终小范围确认（R2-OPT-1 / R2-OPT-2，2026-12-16）

- **确认结论**：**最终确认通过**（无阻塞问题，可直接执行最终整套 `flutter analyze` / `flutter test` 与提交门禁）。
- **关闭证据**：
  - **R2-OPT-1（已关闭）**：`test/unit/mcp_token_store_test.dart:74-93` 已按 `Platform.isMacOS` 分支断言——macOS 完整保留 fallback 读写与 Prefs 键断言，非 macOS 断言返回 `false`/`null` 且不写入 `storage` 与 `PrefsService` fallback 键。
  - **R2-OPT-2（已关闭）**：`lib/ui/pages/developer_page/developer_source_page.dart:305-308` 已将宽屏高度修改为 `(constraints.maxHeight - McSpacing.md).clamp(0.0, double.infinity)`；`test/widget/developer_mode_test.dart:1091-1103` 新增 `should_clamp_wide_layout_height_on_extremely_small_height`，在 `1400×60` 极矮宽窗口下断言 `McTwoPane` 存在、无异常且高度为 `0`。
  - **日志核验**：`/tmp/developer_mode_r2opt_targeted.log` 确认 `+33: All tests passed!`，`/tmp/developer_mode_r2opt_analyze.log` 确认 `No issues found! (ran in 6.9s)`。
