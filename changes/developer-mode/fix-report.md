# 开发者模式复审修复报告

最终状态：agy 已在 `review-report.md` 第六、七节独立确认所有必修复项及 R2-OPT-1、R2-OPT-2 关闭。本报告下文为修复过程记录，最终验收结果见 [final-validation.md](final-validation.md)。

状态：agy 第二轮独立复审已通过并关闭 MF-1 至 MF-8（见 `review-report.md` §6）；已针对 §6.5 的 R2-OPT-1、R2-OPT-2 完成修复与定向测试、格式化及静态分析，**等待 agy 对这两处最终确认**。以下第 1 至 5 节保留第二阶段修复与验证记录；审核结论以 agy 维护的 `review-report.md` 为准，不改写任何发现为“已审核关闭”。

- 基线 HEAD：`eea97272a7caf87dec60d9a83be4f71b90361ec5`
- 工作分支：`master`
- 提交状态：未 commit、未 push；HEAD 未变化。
- 审核报告：`changes/developer-mode/review-report.md` 由 agy 维护，本轮**未修改**。
- 平台验证：F5（真实目标平台/真机验证）仍未完成，详见 `implementation-report.md` §3；本轮未宣称已做真实平台验证。
- 关联文档：[review-report.md](review-report.md)、[task.md](task.md)、[implementation-report.md](implementation-report.md)、[data-source-coverage.md](data-source-coverage.md)。

---

## 1. 必修复项 MF-1 至 MF-8 逐项映射

> 所有新增/调整测试均使用合成账号、合成凭据、合成缓存、合成日志与临时目录；未读取真实用户凭据或日志。

### MF-1：条目名称/键/异常 meta 未统一脱敏

**修复位置与行为**

- `lib/features/developer/services/developer_collector.dart`
  - `_sanitizeEntry` 正常分支与 `catch` 兜底分支都通过 `_safeLabel` 处理 `raw.name` 与 `raw.key`；`_safeLabel` 调用 `DeveloperRedactor.redactText`，脱敏异常时返回 `hiddenMask`。
  - `_sanitizeMeta` 对 `raw.meta` 统一调用 `DeveloperRedactor.redactEntry`（允许已知结构扩展字段），脱敏异常时返回空 Map，不再直接透传原始 meta。
  - 错误消息仍通过 `_sanitizeMessage`（脱敏后截断）处理。
- `lib/features/developer/sources/storage_sources.dart`
  - `storage.request_cache` 的条目 `id`/`name`/`key` 统一使用 `_safeBoxKey` 结果 `safeKey`，不再把原始 `keyText` 赋给 `name`；`_safeBoxKey` 对含 `%`、`?`、`/`、`:` 或长度 > 80 的键改用稳定逻辑键。
- `lib/features/developer/sources/business_sources.dart`
  - `_safeCacheKey` 对含 `%`、`?`、`/`、`:` 或长度 > 80 的缓存键统一替换为 `request_cache_legacy_<index>`，条目 `id`/`key` 始终使用 `safeKey`，不因键不含 `%` 而绕过；请求路径由统一脱敏处理。
- `lib/features/developer/sources/system_sources.dart`
  - `_fileMetadataEntry`、`_directoryMetadataEntry` 的条目 `key` 使用稳定逻辑 `id`，文件原始操作系统路径仅在 `rawValue.path` 中出现并交由脱敏器替换用户目录。
- 普通快照、搜索、复制与导出继续统一走已脱敏快照，不含原始 URL 参数或本机用户名路径。

**回归测试**

- `test/unit/developer_review_regression_test.dart`
  - `should_redact_entry_name_key_error_message_and_meta_before_snapshot`
  - `should_redact_catch_branch_labels_and_meta_when_redactor_throws`
- `test/unit/developer_sources_regression_test.dart`
  - `should_use_safe_names_and_keys_for_storage_request_cache_entries`
  - `should_use_safe_cache_keys_for_business_program_cache_entries`
  - `should_use_logical_file_keys_and_redact_background_paths`

### MF-2：`storage.prefs` 业务 JSON 未知字段放行旁路

**修复位置与行为**

- `lib/features/developer/sources/storage_sources.dart`
  - 新增 `_nestedBusinessPrefKeys`，包含 `COURSE_DATA`、`IGNORE_DATA`、`CUSTOM_COURSE_DATA`、`GUEST_COURSE_DATA`、`WAREHOUSE_IMPORT_DATA`、`SEMESTER_DATA`、`TIME_DATA`、`SCHEDULE_TIME_DATA`、`ALL_SCORE_DATA`、`EXAM_DATA`、`INFO_DATA`、`SCHOOL_DATA`。
  - `_prefEntryFor` 的 `allowUnknownFields` 改为 `!isPersonalPref && !isDynamicPref && !_nestedBusinessPrefKeys.contains(key)`；业务 JSON 键与历史动态键均走未知字段保守隐藏，仅明确受信任的普通应用配置结构允许扩展字段。
