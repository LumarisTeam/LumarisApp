# 开发者模式实施任务清单

[技术设计](design.md) · [实施计划](plan.md) · [数据源覆盖清单](data-source-coverage.md) · [实现报告](implementation-report.md) · [复审修复报告](fix-report.md) · [独立审核报告](review-report.md)

状态：第一轮实现与自动化验证已完成；已按 agy 的 [review-report.md](review-report.md) 修复 MF-1 至 MF-8、处理 OPT-1 至 OPT-3，并按审核报告第 4 节完成 9 项既有测试失败最小适配及 `PaymentStore` 异步 dispose 保护。第二轮自动化验证通过（定向 138/138、基线适配 41/41、`flutter analyze` 无问题、完整 `flutter test` `+1103: All tests passed!`）。**当前等待 agy 独立复审，未自行标记审核关闭**；F5（真实目标平台验证）仍未完成，未验证项已在实现报告与数据源覆盖清单中明确记录。仅在有对应代码、测试或核查记录后勾选；不以规划文档已创建代表功能已完成。

## A · 数据盘点

- [x] A1 建立数据源覆盖清单，记录 ID、分区、键/Box/文件/Provider、读取接口、敏感级别、副作用和平台限制。→ `data-source-coverage.md`（35 个来源逐项登记）。
- [x] A2 核对全部业务域：用户、课程、忽略/自定义/导入课程、学期、成绩、考试、培养方案、校车、电费、饭卡。→ `business_sources.dart` 20 个业务源；`business.program/bus/electricity/payment/map` 覆盖培养方案/校车/电费/饭卡/地图。
- [x] A3 盘点 Prefs 动态键和历史键、三个 Hive Box、安全存储已知键及 macOS 回退键。→ `storage_sources.dart`、`developer_credentials.dart`、`SecureStorageService.inspectReadOnly`；`developer_sources_test.dart` 覆盖凭据键、`secure_storage_fallback.`、未知键与三个 Box。
- [x] A4 盘点已初始化 Store、静态缓存、会话代次、通知、小组件快照、学校与适配仓库配置、已知文件和已有日志。→ overview/business/runtime/storage/session/system/log 共 7 分区 35 源。
- [x] A5 确认只读路径：规避仓库迁移、Provider 自动加载、业务刷新和系统服务更新；不可读项记录原因。→ 所有源使用只读 API；未初始化/未打开/平台不支持均有明确状态与说明，见覆盖清单。

## B · 数据基础层

- [x] B1 新建诊断模型与数据源接口，区分成功、未加载、不存在、空值、读取失败、平台不支持。→ `developer_models.dart`（`DeveloperReadStatus`、数据源/结果/条目/快照模型）。
- [x] B2 实现类型序列化规则，覆盖日期、枚举、颜色、Map 键和二进制元数据，避免依赖 `toString()`。→ `developer_serializer.dart`；核心测试 `DeveloperSerializer` 组（日期/枚举/颜色/非字符串 Map 键/截断/深度）。
- [x] B3 实现来源注册、按需采集、异常隔离、不可变快照及各来源采集时间。→ `developer_sources.dart`、`developer_collector.dart`；核心与来源测试验证异常隔离、去重、快照不可变与时间。
- [x] B4 实现会话/学校/用户上下文校验、采集序号和过期结果丢弃，身份变化时清空旧快照。→ `DeveloperCollectionContext`、collector/controller、`AuthSessionGuard`；核心测试覆盖上下文变化、禁用、在途失效与乱序丢弃。
- [x] B5 实现统一脱敏服务，覆盖嵌套对象、可解析 JSON 字符串、URL/参数/请求头、日志与未知字段保守回退。→ `developer_redactor.dart`、`developer_serializer.dart`；核心测试 `DeveloperRedactor` 组及来源测试各源快照断言。
- [x] B6 为模型、脱敏、会话变化、乱序结果和单源失败编写单元测试。→ `test/unit/developer_mode_core_test.dart`（50 项）、`test/unit/developer_sources_test.dart`（32 项）、`test/unit/developer_review_regression_test.dart`（18 项）、`test/unit/developer_sources_regression_test.dart`（10 项）；覆盖项见 [fix-report.md](fix-report.md)。

