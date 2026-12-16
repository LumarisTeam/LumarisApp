# 开发者模式数据源覆盖清单

本清单逐项记录开发者模式已接入的 35 个数据源的实现位置、读取方式、敏感级别、只读与副作用约束、覆盖状态以及验证证据。所有测试仅使用合成数据；平台插件能力（真实 Keychain/Keystore、HomeWidget、通知插件、路径提供器、剪贴板等）在测试中以方法通道/注入加载器/临时目录替代，真机行为见文末“平台未验证项”。

## 覆盖总览

| 分区 | 数据源数 | ID 列表 |
| --- | --- | --- |
| 概览 (overview) | 1 | `overview.app_info` |
| 业务域 (business) | 20 | `business.user_profile`、`business.courses`、`business.courses_legacy`、`business.ignore_courses`、`business.custom_courses`、`business.guest_courses`、`business.warehouse_import`、`business.semester`、`business.time_info`、`business.schedule_time`、`business.scores`、`business.scores_legacy`、`business.exams`、`business.info`、`business.program`、`business.bus`、`business.electricity`、`business.payment`、`business.map`、`business.electricity_prefs` |
| 运行时 (runtime) | 3 | `runtime.stores`、`runtime.static_caches`、`runtime.warehouse_repo` |
| 存储 (storage) | 3 | `storage.prefs`、`storage.hive_boxes`、`storage.request_cache` |
| 会话与凭据 (session) | 2 | `session.auth`、`session.credentials` |
| 系统 (system) | 5 | `system.notifications`、`system.widget`、`system.school_config`、`system.warehouse_files`、`system.files` |
| 日志 (logs) | 1 | `logs.error_log` |
| 合计 | 35 | 全部注册在 `buildDefaultDeveloperSources()`，无重复 ID |

全局只读约束：

- 采集器 (`DeveloperCollector`) 按需逐源采集，单源异常只影响该源；不调用任何业务仓库/服务的初始化、刷新、迁移、写入、网络请求或 `openBox`。
- 快照只保留统一脱敏结果；凭据值仅保存在内存揭示库，按需只读读取并绑定会话/条目标识，退出页面、切后台、会话失效、关闭开发者模式时清理。
- 导出文件、搜索索引、普通快照仅包含脱敏值与凭据元数据；凭据原文不进入普通快照、搜索、导出。

## 逐源清单