- 未知字段值显示 `[hidden]`，个人字段仍脱敏并登记临时查看路径，不能通过 `storage.prefs` 搜索/导出旁路读取。

**回归测试**

- `test/unit/developer_sources_regression_test.dart`
  - `should_hide_unknown_fields_for_all_nested_business_pref_keys`（覆盖 9 个业务 Pref 键；断言未知字段为 `[hidden]`、`studentId` 脱敏且可临时查看、受信任 `COURSE_REMINDER_PLAN` 扩展字段仍保留）

### MF-3：Observer 失败强转崩溃与常驻敏感原始引用

**修复位置与行为**

- `lib/features/developer/services/developer_state_observer.dart`
  - `DeveloperObservedStore` 增加 `serializedState`；`toJson` 优先使用已序列化摘要。
  - `_serializeState` 在类型化分支之前识别 `{'failed': true, 'errorType': ...}` 占位 Map 并原样保留为摘要，不再强转成 `ScheduleState`/`UserState` 等类型；未知/异常值返回 `{'store': key}`，不向整个 `runtime.stores` 传播异常。
  - `_serializeState` 对序列化后的状态再执行 `DeveloperRedactor.redactEntry`，确保敏感字段不以明文摘要存在。
  - `DeveloperProviderObservation.onProvider` 立即序列化为 `Map<String, Object?>` 后存入 `_states`，不再持有原始 Store 状态对象引用（含支付密码/Cookie 等）。
  - 构造时监听 `AuthSessionGuard.revision`，会话/学校/身份变化时 `clear()` 清理观察摘要；`onProviderFailed` 记录失败类型摘要，`onProviderDisposed` 清理。
- `lib/main.dart` 保持挂载 `DeveloperStateObserver()`，但此时静态单例只持有已脱敏的可序列化摘要。

**回归测试**

- `test/unit/developer_review_regression_test.dart`
  - `should_serialize_failed_maps_for_every_tracked_store_without_casting`（遍历全部登记 Store，覆盖失败 Map 与异常类型值）
  - `should_store_only_serialized_maps_and_clear_on_session_revision`（序列化摘要不含合成学号/Cookie；`notifyIdentityChanged` 与 `invalidate` 后清空）
- `test/unit/developer_mode_core_test.dart` 既有 Observer 测试继续通过：`should_not_activate_providers_and_only_record_read_stores`、`should_serialize_every_registered_store_state_explicitly`、`should_forward_provider_lifecycle_callbacks_to_observation`、`should_render_known_store_snapshots_for_observer`。

### MF-4：Redactor 多条规则失效/绕过

**修复位置与行为**

- `lib/features/developer/services/developer_redactor.dart`
  - `_knownFields` 全部改为 `normalizeKey` 后的小写形式；新增 `knownFields` 只读访问器，测试断言所有键均已标准化。
  - `redactUrlString`：对有效 URL 恒对 `uri.path` 执行 `_redactNonUrlText` 脱敏（邮箱、token、键值、用户目录），不再因无 query/fragment 早退；`_sanitizeQueryString` 对无 `=` 的查询段返回 `credentialMask`；fragment 恒遮蔽；无 scheme 的路径/查询串同样脱敏。
  - `_redactString`：`isUrlKey` 分支经 URL 脱敏后仍做长度截断；超过 `maxJsonParseLength` 且形似 JSON 容器的字符串不再回退明文，而是返回 `hiddenMask` 并记录 `truncated`/`originalSize`；嵌套 JSON 字符串递归时透传 `depth + 1`，无法通过多层 JSON 字符串绕过 `maxDepth`。
  - `_keyValuePattern` 增强：覆盖带引号且含空格的密码值、`*token`/`*password`/`*secret` 后缀键与 `luminous_mcp_token` 等变体，并处理不完整 JSON 的键值文本。
  - `redactEntry` 将 `rootKey` 凭据字段判断提升到 `sensitivity == personal` 标量分支之前；凭据根标量直接返回 `credentialMask`，不登记 `revealValues`。
- 原有脱敏原则保持不变：普通快照、搜索、复制、导出仍只使用脱敏结果；凭据原文不进入快照/搜索/导出。

**回归测试**

- `test/unit/developer_review_regression_test.dart`
  - `should_keep_every_known_field_normalized_lowercase`
  - `should_redact_url_path_userinfo_plain_query_and_fragment_credentials`
  - `should_hide_oversized_json_and_stop_at_max_depth_in_nested_json`
  - `should_mask_quoted_spaced_and_suffixed_key_value_pairs_in_text`
  - `should_mask_credential_root_before_personal_scalar_reveal`
- `test/unit/developer_mode_core_test.dart` 既有 Redactor 用例全部继续通过。

