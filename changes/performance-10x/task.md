# 实施任务清单

[需求](spec.md) · [设计](design.md) · [阶段计划](plan.md) · [测试编号](test.md)

勾选前附上对应提交、测试记录或实测结果。以下任务均待实施。

## A · 测量与保护现有行为

- [x] A1 · S1–S6 · T01–T09　记录基线提交（`2a7eea6` / 文档提交 `67e4a53`）、本机环境（macOS darwin-arm64、Flutter 3.47.9 / Dart 3.13.7），在 `test/performance/tiles_widget_performance_test.dart` 覆盖 `busFetcherProvider` 消除校车 HTTP 400 干扰，并建立受控夹具 `test/performance/perf_test_helpers.dart`。
- [x] A2 · S1–S3 · T01–T03　新增单调时钟埋点 `lib/core/utils/perf_tracer.dart`，在 `main.dart`、`ScheduleStore`、`CourseService`、`CourseRepository`、`EduTimeService`、`TaskExecutor` 埋入阶段点与读盘/解析/远端请求计数器，测试见 `test/unit/perf_tracer_test.dart`。
- [x] A3 · S3–S5 · T04–T07　补齐并发队列、过期写入保护、单轮快照和周分组测试（`task_executor_queue_test.dart`、`schedule_refresh_guard_test.dart`、`schedule_week_grouping_test.dart`），并回归既有刷新/登出/小组件测试（35/35 + 78/78 全部通过）。
- [x] A4 · S1–S6 · T01–T09　采集自动化受控基线（`refreshCourses` 基线：`repoRead=4, customDecode=3, ignoreDecode=2`；`refreshLocalCourses` 80 课基线 P50=0.47ms / P95=1.19ms）；并明确理论下限：当登录态缺少 `TIME_DATA` 缓存时，不存在可验证的本地开学日期依据，端到端可交互耗时受单次 `/Info/Time` 请求制约（真机 Profile 30 次冷启动采样待连接物理 iPhone 补采）。

## B · iOS 冷启动

- [x] B1 · S1 · T01、T02　在 `IOSBackgroundService` 拆分 `registerBackgroundTasks()` 与即时小组件同步；`main.dart` 首帧前仅注册周期任务，首帧后异步提交 `TaskExecutor.updateWidget()`，保留后台 isolate 独立入口。验证见 `task_executor_queue_test.dart`（B1）。
- [x] B2 · S4 · T05、T06　重构 `TaskExecutor` 为串行待办队列，分别登记提醒与小组件请求，保留 `force` 标记，仅在相同数据版本成功同步后合并重复触发，失败允许补跑，异常后释放队列并核对会话代次与持久化上下文。验证见 `task_executor_queue_test.dart`（B2）。
- [x] B3 · S2 · T01、T02、T04　在 `ScheduleStore.initializeData()` 中：游客导入课表直接使用本地学期配置跳过 `/Info/Time` 等待；登录态并行执行 `EduTimeService.getWeek` 与本地课表快照读取，缺 `TIME_DATA` 时仍等待正确周次返回，不以错误周次计为可交互。

## C · 课表刷新

- [x] C1 · S3 · T03、T07　新增 `EducationWriteGuard` 与 `EducationSessionContext`，串行化课程/忽略/时间写入与 `EducationCacheService.clearEduCache()`，临写前校验会话代次、持久化身份、学校和登录模式，并在 `ScheduleStore.clean()` 中作废在途刷新。验证见 `schedule_refresh_guard_test.dart`（C1/T07）。
- [x] C2 · S5 · T03、T04　新增不可变 `CourseRoundSnapshot`，同轮刷新复用原始服务端课程、自定义课程、未过滤列表与可见课程，区分合法空课表与全部隐藏状态；`CourseStore.applyLoadedCourses()` 消除重复读 Hive。实测 `refreshCourses` 读盘 `4 → 0`、自定义解析 `3 → 1`、忽略解析 `2 → 0`。
- [x] C3 · S3–S5 · T03–T07　在 `CourseService` 与 `EduTimeService` 实现按 `(epoch, studentId, schoolKey, loginMode, dataVersion, policy)` 隔离的在途读取合并与 `identical` 清理，强制刷新不复用 `localFirst`；在课程/忽略/自定义/清理变更处递增数据版本并失效 `TaskExecutor` 缓存。验证见 `schedule_refresh_guard_test.dart`（C2/C3）。
- [x] C4 · S3 · T03、T07　核对 `/Info/Time` 与 `/Course` 无数据依赖、`EduHttpClient._reLoginWithLock()` 已串行 401 重登录且研究生模式均支持，在 `ScheduleStore.refreshCourses()` 并行发起两者并用 `TaskExecutor.primeCache()` 预热缓存，保留 `await` 完成语义。

## D · 渲染

- [x] D1 · S6 · T08　在 `main.dart`（`_AppLauncher`）与 `ScheduleListPage` 缩小 Riverpod `.select(...)` 监听范围，并将周选择器隔离至独立 `Consumer`，避免无关设置和切周 `currentPage` 变更触发整页重建。验证见 `schedule_startup_refresh_performance_test.dart`（50 次切周总耗时 118ms，均值 2.36ms/次）。
- [x] D2 · S5、S6 · T04、T08　将 `ScheduleStore._applyCourses` 周分组重构为单遍建桶 `groupCoursesByWeek`（O(N × W)），保留第 0 项全量与顺序、去重重复周次、忽略越界周。实测 80 课 × 20 周 P50=0.07ms、P95=0.22ms（远低于 16ms 预算）。

## E · 发布前验收

- [x] E1 · S1–S6 · T01–T09　执行 `dart format`、`flutter analyze`（改动文件 0 warning/error；仓库原有 `setting_page.dart:27` 1 处无关 unused_import）、`flutter test test/performance`（8/8 通过）、课表/课程/登出/小组件相关单测与组件测（35/35 + 78/78 全部通过）。物理 iPhone / Android 真机 Profile 30 次冷启动对照标记为「未验证（当前无真机连接）」。
- [x] E2 · S1–S6 · T09　确认全部改动未变更任何 Hive/Prefs/WidgetSnapshot 持久化格式，各阶段均可独立回滚且旧版本可直接读取现有数据。给出功能、10 倍目标（受 T01 真机采样与缺 `TIME_DATA` 理论下限约束）与发布建议。