| # | 数据源 ID | 分区 | 实际位置/键/缓存 | 读取 API | 敏感级别 | 只读与副作用说明 | 平台限制/不可用原因 | 覆盖状态与测试证据 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `overview.app_info` | overview | 本地包信息与 `Platform.operatingSystem`；另汇总当前会话/偏好摘要 | `loadDeveloperAppInfo()`（`PackageInfo.fromPlatform`/`Platform`）+ `PrefsService` 读取 | public | 仅读取包信息与偏好摘要，不写入 | package_info 各平台可用；测试环境可注入加载器；平台通道失败退化为 `failed` 且记录错误类型 | 已覆盖：`developer_sources_test.dart` overview group（成功摘要、loader 异常隔离、error 字段失败）；`developer_mode_core_test.dart` 包信息成功/失败；组件页概览展示 |
| 2 | `business.user_profile` | business | `SharedPreferences/${PrefsKeys.USER_DATA}` | `PrefsService.instance.getString(USER_DATA)` | personal | 仅解码 `studentId`/`cookie`；快照学号脱敏且可揭示，Cookie 始终隐藏不揭示 | 无 | 已覆盖：business group 成功读取与统一脱敏不含 Cookie/学号；storage.prefs 中 USER_DATA 脱敏与 `revealablePaths` |
| 3 | `business.courses` | business | `Hive/courses` | `Hive.isBoxOpen` + `Hive.box(courses)` | personal | 仅在 box 已打开时读取；不 `openBox`、不初始化仓库、不迁移；`CourseModel` 转 JSON | box 未打开时 `notLoaded` 并说明原因 | 已覆盖：box 未打开 `notLoaded`、已打开读取 object/array、空 box `empty`、不触发仓库初始化；storage.hive_boxes 不打开 box |
| 4 | `business.courses_legacy` | business | `SharedPreferences/${PrefsKeys.COURSE_DATA}` | `PrefsService.instance.get(COURSE_DATA)` | personal | 旧版课程缓存只读，不触发向 Hive 迁移 | 无 | 已覆盖：business group 成功、非法 JSON `Parse failed: FormatException` 隔离 |
| 5 | `business.ignore_courses` | business | `SharedPreferences/${PrefsKeys.IGNORE_DATA}` | `PrefsService.instance.getString(IGNORE_DATA)` | public | 只读忽略课程名单，不写入 | 无 | 已覆盖：成功读取；类型不匹配（非 Map）失败隔离 |
| 6 | `business.custom_courses` | business | `SharedPreferences/${PrefsKeys.CUSTOM_COURSE_DATA}` | `PrefsService.instance.getString(CUSTOM_COURSE_DATA)` | personal | 只读自定义课程，不写入课程仓库 | 无 | 已覆盖：成功读取；空字符串 `empty` 边界 |
| 7 | `business.guest_courses` | business | `SharedPreferences/${PrefsKeys.GUEST_COURSE_DATA}` | `PrefsService.instance.getString(GUEST_COURSE_DATA)` | personal | 只读游客/导入课表，不触发作息表安装 | 无 | 已覆盖：成功读取；缺失时 `notFound` |
| 8 | `business.warehouse_import` | business | `SharedPreferences/${PrefsKeys.WAREHOUSE_IMPORT_DATA}` | `PrefsService.instance.getString(WAREHOUSE_IMPORT_DATA)` | public | 只解码导入元数据，不重新装载作息/课程 | 无 | 已覆盖：成功读取；overview 摘要中 `hasSavedTimetable` 判定 |
| 9 | `business.semester` | business | `SharedPreferences/${PrefsKeys.SEMESTER_DATA}` | `PrefsService.instance.getString(SEMESTER_DATA)` | public | 只读学期列表 | 无 | 已覆盖：成功读取 |
| 10 | `business.time_info` | business | `SharedPreferences/${PrefsKeys.TIME_DATA}` | `PrefsService.instance.getString(TIME_DATA)` | public | 只读学期起止时间；优先 `TimeInfo.fromJson`，失败回退原 Map；不更新小组件/通知 | 无 | 已覆盖：成功读取；原 Map 回退路径属解析容错 |
| 11 | `business.schedule_time` | business | `SharedPreferences/${PrefsKeys.SCHEDULE_TIME_DATA}` | `PrefsService.instance.getString(SCHEDULE_TIME_DATA)` | public | 只读作息时间缓存，不安装 `TimeService` 表 | 无 | 已覆盖：成功读取 |
| 12 | `business.scores` | business | `Hive/scores` | `Hive.isBoxOpen` + `Hive.box(scores)` | personal | 仅在 box 已打开时读取；不 `openBox`、不迁移旧 prefs 成绩 | box 未打开时 `notLoaded` | 已覆盖：未打开 `notLoaded`、已打开 `ScoreList`/Map 转 JSON、数组类型识别 |
| 13 | `business.scores_legacy` | business | `SharedPreferences/${PrefsKeys.ALL_SCORE_DATA}` | `PrefsService.instance.get(ALL_SCORE_DATA)` | personal | 旧版成绩缓存只读，不触发迁移 | 无 | 已覆盖：成功读取 |
| 14 | `business.exams` | business | `SharedPreferences/${PrefsKeys.EXAM_DATA}`，更新时间取自 `EXAM_TIME` | `PrefsService.instance.getString(EXAM_DATA)` + `rawPref(EXAM_TIME)` | personal | 只读考试安排，不触发刷新；`EXAM_TIME` 按微秒转时间 | 无 | 已覆盖：成功读取且 `updatedAt` 精确等于微秒时间戳 |
| 15 | `business.info` | business | `SharedPreferences/${PrefsKeys.INFO_DATA}`，更新时间取自 `INFO_DATA_TIME` | `PrefsService.instance.getString(INFO_DATA)` + `rawPref(INFO_DATA_TIME)` | public | 只读学分/学习进度缓存；按毫秒转时间 | 无 | 已覆盖：成功读取且 `updatedAt` 精确等于毫秒时间戳 |
| 16 | `business.program` | business | `Hive/${request_cache}` 中以 `/Program` 为路径前缀的条目 | `Hive.isBoxOpen` + `Hive.box(request_cache)`；解析 `requestUrl`/`expiryTime`/`data` | public | 仅读已打开请求缓存；不初始化缓存、不刷新网络、不迁移旧 prefs；`data` 字符串尝试 JSON 解码，损坏数据单条隔离 | box 未打开 `notLoaded`；无匹配 `empty` | 已覆盖：正常/旧键前缀条目解析、URL token 与内容脱敏、损坏条目隔离、无匹配 `empty` |
| 17 | `business.bus` | business | `Hive/${request_cache}` `/Bus` 前缀 | 同上，`BusModel` 解析 | public | 只读已打开请求缓存，不刷新校车时刻表 | box 未打开 `notLoaded` | 已覆盖：正常缓存解析与脱敏、无匹配 `empty` |
| 18 | `business.electricity` | business | `Hive/${request_cache}` `/Electricity` 前缀 | 同上，解码 JSON 字符串数据 | public | 只读已打开请求缓存，不查询电费服务 | box 未打开 `notLoaded` | 已覆盖：JSON 字符串 data 解码为对象、无匹配 `empty` |
| 19 | `business.payment` | business | `Hive/${request_cache}` `/Payment` 前缀 | 同上，`PaymentModel` 解析 | public | 只读已打开请求缓存，不查询校园卡/二维码接口 | box 未打开 `notLoaded` | 已覆盖：记录/余额解析与脱敏、无匹配 `empty` |
| 20 | `business.map` | business | `Hive/${request_cache}` `/Map` 前缀 | 同上，`CampusPOI` 解析 | public | 只读已打开请求缓存，不刷新校园地图 | box 未打开 `notLoaded` | 已覆盖：POI 数组解析、无匹配 `empty` |
| 21 | `business.electricity_prefs` | business | `SharedPreferences/${ELECTRICITY_URL}`、`${ELECTRICITY_SUBSCRIPTION_EMAIL}` | `PrefsService` 只读 | personal | 只读电费来源配置，不查询；订阅邮箱快照中脱敏、URL 查询参数脱敏 | 无 | 已覆盖：成功读取两项、缺失时两项均 `notFound`、快照脱敏 URL token 与邮箱 |
| 22 | `runtime.stores` | runtime | Riverpod `ProviderObserver` 被动记录的 Store 值 | `DeveloperProviderObservation.snapshotObservedStores()` | personal | 只读取观察器记录值，不 `ref.read`/刷新 Provider，不触发网络或仓库加载；未观察到任何 Store 时 `notLoaded` | 仅能展示应用运行中已实际被访问过的 Provider 状态；未使用/未挂载时保持不可用，符合只读约束 | 已覆盖：空观察 `notLoaded`、注入 store 观察值序列化与脱敏、不读取 Provider；`developer_mode_core_test.dart` 覆盖 14 个已登记 Store 显式序列化及 observer 回调转发 |
| 23 | `runtime.static_caches` | runtime | 进程内静态缓存摘要：`TimeService`、`TaskExecutor.diagnosticCacheSummary`、Session/Write guards、登录模式、学校客户端、Widget/请求缓存初始化标志 | 静态 getter 摘要 | public | 只读取内存摘要与标志位，不调用初始化/刷新方法；测试验证 `WidgetService.isInitialized` 仍为 false | 依赖当前进程内已有状态 | 已覆盖：摘要字段断言（TimeService 表、TaskExecutor dataVersion/pendingReminder、guards epoch/loginMode/schoolCode/widget/requestCache 初始化标志）与无副作用验证 |
| 24 | `runtime.warehouse_repo` | runtime | `WarehouseRepoService.instance.registry` | 只读 registry 概要（adapterCount/schoolCount/visibleSchoolCount） | public | 不调用 `load`/`refresh`、不下载资源；registry 未加载时 `notLoaded` | 仅在仓库索引已在当前进程加载时可用；真实打包/下载仓库索引未在测试中加载 | 已覆盖：未加载 `notLoaded` 状态与无副作用（无加载调用）；已加载路径与真实资源未做真机验证 |
| 25 | `storage.prefs` | storage | 全部 SharedPreferences 键 | `PrefsService.instance.getKeys()` + `get(key)` | personal | 只读；凭据键与 `secure_storage_fallback.` 前缀仅显示凭据占位符；未知键显示 `[hidden]`；已知/动态键按白名单展示；不写入/迁移 | 依赖 `PrefsService.isInitialized`；未初始化时 `notLoaded` | 已覆盖：凭据/回退前缀/未知键/动态键/已知键脱敏与类型，USER_DATA 可揭示学号但不泄漏 Cookie，空 Prefs `empty`，排序输出 |
| 26 | `storage.hive_boxes` | storage | `courses`/`scores`/`request_cache` 元数据 | `Hive.isBoxOpen` + `box.keys`（绝不 `openBox`） | public | 仅报告已打开 box 的存在、条目数与前 50 个安全键名；不打开 box、不读值、不迁移 | 未打开 box 标记 `notLoaded`；全部未打开时源状态 `notLoaded` | 已覆盖：不打开任何 box、已打开 box 元数据、敏感/长键安全化、失败状态组合 |
| 27 | `storage.request_cache` | storage | `Hive/${request_cache}` 全量条目 | `Hive.isBoxOpen` + `Hive.box(request_cache)` | personal | 仅读已打开缓存；只取 `requestUrl`/`expiryTime`/`data`；不初始化、不清理过期条目、不迁移；非 Map 单条失败隔离；不安全键名映射为 `request_cache_legacy_` 前缀 | box 未打开 `notLoaded` | 已覆盖：合法条目字段裁剪、损坏条目隔离、缺失字段、非法键名安全化、未打开 `notLoaded`；导出/搜索不含原文由核心/组件测试覆盖 |
| 28 | `session.auth` | session | `AuthSessionGuard` / `LoginModeService` / `Prefs USER_DATA` 会话上下文 | `DeveloperCollectionContext.capture()` + epoch/school/loginMode | personal | 只读当前会话上下文与登录模式，不刷新 Token、不请求网络；学号脱敏且可揭示；无学号时不输出字段 | 无 | 已覆盖：有/无学号上下文、研究生登录模式、学号脱敏与可揭示路径 |
| 29 | `session.credentials` | session | Keychain / macOS 回退前缀 / 旧 Prefs / USER_DATA Cookie；6 个凭据条目 | `DeveloperCredentialReader.inspect()` + `SecureStorageService.inspectReadOnly()` | credential | 默认只输出 `configured/sources/readFailed` 元数据，不读值；不写入、不迁移 macOS 回退项；单项查看才按需只读读取，可揭示值只在内存揭示库；不对普通快照/搜索/导出暴露 | 无安全存储实现的平台/测试环境返回 `readFailed` 而非崩溃；真实 Keychain/Keystore 行为见平台未验证项 | 已覆盖：凭据元数据无原文、异常/读取失败隔离、Cookie 仅从 USER_DATA 读取、6 项凭据注册表；核心测试覆盖 inspectReadOnly 仅调用 `read` 不写入/迁移、Keychain/macOS fallback/shared_preferences 来源与失败；组件测试覆盖按需查看与揭示撤销 |
| 30 | `system.notifications` | system | 提醒相关 Prefs 键 + `flutter_local_notifications` 待触发请求 | `PrefsService` 读取；仅 `NotificationService.isInit` 时调用 `pendingNotificationRequests()` | public | 只读提醒配置；绝不调用 `initialize`/`ensureInitialized`/调度方法；未初始化时待触发项标 `notLoaded` 并保持 `isInit == false` | 通知插件仅移动端可用；未初始化时 `notLoaded`；真实插件待触发列表未在测试中读取 | 已覆盖：全部提醒 Prefs 读取、未初始化 `notLoaded` 且不改变 `isInit`、全部缺失 `notFound`、已初始化时异常/成功隔离；真实插件调用属平台未验证项 |
| 31 | `system.widget` | system | HomeWidget App Group / shared preferences 的 `WidgetService.knownWidgetKeys` | `HomeWidget.getWidgetData<String>`（iOS 传 App Group），测试可注入 loader | personal | 只读小组件数据键；不调用 `WidgetService.initialize`/更新/清理，不写 App Group | 仅 iOS/Android；其他平台（含 macOS/测试宿主）返回 `unsupported`；真实 App Group 键读取未验证 | 已覆盖：注入 loader 的 present/notFound/empty/失败分支；非 iOS/Android 平台 `unsupported` 与空条目；已知键列表长度断言 |
| 32 | `system.school_config` | system | `SCHOOL_ID`/`SCHOOL_DATA` Prefs + `EduHttpClientManager` 当前学校 + `SchoolConfigCache.read()` 解析周起始日 | `PrefsService` + `SchoolConfigCache.read()` + `currentSchoolOrNull` | public | 只读学校配置与缓存，不刷新学校目录、不修改客户端配置 | 需 Prefs 初始化才能读取缓存；无缓存时使用默认周起始日 | 已覆盖：完整配置读取（学校 ID、缓存 JSON、激活学校、周起始日），清空后 `notFound`/`notLoaded`/默认值，客户端状态未被修改 |
| 33 | `system.warehouse_files` | system | 应用支持目录 `/warehouse/index/school_index.pb` 与 `/warehouse/repo` | `File.stat` + `Directory.list(recursive)` 只读 | public | 只读本地仓库缓存文件元数据（存在性/大小/文件数/总字节），不下载、不解压、不创建目录、不读取文件内容 | iOS 使用应用内打包资源，此处展示本地缓存路径存在性；测试使用合成临时目录，未验证真实应用沙盒/打包资源 | 已覆盖：索引与仓库文件计数/字节数、不泄漏文件内容、目录缺失 `notFound`、解析器异常 `failed` |
| 34 | `system.files` | system | 应用 documents/support/temp 目录 + 3 个自定义背景图片 Prefs 路径 | `path_provider` 注入解析器 + `Directory.list/stat` 只读 | personal | 仅统计直接文件数量/大小/修改时间及背景文件元数据，不读取内容、不创建目录、不清理文件 | 测试使用注入的临时目录，未验证真实 path_provider 沙盒路径与真实背景文件 | 已覆盖：三目录统计与总字节、背景存在/缺失、内容不进入结果、目录缺失/解析异常单条隔离；核心测试覆盖真实 `ErrorLogger.previewLogs` 文件尾部预览 |
| 35 | `logs.error_log` | logs | `Application documents/app_errors.log` 尾部预览 | `ErrorLogger.previewLogs(maxBytes: 32768)`（测试可注入 loader） | personal | 仅读取日志尾部有上限字节；不初始化日志文件、不清空、不写入；日志文本统一脱敏后再展示/导出 | 日志文件仅包含 release 模式下已落盘的历史错误；测试用合成文件/注入预览，未读取真实用户日志 | 已覆盖：预览字段、maxBytes 上限传递、日志中密码/Bearer token/邮箱脱敏与路径用户名脱敏、缺失 `notFound`、loader 异常 `failed`；核心测试覆盖 `ErrorLogger.previewLogs` 实际文件尾读：缺失文件不创建、超限时仅取尾部字节且原文件不变、非法 UTF-8 容错解码 |