### MF-5：详情揭示库清库过宽与行内“隐藏”无响应

**修复位置与行为**

- `lib/ui/pages/developer_page/developer_entry_detail.dart`
  - `_hideReveals`（顶部“隐藏”按钮）仅清空当前页面局部 `_revealed`/`_revealedCredential`，不再调用全库 `revokeReveals()`。
  - `didUpdateWidget` 在条目或来源切换时仅清空局部展示状态；`dispose` 仅清空局部展示状态，不清空 `DeveloperRevealVault`。
  - 新增 `_hidePersonal(pointer)`：行内已揭示按钮的 `GestureDetector`/`Semantics` `onTap` 始终可用，点击仅隐藏对应 `pointer`，不再在 `isRevealed == true` 时置 `null`；其他字段保持揭示。
  - `_revokeReveals(notifyController: true)` 在 `inactive`/`paused`/`hidden`/`detached` 生命周期触发，清空局部展示并调用 controller `revokeReveals()` 清空 vault + 递增 `revealEpoch`；`ref.listen` 监听 `revealEpoch` 同步清理局部明文。
  - 会话/学校变化、刷新丢弃、关闭模式仍由 controller 清空 vault 与导出路径。
- `developer_overview_page.dart`、`developer_source_page.dart`、`developer_entry_page.dart` 生命周期监听补齐 `AppLifecycleState.inactive`（同时覆盖 `paused`/`hidden`/`detached`）。

**回归测试**

- `test/widget/developer_mode_test.dart`
  - `should_keep_vault_across_wide_entry_switch_and_return`（宽屏 A→B→非敏感条目→A，揭示库仍支持再次查看）
  - `should_hide_single_inline_reveal_and_allow_reveal_again`（仅隐藏单字段，其他字段仍揭示；顶部隐藏后 vault 仍可再次揭示；行内隐藏后可重新查看）
  - `should_revoke_reveals_when_app_becomes_inactive_only`（`inactive` 清空个人/凭据明文与 vault；`resumed` 后可重新查看）
  - `should_revoke_reveal_on_pause_controller_epoch_and_keep_vault_on_dispose`、`should_reveal_personal_field_temporarily_and_keep_copy_masked`、凭据揭示相关既有测试继续通过。
- `test/unit/developer_mode_core_test.dart`
  - `should_populate_vault_and_clear_previous_reveals`、`should_clear_reveals_when_revoked` 继续通过。

### MF-6：学校上下文失效缺口、导出路径残留与 contextKey 明文学号

**修复位置与行为**

- `lib/features/education/services/edu_http_client_manager.dart`
  - `updateSchoolConfig` 比较旧/新 `code` 与 `website`，仅在实际变化时调用 `AuthSessionGuard.notifyIdentityChanged()`；仅名称变化不误触发失效。
- `lib/features/developer/models/developer_models.dart`
  - `DeveloperCollectionContext.capture()` 在 `currentSchoolOrNull == null` 时回退读取 `PrefsKeys.SCHOOL_ID`，生成 `school_id:<id>` 的 `schoolKey`。
  - `contextKey` 改为 `$epoch|${_stableDigest(studentId)}|$schoolKey|$loginMode`，`_stableDigest` 输出 16 位十六进制摘要，不再包含明文学号；保留 `persistedStudentId` 用于 `isCurrent` 比较。
- `lib/features/developer/services/developer_diagnostics_controller.dart`
  - `_discardAll()` 传入 `clearExportPath: true`，清空快照同时清除 `lastExportPath` 并清理 vault/在途采集。
  - `refresh()` 的 `outcome.discarded`/上下文不一致分支清空 vault、递增 `revealEpoch`、清空快照与导出路径。
  - `refresh()` 增加 `state.isCollecting` 重入保护。
- 关联会话同步：`lib/state/user_store.dart`、`lib/features/education/services/login_mode_service.dart` 在身份/登录模式变化时通知 `AuthSessionGuard`；`auth_session_guard.dart` 提供只递增计数的 `revision` 与 `notifyIdentityChanged()`。

**回归测试**

- `test/unit/developer_review_regression_test.dart`
  - `should_notify_identity_revision_only_when_school_config_changes`
  - `should_fallback_to_school_id_and_digest_student_id_in_context`
  - `should_clear_export_path_vault_and_ignore_reentrant_refresh_when_discarded`
  - `should_clear_export_path_and_cleanup_files_when_school_config_changes`
- `test/unit/developer_mode_core_test.dart` 既有控制器会话变化/禁用清理测试继续通过。
- `test/widget/developer_mode_test.dart` 既有 `should_clear_snapshot_and_exports_when_session_changes` 继续通过。

### MF-7：集合/文件枚举与日志预览静默截断

**修复位置与行为**