## C · 入口与通用查看器

- [x] C1 新增开发者模式 Store 与本地开关键，默认关闭。→ `lib/state/developer_mode_store.dart`、`PrefsKeys.DEVELOPER_MODE`；测试覆盖默认关闭与持久化开关。
- [x] C2 在版本信息长按开启，保留点击检查更新；开启后显示设置入口与关闭操作。→ `version_setting.dart`、`setting_page.dart`；组件测试覆盖长按开启、保留单击、按开关显示入口。
- [x] C3 注册开发者路由与详情路由，增加路由/页面保护，关闭后退出，遵循现有桌面导航规则。→ `router.dart`、`developer_common.dart`；组件测试覆盖关闭时直接路由重定向、嵌套路由导航、关闭后退出与清理。
- [x] C4 实现分区概览、来源列表、类型/数量/状态/时间展示及错误与空态。→ `developer_overview_page.dart`、`developer_source_page.dart`；组件测试覆盖分区/搜索/筛选/分页、空/失败/未知来源状态。
- [x] C5 实现树形详情、展开折叠、JSON/原始值切换，保持原始视图同样脱敏。→ `developer_entry_detail.dart`；组件测试覆盖树展开、JSON/原始切换、脱敏复制与隐藏/截断/空/失败条目。
- [x] C6 实现敏感值单项临时查看；退出详情仅撤销当前界面展示，退后台（含 inactive）、身份变化、刷新丢弃与关闭模式清空内存 vault，并阻断明文进入普通快照。→ `developer_reveal_vault.dart`、详情页与 controller；核心/组件测试覆盖个人字段/凭据揭示、行内单项隐藏、切条目保留 vault、复制仍脱敏、`inactive`/暂停/销毁/epoch 变化撤销与凭据揭示清理。
- [x] C7 验证入口、路由、生命周期、手机导航和桌面分栏的组件行为。→ `test/widget/developer_mode_test.dart`（28 项；含 390×844 手机与 900×1400 宽屏双栏独立滚动、inactive 撤销、刷新防重入、含路径分隔符 entryId 查询参数路由、路由返回与生命周期）。

## D · 数据源接入

- [x] D1 接入应用概览与业务数据，分别标明内存值和持久化值来源。→ `overview_sources.dart`、`business_sources.dart`；各来源描述符带 location/readApi，测试覆盖业务域成功、缺失、解析失败与 Box 未打开。
- [x] D2 接入已初始化 Riverpod 状态和已登记缓存摘要，验证不会激活自动加载。→ `developer_state_observer.dart`、`runtime_sources.dart`；测试验证仅被动观察、`WidgetService.isInitialized` 保持 false、已知 Store 显式序列化与回调转发。
- [x] D3 枚举 Prefs 全部实际键值，隐藏未知敏感值，阻断安全存储回退键的旁路展示。→ `storage_sources.dart`；测试断言凭据键/回退前缀为 `[credential]`、未知键 `[hidden]`、动态缓存键脱敏与 USER_DATA Cookie 隐藏。
- [x] D4 接入 Hive 三个 Box 的只读记录，支持损坏条目隔离，不执行历史迁移。→ `business_sources.dart`、`storage_sources.dart`；测试验证未打开不 `openBox`、已打开记录/元数据、损坏条目隔离、旧键映射、无迁移写入。
- [x] D5 接入已知会话与凭据的存在状态、来源及按需临时读取。→ `session_sources.dart`、`developer_credentials.dart`；测试覆盖 6 项凭据元数据、读取失败隔离、Cookie Prefs 来源、按需读取不合并/不缓存原文。
- [x] D6 接入通知排期、小组件快照、学校配置、仓库元数据及已知应用文件信息。→ `system_sources.dart`；测试覆盖提醒 Prefs/未初始化通知、小组件注入与 unsupported、学校配置、仓库文件元数据、应用目录与背景文件元数据（均只读且优先状态明确）；通知/仓库/目录枚举截断时显式记录 `truncated`/`originalCount` 与限制字段。
- [x] D7 接入现有错误日志，增加读取上限、脱敏、历史范围与截断提示。→ `log_sources.dart`、`ErrorLogger.previewLogs`；测试覆盖 32768 字节上限传递、`truncated`/`originalSize`/`readBytes`/`sizeBytes` 透传至快照与导出、日志与路径脱敏、缺失/失败。
- [x] D8 逐项核销覆盖清单；对缺失、未初始化或平台不支持的来源提供明确状态。→ `data-source-coverage.md` 35/35 逐项核对；来源测试断言注册表、分区全集与描述符字段非空，并覆盖 `notFound`/`notLoaded`/`empty`/`failed`/`unsupported`。