## 跨数据源能力与验证证据

| 能力 | 实现位置 | 验证测试 |
| --- | --- | --- |
| 全源注册、唯一 ID、7 个分区全覆盖、描述符字段非空 | `lib/features/developer/sources/developer_sources.dart` | `test/unit/developer_sources_test.dart` `source registry` group |
| 单源失败隔离、状态收敛、采集上下文绑定 | `lib/features/developer/services/developer_collector.dart` | `test/unit/developer_mode_core_test.dart`、`test/unit/developer_sources_test.dart` |
| 统一脱敏（个人/凭据/路径/URL token/未知字段隐藏）与默认快照去敏 | `lib/features/developer/services/developer_redactor.dart`、`developer_serializer.dart` | `test/unit/developer_mode_core_test.dart`、`test/unit/developer_sources_test.dart`（各源快照 JSON 不含合成敏感值） |
| 凭据元数据默认隐藏、仅单项按需只读读取、揭示撤销（退出页面/切后台/会话变化/关闭模式） | `developer_credentials.dart`、`developer_vault.dart`、`lib/ui/pages/developer_page/developer_entry_detail.dart` | `test/unit/developer_mode_core_test.dart`、`test/widget/developer_mode_test.dart` |
| 搜索/复制/导出仅含脱敏数据，导出落在受管临时目录并清理 | `developer_search.dart`、`developer_export.dart`、`developer_diagnostics_controller.dart`、`lib/main.dart` | `test/unit/developer_mode_core_test.dart`、`test/widget/developer_mode_test.dart` |
| 会话/身份变化使快照与揭示失效、旧序号结果丢弃 | `developer_diagnostics_controller.dart`、`AuthSessionGuard`、`DeveloperModeStore`、`lib/routes/router.dart` | `test/unit/developer_mode_core_test.dart`、`test/widget/developer_mode_test.dart` |
| 只读保护：不自动加载 Provider/仓库、不迁移旧缓存、不写入/初始化存储 | `developer_state_observer.dart`、各 sources、`secure_storage_service.dart`、`error_logger.dart` 等 | `test/unit/developer_mode_core_test.dart`、`test/unit/developer_sources_test.dart`（断言 `isBoxOpen`、`isInitialized`、`isInit`、方法通道仅 `read` 调用等） |
| 入口、设置开关、路由守卫、概览/详情/搜索/导出 UI、语义与主题/文本缩放/宽屏 | `lib/ui/pages/developer_page/**`、`setting_page`、`router.dart` | `test/widget/developer_mode_test.dart`（20 项组件测试，含 390x844、900x1400 尺寸与语义断言） |