- `lib/features/developer/sources/storage_sources.dart`
  - `storage.hive_boxes`：记录 `entryCount: totalKeys`、仅展示前 `maxCollectionItems` 个键；`truncated: totalKeys > maxCollectionItems`、`originalCount: totalKeys`，并在值中标注 `truncated`。
- `lib/features/developer/sources/system_sources.dart`
  - `system.notifications`：`pending.length > maxCollectionItems` 时设置 `truncated: true`、`originalCount: pending.length`，值中保留总 `count` 与截断标记。
  - `system.warehouse_files`：完整遍历统计 `fileCount`，达到收集上限后不再累加字节，显式输出 `truncated`、`countedBytesLimit` 与 `originalCount: fileCount`。
  - `system.files`：完整统计直接文件数与总字节，列表限制 50 条；显式输出 `truncated`、`listedFileLimit` 与 `originalCount: directFileCount`。
- `lib/features/developer/sources/log_sources.dart`
  - `logs.error_log` 透传 `truncated: preview.truncated` 与 `originalSize: preview.exists ? preview.sizeBytes : null`，值中保留 `truncated`/`sizeBytes`/`readBytes`；导出 JSON 的 `truncation.truncated` 与条目截断元数据同步为真实状态。

**回归测试**

- `test/unit/developer_sources_regression_test.dart`
  - `should_mark_truncated_hive_box_keys_with_original_count`
  - `should_mark_truncated_pending_notifications_with_original_count`
  - `should_mark_truncated_warehouse_repository_files_and_count_limit`
  - `should_mark_truncated_directory_files_with_listed_limit_and_totals`
  - `should_propagate_log_preview_truncation_and_original_size_to_export`
- `test/unit/developer_mode_core_test.dart` 既有导出截断测试与 `developer_sources_test.dart` 日志/系统源测试继续通过。

### MF-8：含 `/` 的 entryId 路由风险与凭据空串/存在检查语义

**修复位置与行为**

- `lib/routes/router.dart`
  - 详情路由改为 `/Profile/About/Developer/Source/:sourceId/Entry?entryId=...`；`AppRoutes.developerEntryPath` 通过 `Uri.encodeQueryComponent` 将 `entryId` 放入查询参数，不再拼入路径段。
  - `Entry` 路由从 `state.uri.queryParameters['entryId'] ?? ''` 读取条目 ID，避免 `%2F` 路径段在不同平台/深链还原时拆分失败。
  - 关闭状态下路由守卫仍将 Developer 路径重定向到 About。
- `lib/features/developer/sources/storage_sources.dart`、`business_sources.dart`
  - `_safeBoxKey`/`_safeCacheKey` 将 `/`、`:` 纳入替换字符集合；含路径分隔符或超长缓存键使用稳定逻辑 ID，条目 ID 可直接安全用于路由/查询参数。
- `lib/core/services/secure_storage_service.dart`
  - `inspectReadOnly` 仅调用 Keychain `containsKey` 与 Prefs `containsKey` 检查存在性，不读取凭据原文、不迁移 macOS fallback、不写入/删除；`contentStatus` 为 `unknown`（存在但内容未检查）或 `absent`（不存在）；`configured` 仅在显式读取确认内容非空后为 `true`。
  - `readReadOnly` 仅在用户主动单项查看时读取原文；不写回、不迁移。
  - `SecureStorageInspection.toMetadata()` 输出 `exists`、`contentStatus`、`sources`、`configured`，不携带原文。
- `lib/features/developer/services/developer_credentials.dart`
  - 普通凭据 `inspect` 使用 `containsKey` 检查安全存储与 Prefs 键，存在时 `exists: true`、`contentStatus: 'unknown'`、`configured: false`，不存在时 `contentStatus: 'absent'`；Partial failure 记录 `readFailed` 与可用来源。
  - `session_cookie` 根据 `USER_DATA` 中 cookie 的缺失/空字符串/非空分别报告 `absent`/`empty`/`valid`。
  - `readValue` 通过 `readReadOnly` 按需读取，仅当非空才返回；空串返回 `null`，与 `configured`/`contentStatus` 语义一致。
- 路由风险回归测试：`test/widget/developer_mode_test.dart` 的 `should_route_to_entries_whose_ids_contain_path_separators` 使用含 `/`、`?`、`:` 的合成缓存条目 ID 触发窄屏点击跳转，断言 `AppRouter.router.state.uri` 的 `entryId` 查询参数等于原 ID、`path` 不含原条目 ID（也不含 `Program`/`Bus` 片段），详情页正常展示并返回。

**回归测试**

- `test/widget/developer_mode_test.dart`
  - `should_route_to_entries_whose_ids_contain_path_separators`
- `test/unit/developer_review_regression_test.dart`
  - `should_report_unknown_content_for_present_empty_values_without_reading`（空串 Keychain/fallback 存在状态；检查阶段仅 `containsKey`，无 `read`；按需读取返回 `null`；不回退迁移）
  - `should_report_session_cookie_absent_empty_and_valid_accurately`
  - `should_capture_partial_keychain_failure_without_migration`