## E · 搜索、复制、导出与性能

- [x] E1 实现对已采集快照的名称、键和脱敏值搜索，以及分区/来源过滤。→ `developer_search_service.dart` 与概览/来源页；核心与组件测试覆盖脱敏值搜索、密钥不命中、分区/来源过滤。
- [x] E2 实现字段与条目的脱敏复制，验证复制路径不会绕过统一规则。→ 详情页复制与 `DeveloperRedactor`；组件测试覆盖复制字段/凭据条目保持掩码、揭示后复制仍脱敏。
- [x] E3 实现带 schemaVersion、应用信息、时间、来源状态与截断说明的 JSON 导出，排除凭据原文及模式开关键。→ `developer_export_service.dart`；核心测试覆盖 schemaVersion/应用信息/时间/来源状态/截断、排除 `DEVELOPER_MODE` 与凭据原文；组件测试验证导出文件不含合成敏感值。
- [x] E4 导出前复核上下文，失败时清理半成品，关闭模式或下次启动清理受管理临时文件。→ 导出服务、controller、`main.dart`；核心测试覆盖禁用/上下文变化拒绝、目录缺失跳过清理、受管目录清理；组件测试覆盖关闭模式清文件。
- [x] E5 实现分页、按需展开和大文本延迟格式化；使用大数据夹具验证交互，并明确显示截断。→ 来源页分页、概览搜索结果分页、详情页按需展开与延迟 JSON、搜索缓存与 provider 复用；组件测试覆盖概览/来源分页、搜索缓存复用、`large_entry` 延迟格式化、截断/折叠展示；核心测试覆盖集合/Map 截断与深度限制。
- [x] E6 为搜索、复制、导出、未知字段、超长日志和损坏数据编写回归测试。→ 核心测试搜索/导出/未知字段/超长文本与错误截断；来源测试损坏 JSON/缓存条目/日志尾部与脱敏；组件测试复制/搜索/导出/隐藏条目。

## F · 验收与交付