## 平台未验证项

以下项目已通过注入/模拟/合成数据覆盖逻辑分支，但未在真实设备或真实平台插件上验证，审核时不应视为真机已验证：

1. 真实 iOS Keychain / Android Keystore 及 macOS 回退存储的读写行为；测试通过 `flutter_secure_storage` 方法通道 mock 与合成 Prefs 验证“仅 read、不写入、不迁移”的调用约束。
2. iOS/Android 真实 HomeWidget App Group 与小组件数据键读取；测试使用注入 loader 覆盖成功/缺失/失败/unsupported 分支。
3. 真实 `flutter_local_notifications` 待触发通知查询；测试仅在 `isInit` 模拟标志下验证调用异常隔离与只读，不初始化真实插件。
4. 真实 `path_provider` 应用沙盒目录、应用内打包仓库索引/资源与真实后台图片文件；测试使用合成临时目录与合成文件，验证元数据统计且不读内容。
5. 真实剪贴板、系统分享/文件保存面板与平台权限交互；导出写入/重命名/清理与复制文本内容通过单元/组件测试验证，UI 面板使用 mock 平台。
6. 真机/模拟器上的实际页面布局、深浅色外观、系统字体缩放、返回手势与手动交互流程未人工执行；组件测试覆盖固定尺寸、主题与语义断言。
7. `runtime.warehouse_repo` 在真实下载/打包仓库索引已加载时的成功分支未在测试中加载真实资源，仅验证未加载状态与不触发加载；`runtime.stores` 仅覆盖已观察到的 Store 快照，未访问过的 Provider 按设计保持不自动读取。
8. 真实用户历史日志文件与历史错误记录未读取；`logs.error_log` 使用合成日志/注入预览验证尾部截断、脱敏与错误隔离。