- `test/unit/developer_sources_regression_test.dart` 中 request cache/program 条目安全键用例同时覆盖 `/`、`?`、`:` 键。

---

## 2. 可选建议 OPT-1 至 OPT-3 处理

### OPT-1：搜索缓存与分页

- `lib/features/developer/services/developer_search_service.dart`
  - 使用静态 `Expando<_SnapshotSearchCache>` 按快照对象身份缓存每条目的名称/键/脱敏值小写搜索文本与按条目身份缓存；不再每次输入重复遍历和 `jsonEncode`，不持有快照之外引用。
- `lib/ui/pages/developer_page/developer_overview_page.dart`
  - 概览搜索结果按 `_searchPageSize = 20` 分页展示，提供 `developer_search_showing_count` 与 `developer_search_load_more_button`；查询/分区变化时重置分页。
- `lib/ui/pages/developer_page/developer_source_page.dart`
  - 来源页搜索统一通过 `developerSearchServiceProvider`，复用同一服务与缓存；修复相关未使用导入。
- 测试：
  - `test/unit/developer_review_regression_test.dart`：`should_return_stable_hits_for_repeated_searches_on_same_snapshot`、`should_cache_per_entry_searchable_json_per_snapshot`
  - `test/widget/developer_mode_test.dart`：`should_paginate_overview_search_hits_and_reset_on_query`、`should_reuse_search_service_provider_across_pages`

### OPT-2：inactive 撤销、双栏独立滚动与刷新防重入

- 生命周期监听补齐 `AppLifecycleState.inactive`：`developer_entry_detail.dart`、`developer_overview_page.dart`、`developer_source_page.dart`（并检查 `developer_entry_page.dart`）。
- 宽屏双栏 `McTwoPane` 两侧各自使用独立 `SingleChildScrollView`（键 `developer_source_list_scroll`、`developer_detail_scroll`），不再共用一个外层滚动视图；测试断言两处 `ScrollableState` 身份不同。
- 来源页描述卡刷新按钮在 `state.isCollecting` 时禁用；controller `refresh()` 在 `isCollecting` 时直接返回；测试同时验证按钮禁用与直接调用重入被忽略。
- 测试：
  - `test/widget/developer_mode_test.dart`：`should_select_entry_in_secondary_pane_on_wide_layout`（增强独立滚动断言）、`should_disable_source_refresh_while_collecting_and_ignore_reentry`、`should_revoke_reveals_when_app_becomes_inactive_only`
  - `test/unit/developer_review_regression_test.dart`：`should_clear_export_path_vault_and_ignore_reentrant_refresh_when_discarded`（覆盖 reentrant refresh 计数）。

### OPT-3：不推测 updatedAt

- `lib/features/developer/sources/overview_sources.dart`：`runtime_summary` 不再设置 `updatedAt: DateTime.now()`，值中也不包含 `updatedAt` 键；无独立业务更新时间时返回 `null`。
- 测试：`test/unit/developer_sources_regression_test.dart` 的 `should_not_guess_updated_at_for_runtime_summary`。
- 说明：OPT-3 中“诊断说明文案中英文混排纳入 ARB”为建议性后续优化，本轮未新增 l10n 键/未改动现有说明文案；平台说明文案现状在 `implementation-report.md` §3 如实保留。

### OPT-4：F5 与 `coverage/`

- F5 真机/目标平台验证仍未完成，未勾选；未宣称真实 Keychain/Keystore、HomeWidget、通知插件、沙盒目录、剪贴板/分享面板与真机 UI 已验证（见 `implementation-report.md` §3）。
- 未跟踪的 `coverage/` 目录保留未清理（遵守不清理无关文件约束），提交前由用户/复审方决定处理；本轮未重跑覆盖率，因此 `implementation-report.md` 中覆盖率数据标注为第一轮历史记录。

---

## 3. 审核报告第 4 节：9 项既有测试失败的最小修复

> 修复原则：仅更新因基线产品行为变化而过期的测试定位/期望，保留或加强亮暗、响应布局、配色与交互断言；未跳过、未删除、未弱化测试，未回退产品行为。