- [x] F1 将全部新增文案接入现有 ARB 文件，运行 `flutter gen-l10n`。→ 8 个 ARB 文件与生成的 `lib/l10n/app_localizations*.dart` 已更新；`flutter gen-l10n` 与 `flutter analyze` 通过。
- [x] F2 验证无额外业务请求、登录续期、迁移、缓存写入、通知重排或小组件更新；模式开关与主动导出除外。→ 来源/核心测试断言 Box 不打开、Prefs 不迁移、`NotificationService.isInit` 不变、`WidgetService.isInitialized` 不变、SecureStorage 仅 `read` 调用、Provider 不被激活；实现使用只读路径。
- [x] F3 回归退出登录、切换学校、连续刷新、后台恢复和关闭模式，确认旧快照及明文不可见。→ 核心测试覆盖刷新失效/上下文变化/禁用/重建后揭示清理、`EduHttpClientManager.updateSchoolConfig` 触发学校配置失效与导出清理、discarded 分支清 vault/exportPath/防重入；组件测试覆盖会话变化清空快照与导出、inactive/暂停/销毁/epoch 撤销明文、关闭模式确认清理；自动测试覆盖，未做真机手动回归。
- [x] F4 验证游客、无缓存、单源失败、大数据、明暗主题、字体放大、无障碍及桌面布局。→ 自动化测试覆盖游客课程/缺失状态、空与未加载状态、失败状态与单源隔离、大数据延迟格式化/截断、浅/深色、2.0 字体缩放、语义断言、390×844 与 900×1400 双栏独立滚动；未做真机手动回归。
- [ ] F5 在可用目标平台验证安全存储、系统快照和文件导出，记录未验证平台与不支持能力。→ 未完成：两轮均未在真实设备/目标平台验证；平台未验证项已在 `data-source-coverage.md` 与 `implementation-report.md` 如实记录（真实 Keychain/Keystore、HomeWidget、通知插件、path_provider 沙盒、剪贴板/分享面板、真机 UI）。
- [x] F6 格式化改动文件，执行相关单元/组件测试、`flutter analyze` 和 `flutter test`，记录新增逻辑覆盖率及既有问题。→ 第二轮最终结果：定向开发者测试 138/138 通过；审核报告 §4 适配的既有测试 41/41 通过；`flutter analyze` 无问题；`flutter gen-l10n` 退出码 0；完整 `flutter test` `+1103: All tests passed!`（0 失败、0 跳过）。第一轮覆盖率历史数据（开发者模块 91.75% 等）保留在 `implementation-report.md` §2.4 并明确未在本轮重跑；9 项既有失败与 `PaymentStore` 偶发 dispose 问题已按最小修复处理，详见 [fix-report.md](fix-report.md)。
- [x] F7 汇总数据源覆盖清单、脱敏规则、验证记录、限制和回退说明，按设计验收标准逐项确认。→ `data-source-coverage.md`、`implementation-report.md`、`fix-report.md` 汇总数据源、脱敏、验证、限制与回退说明；平台未验证项未宣称完成；等待 agy 独立复审，不改写发现为已审核关闭。

## G · 独立审核复审修复（第二轮）

- [x] G1 修复全部 MF-1 至 MF-8（条目名称/键/meta 脱敏、Prefs 业务 JSON 未知字段隐藏、Observer 失败摘要与无敏感原始引用、Redactor 绕过路径、详情 vault 生命周期与行内隐藏、学校上下文/导出残留/contextKey 摘要、截断元数据、entryId 查询参数路由与凭据存在/内容状态语义）。→ 逐项代码位置与 28 项单元回归测试映射见 [fix-report.md](fix-report.md) §1。
- [x] G2 处理 OPT-1 至 OPT-3（搜索缓存/概览分页/provider 复用、inactive 撤销/双栏独立滚动/刷新防重入、不推测 `runtime_summary.updatedAt`）。→ 代码与 7 项新增组件测试及单元断言见 [fix-report.md](fix-report.md) §2；OPT-4 的 F5 未完成、`coverage/` 保留未清理并如实记录。
- [x] G3 按审核报告 §4 最小修复 9 项既有失败，保留/加强亮暗、响应布局、配色与交互断言；`PaymentStore` 增加真实 dispose 后异步保护及回归测试。→ [fix-report.md](fix-report.md) §3；未跳过/删除/弱化测试，未为过期测试回退产品行为。
- [x] G4 更新 `implementation-report.md`、`task.md` 与本 `fix-report.md`，保留 `review-report.md` 未修改及两处任务前无关改动未变更；完成第二轮定向测试、适配测试、`flutter analyze`、`flutter gen-l10n` 与完整 `flutter test` 验证。→ 准确结果见 [fix-report.md](fix-report.md) §4、`implementation-report.md` §2.5；完整测试 `+1103: All tests passed!`。
- [ ] G5 agy 独立复审 MF-1 至 MF-8、OPT-1 至 OPT-4 修复并给出结论。→ 等待复审；`review-report.md` 由 agy 维护，本轮未改动，不自行标记审核关闭。