| # | 测试文件与用例 | 根因（审核报告 §4） | 本轮最小修复 | 保留/加强断言 |
| --- | --- | --- | --- | --- |
| 1-2 | `test/unit/mcp_token_store_test.dart`：`saving an empty token clears the stored value`、`clear removes the stored token` | macOS 测试宿主上未初始化 PrefsService，`SecureStorageService` fallback 抛 `Bad state` | `setUp` 中 mock `SharedPreferences`、`PrefsService.init()` 并清空；保留清空/保存断言。因初始化 Prefs 后 macOS 平台异常会真实走 fallback，将原 `platform failures surface as false and null` 适配为 `platform failures use the macOS preferences fallback`，断言 `save` 成功、`read` 返回新值且 fallback Pref 键写入正确值 | 保留原有空 token/清除行为断言；新增/保留平台失败回退与 Pref 持久化断言，无跳过/弱化 |
| 3-4 | `test/widget/macos_sidebar_test.dart`：`MacosSidebar should highlight only the selected item in light mode`、`MacosSidebar should use the dark selection and label colors` | `McSidebar` 内部改用唯一的滑动高亮层 Container/ShapeDecoration，旧定位取到普通项 Container 导致空断言 | 新增 `_selectionOverlayFinder`/`_selectionDecoration`/`_selectionTop` 定位唯一滑动高亮层与 `Transform` 偏移；断言选中层亮/暗颜色、滑动偏移；未选中项 Container `decoration` 为 `null`；保留图标/标签亮暗颜色断言 | 亮/暗选中高亮、未选中透明、选中位置、图标与文字颜色全部保留并加强 |
| 5 | `test/widget/profile_page_test.dart`：`should_use_settings_styles_and_align_credits_when_signed_in` | 基线 `1e7a09a` 桌面宽度不再渲染 `PageAppBar`，账号卡片可点击登出，分隔线/字号/配色随组件样式变化 | 按当前桌面行为更新期望：无 `PageAppBar`、7 条 Divider、分组标题字号 13、账号卡片 `onTap` 非空、项目图标使用 `CourseColorManager.generateSoftColor`；保留学分卡片对齐/字号/布局断言；新增窄屏 `390×844` 用例 `should_show_mobile_page_app_bar_on_narrow_layout` 验证 `PageAppBar`、标题 22px 与账号卡片可点击 | 桌面响应布局、分隔线、字号、soft 配色、卡片对齐与可点击交互均覆盖；新增窄屏断言，未削弱 |
| 6 | `test/widget/mobile_navigation_accessibility_test.dart`：`should_render_frosted_glass_surface_with_top_border` | 基线 `7b7d0f8` 后 `bottom_navigation.dart` 显式 `showTopBorder: false`，测试仍断言 `true` | 核对基线行为后更新为 `should_render_frosted_glass_surface_without_top_border`，断言 `showTopBorder: false`；保留 `FrostedGlassBar`、`BackdropFilter`、`showBottomBorder: false` 断言 | 组件结构、毛玻璃与边框配置断言完整保留 |
| 7 | `test/widget/schedule_personalization_test.dart`：`should render personalization sections and preview` | 默认主题由 `Macchiato` 切换为 `Lumaris` | 期望更新为 `find.text('Lumaris'), findsNWidgets(2)`，保持浅色/深色两处默认主题名称的精确数量断言 | 分段标题、预览与默认主题数量断言保留 |
| 8-9 | `test/widget/course_detail_sheet_test.dart`：`should show the auto pool color on the swatch`、`should use the dark pool when isDark is true` | 默认主题变更后仍用旧 Macchiato 色池计算期望色 | 改用当前真实解析逻辑 `ScheduleColorResolver.colorForCourse(course, scheduleDefaultLight/DarkColorPool, const {}, themeId: ScheduleColorThemeCatalog.defaultThemeId)` 计算亮/暗期望色，保留 swatch 颜色与图标断言 | 亮/暗自动配色与色块断言保留并跟随真实默认主题 |

### PaymentStore 偶发 dispose 时序问题

- 既有问题证据：第一轮完整测试曾出现 `test/unit/education_state_manager_test.dart` 的 `PaymentStore.toggleTileShow should switch local state` 偶发失败（`+1056 -10`）；根因是 `PaymentStore.loadData()` 的异步 `await` 在 `ProviderContainer` 销毁后继续读取 `ref`/写入 `state`。
- 最小修复真实原因：`lib/state/payment_store.dart`
  - 增加 `_disposed` 标志，在 `build()` 注册 `ref.onDispose(() => _disposed = true)`；
  - `loadData()` 入口与每个 `await` 后、`state =` 写入前以及 `finally` 中检查 `_disposed`，销毁后不再访问 `ref` 或修改状态；
  - `toggleTileShow` 在异步 `reload()` 前检查 `_disposed`，防止销毁后读取 Provider。
- 回归测试：`test/unit/education_state_manager_test.dart` 新增 `PaymentStore should ignore async load results after dispose`：挂起 `tileVisibilityReaderProvider` 的 `Completer`，在 `container.dispose()` 后完成 Future 并推进微任务，验证无异常；原有 `PaymentStore.toggleTileShow should switch local state` 等测试保持通过。

---

## 4. 验证记录（准确结果）

### 4.1 生成与静态检查

| 命令 | 结果 | 日志 |
| --- | --- | --- |
| `flutter gen-l10n` | 退出码 0（基于既有 `l10n.yaml`；无新增/缺失键） | `/tmp/developer_mode_gen_l10n_phase2.log` |
| `flutter analyze` | `No issues found!`（ran in 6.3s） | `/tmp/developer_mode_analyze_phase2.log` |

### 4.2 定向测试

命令：

```bash
flutter test test/unit/developer_mode_core_test.dart \
  test/unit/developer_sources_test.dart \
  test/unit/developer_review_regression_test.dart \
  test/unit/developer_sources_regression_test.dart \
  test/widget/developer_mode_test.dart
```

结果：**`+138: All tests passed!`**（50 + 32 + 18 + 10 + 28 = 138，0 失败、0 跳过）。日志：`/tmp/developer_mode_targeted_phase2.log`。

其中新增专项回归测试共 35 项：

- `test/unit/developer_review_regression_test.dart`：18 项（MF-1/MF-3/MF-4/MF-6/MF-8/OPT-1）
- `test/unit/developer_sources_regression_test.dart`：10 项（MF-1/MF-2/MF-7/OPT-3）
- `test/widget/developer_mode_test.dart` 新增 7 项（OPT-1/OPT-2/MF-5/MF-6/MF-8 路由），并增强既有宽屏/揭示/路由断言。

### 4.3 审核报告 §4 适配的既有测试

命令：

```bash
flutter test test/unit/mcp_token_store_test.dart \
  test/widget/macos_sidebar_test.dart \
  test/widget/profile_page_test.dart \
  test/widget/mobile_navigation_accessibility_test.dart \
  test/widget/schedule_personalization_test.dart \
  test/widget/course_detail_sheet_test.dart \
  test/unit/education_state_manager_test.dart
```

结果：**`+41: All tests passed!`**。日志：`/tmp/developer_mode_baseline_phase2.log`。

### 4.4 完整测试套件

命令：`flutter test`

结果：**`+1103: All tests passed!`**（0 失败、0 跳过）。日志：`/tmp/developer_mode_full_test_phase2.log`。

说明：第一轮报告中的 9 项既有失败与 PaymentStore 偶发时序问题在本轮已按上述最小修复处理，本轮完整套件全部通过；第一轮历史结果与覆盖率数据保留在 `implementation-report.md` 作为历史记录，不冒充本轮覆盖率。

---

## 5. 文件范围与约束核对

### 5.1 本轮修改/新增文件

- 开发者模块（`lib/features/developer/`，均为本任务新增文件，本轮按复审修复更新）：
  - `models/developer_models.dart`
  - `services/developer_collector.dart`、`developer_credentials.dart`、`developer_diagnostics_controller.dart`、`developer_redactor.dart`、`developer_search_service.dart`、`developer_state_observer.dart`
  - `sources/storage_sources.dart`、`business_sources.dart`、`system_sources.dart`、`log_sources.dart`、`overview_sources.dart`、`session_sources.dart`、`runtime_sources.dart`、`developer_sources.dart`、`developer_source_utils.dart`
  - 其他第一阶段已新增的开发者服务/模型文件保持不变或在修复中同步更新
- UI 与状态：
  - `lib/ui/pages/developer_page/developer_entry_detail.dart`
  - `lib/ui/pages/developer_page/developer_entry_page.dart`
  - `lib/ui/pages/developer_page/developer_overview_page.dart`
  - `lib/ui/pages/developer_page/developer_source_page.dart`
  - `lib/state/developer_mode_store.dart`（既有新增文件）
  - `lib/state/payment_store.dart`（仅 dispose 后异步保护）
- 集成与基础设施：
  - `lib/core/services/secure_storage_service.dart`
  - `lib/features/education/services/edu_http_client_manager.dart`
  - `lib/features/education/services/auth_session_guard.dart`
  - `lib/features/education/services/login_mode_service.dart`
  - `lib/routes/router.dart`
  - `lib/main.dart`、`lib/state/user_store.dart`、`lib/state/prefs_keys.dart`、`lib/ui/pages/setting_page/setting_page.dart`、`lib/ui/pages/setting_page/version_setting.dart`
- 测试：
  - 新增：`test/unit/developer_review_regression_test.dart`、`test/unit/developer_sources_regression_test.dart`
  - 更新/增强：`test/unit/developer_mode_core_test.dart`、`test/unit/developer_sources_test.dart`、`test/widget/developer_mode_test.dart`
  - 最小适配：`test/unit/mcp_token_store_test.dart`、`test/unit/education_state_manager_test.dart`、`test/widget/macos_sidebar_test.dart`、`test/widget/profile_page_test.dart`、`test/widget/mobile_navigation_accessibility_test.dart`、`test/widget/schedule_personalization_test.dart`、`test/widget/course_detail_sheet_test.dart`
- 文档：
  - 新增：`changes/developer-mode/fix-report.md`（本文件）
  - 更新：`changes/developer-mode/implementation-report.md`、`changes/developer-mode/task.md`
  - 未修改：`changes/developer-mode/review-report.md`（agy 维护）、`changes/developer-mode/data-source-coverage.md`（覆盖清单仍为 35/35，本轮无来源增删）、`changes/developer-mode/workflow.md`
- 多语言：本轮无新增文案；`flutter gen-l10n` 重新确认 8 个 ARB 与生成文件一致（`lib/l10n/` 属第一阶段变更范围）。

### 5.2 约束核对

- 未执行 `git add`、`git commit`、`git push`、`git config`；HEAD 仍为 `eea97272a7caf87dec60d9a83be4f71b90361ec5`。
- 未清理无关文件；`coverage/` 保留未跟踪原状；未读取真实用户凭据或日志。
- 任务前既有改动保护：`lib/ui/components/tiles/editable_tile_wrapper.dart`、`lib/ui/pages/home_page/tiles_widget.dart` 未修改；`git diff -- ... | cmp - /tmp/developer-mode-preexisting.patch` 结果一致（`cmp` 退出码 0）。
- `changes/developer-mode/review-report.md` 未修改（`git diff --name-only` 为空，仍为 agy 侧未跟踪文件）。
- 本报告仅作为修复与验证记录，等待 agy 复审；所有 MF/OPT 项仍以 agy 复审结论为最终关闭依据。

---

## 6. R2-OPT 最终小修复与定向验证（第三轮）

> 依据 `review-report.md` §6.5 明确列出的两项非阻塞建议做最小修复；未扩大范围，未改动 `review-report.md`。

### 6.1 R2-OPT-1：`mcp_token_store_test.dart` 跨平台断言分支

- 文件：`test/unit/mcp_token_store_test.dart`
- 修改：
  - 新增 `import 'dart:io';`。
  - 平台失败用例更名为 `platform failures follow the host macOS fallback policy`，按真实 `Platform.isMacOS` 分支：
    - macOS：保留原断言强度，断言 `save('new-token')` 返回 `true`、`read()` 返回 `new-token`、Prefs 回退键 `secure_storage_fallback.mcp_token` 的值为 `new-token`。
    - 非 macOS：断言 `save('new-token')` 返回 `false`、`read()` 返回 `null`，并断言平台存储未写入 token、Prefs 回退键不存在且读取为 `null`。
- 当前 macOS 宿主执行 macOS 分支，原断言全部保留；Linux/Windows 宿主将验证非 macOS 失败语义。

### 6.2 R2-OPT-2：宽屏双栏剩余高度非负下界保护与极端小高度回归

- 文件：`lib/ui/pages/developer_page/developer_source_page.dart`
- 修改：宽屏双栏 `SizedBox` 高度由 `constraints.maxHeight - McSpacing.md` 改为 `(constraints.maxHeight - McSpacing.md).clamp(0.0, double.infinity)`，当可用高度小于 `McSpacing.md`（16px）时下界钳制为 0，避免负高度约束。
- 回归测试：`test/widget/developer_mode_test.dart` 新增 `should_clamp_wide_layout_height_on_extremely_small_height`，在 `1400×60` 极端矮宽窗口中打开 `DeveloperSourcePage(sourceId: 'storage.prefs')`，断言 `McTwoPane` 存在、`tester.takeException()` 为 `null`，且 `McTwoPane` 高度为 `0`。

### 6.3 定向验证结果

- 格式化：`dart format test/unit/mcp_token_store_test.dart lib/ui/pages/developer_page/developer_source_page.dart test/widget/developer_mode_test.dart` → `Formatted 3 files (0 changed)`。
- 定向测试：`flutter test test/unit/mcp_token_store_test.dart test/widget/developer_mode_test.dart` → **`+33: All tests passed!`**（退出码 0；日志 `/tmp/developer_mode_r2opt_targeted.log`）。
- 静态分析：`flutter analyze` → **`No issues found! (ran in 6.9s)`**（退出码 0；日志 `/tmp/developer_mode_r2opt_analyze.log`）。
- 按任务要求，整体最终 `flutter test` 未在本轮运行，由审核方在最终审核后统一执行。

### 6.4 约束核对

- 仅修改：`test/unit/mcp_token_store_test.dart`、`lib/ui/pages/developer_page/developer_source_page.dart`、`test/widget/developer_mode_test.dart`、`changes/developer-mode/fix-report.md`。
- `changes/developer-mode/review-report.md` 未修改（agy 维护，§6 结论已记录其通过并关闭 MF-1 至 MF-8）。
- 两个任务前无关文件保持原状，`/tmp/developer-mode-preexisting.patch` 对比一致。
- 未 commit、未 push，未清理无关文件；等待 agy 对 R2-OPT-1、R2-OPT-2 两处修复最终确认。
