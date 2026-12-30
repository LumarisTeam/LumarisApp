# 光序 - 代码规范指南

## AI 协作与治理

本文件是各编码助手共用的项目规范。`CLAUDE.md` 和 `GEMINI.md` 只负责导入本文件。项目技能统一维护在 `.agents/skills/`，`.claude/skills` 和 `.gemini/skills` 是相对符号链接。工具专属设置保留在各自目录。依赖版本、生成配置和 CI 步骤以仓库中的配置为准。

按 Lauren Tan（[@poteto 的信任倒金字塔](https://poteto.fyi/en/prompts/the-inverse-pyramid-of-trusting-agents/)）分配治理精力。以下是光序的具体做法，顺序表示投入优先级。

1. **先改代码设计。** 遇到反复出现的错误，先找共同原因，用类型、共享组件或服务边界消除出错路径。例如，仅允许最新请求更新页面时，复用 `lib/core/utils/stale_request_guard.dart`，避免各页面各自维护请求序号。
2. **让机器验证。** 修复缺陷时尽量先用失败测试复现，再验证修复。旧请求晚返回的测试可参考 [课表刷新测试](test/unit/schedule_refresh_guard_test.dart)。能由分析器、测试或 CI 判断的规则，优先写成检查，不通过跳过测试或放宽断言来消除失败。
3. **精简文字规则。** 只记录工具无法判断的取舍、原因和例外。共同规则在此维护，其他指南引用。重复收到同类纠正时，先检查前两层能否解决。
4. **集中人工评审。** 明确指出需要人判断的行为变化。涉及账号切换、密钥、支付、数据迁移或发布时，说明影响范围、失败后果和恢复方式。日志、测试样例和交付说明使用脱敏数据。

### 验证与交付

- 改动 Dart 代码后，格式化本次修改的文件，运行相关测试和 `flutter analyze`。改动共享逻辑或跨模块行为时运行 `flutter test`。仅改文档时检查引用和 `git diff --check`。
- 交付时说明行为变化、实际执行的检查及结果，注明未验证项。不要把本地目标写成已通过的 CI 检查。

## 项目架构

光序是面向西安建筑科技大学学生的跨平台 Flutter 应用。Flutter 版本见 `.fvmrc`，Dart 和依赖约束见 `pubspec.yaml`。环境、构建和发布详见[开发指南](docs/development.md)和[发布指南](docs/release.md)。

- 状态管理使用 Riverpod。参考 `lib/state/course_store.dart`，用 `ref.watch` 订阅状态，用 `ref.read(...notifier)` 调用操作。共享状态定义见 `lib/state/app_states.dart`。
- 路由使用 `lib/routes/router.dart` 中的 GoRouter 和 `appRouterProvider`。平台判断和桌面字体使用 `PlatformUtils`。保留移动端底栏、平板和桌面端侧栏的自适应导航。
- 页面通过状态层或业务接口获取数据。仓库位于 `lib/core/repositories/`，服务位于 `lib/core/services/` 或各功能模块。复用基于 Dio 的 `BaseHttpClient`、重试策略和请求缓存。
- 偏好设置使用 `PrefsService` 和 `lib/state/prefs_keys.dart`，结构化数据使用 `HiveManager`，凭据使用 `SecureStorageService`。通过 `AppLogger` 记录脱敏日志，避免直接打印异常或请求内容。
- 修改需生成代码的模型或状态后，运行 `dart run build_runner build --delete-conflicting-outputs` 并检查生成文件差异。界面文案使用 `context.l10n`。

## 组件规范

- 使用 `luamris_ui`。主标签页使用 `McPageHeader`，其他页面使用 `McPageScaffold` 和紧凑的 `McAppBar`。自带滚动视图时使用 `McPageScaffold.builder`，页内标签使用 `McTabBar`。
- 模态底部弹窗使用 `showMcBottomSheet`，由组件处理键盘避让，避免重复添加 `viewInsets`。菜单和选择器使用 `showMcActionSheet`，取消时处理 null。自定义行可通过 `showCupertinoModalPopup` 展示 `McActionSheet`。
- 标题与列表卡片组合使用 `McSection`，行使用 `McListTile`，不重复设置圆角、内边距或字号。自定义行水平留白 16，文字用 `McSeparatorAnchor` 对齐分隔线。标题操作使用 `McSectionAction`，说明使用 footer，菜单行使用 `McMenuTile`。非列表标题用 `McSectionHeader`，长列表用 `McSliverSection`。页面水平边距 16，标题额外缩进 16，组间距 24。
- 优先复用 `McButton`、`McSwitch`、`McSlider`、`McCheckbox`、`McSearchField`、`McSegmentedControl`、`McGlass` 和 `McGlassActionGroup`。内容卡片使用不透明的 `McCard`，自绘时使用 `McGlassTheme.cardRadiusOf(context)`。
- 涉及玻璃效果时查看 iOS 26+ 的 Liquid Glass 和关闭后的回退效果。含 WebView 或原生地图的页面使用 `McPlatformViewScope.wrap(page)`，避免着色器采样原生视图。

## 常用命令

### 构建和测试
- `flutter test` - 运行所有测试
- `flutter test test/unit/course_model_test.dart` - 运行单个测试文件
- `flutter test --coverage` - 生成覆盖率报告
- `scripts/check_coverage.sh` - 在临时目录运行测试并生成独立报告，校验通过后更新 `coverage/lcov.info`；本地默认严格执行 80% 行覆盖率，`--report-only` 只校验并报告差距。测试失败、报告缺失或损坏都会失败，不依赖 lcov 或 bc。PR CI 运行一次带覆盖率的测试并复用同一报告校验、提示与 80% 的差距，暂不强制阈值
- `flutter analyze` - 运行静态分析
- `dart format .` - 格式化代码
- `dart tool/governance/governance_scan.dart --base HEAD` - 运行日志直出、UI 网络调用、底部弹窗和可见文案治理扫描；规则、例外与升级方式见 `tool/governance/README.md`
- `dart tool/governance/skills_check.dart` - 核对 `.agents/skills/`、`skills-lock.json` 与本地技能登记

## 代码规范

### 导入和格式化
- 使用 flutter_lints 包进行静态分析
- 使用 `dart format .` 格式化代码
- 按顺序组织导入：dart -> flutter -> 第三方 -> 本地
- 本地文件使用相对导入

### 命名和类型
- 类名使用 PascalCase（CourseModel、UserService）
- 变量和方法名使用 camelCase（courseName、getUserData）
- 使用强类型 - 明确声明变量类型
- 优先使用 final 声明不可变变量

### 错误处理
- 异步操作使用 try-catch 块
- 使用空感知操作符（?.、??）处理空值
- 记录错误时提供适当上下文
- 仅在空值符合业务语义时返回默认值，避免把鉴权失败或请求失败显示成空数据

### 测试规范
- 在 test/unit/ 中为模型和业务逻辑编写单元测试
- UI 改动以 AI 或人工查看实际渲染的页面为主。纯视觉调整默认不新增组件测试，不为凑覆盖率断言组件树、颜色或间距。
- 查看页面时按风险选择窄屏、大字体、长文案或键盘弹出等场景，检查内容是否越界、意外裁切、重叠或遮挡关键操作。交付时说明实际查看的场景，未查看时明确标注。
- 需要自动化防止布局问题复发时，在 `test/widget/` 复现触发条件，验证可见范围或滚动可达性。业务规则优先在 `test/unit/` 验证。
- 使用描述性测试名称，遵循"should_ when_"模式
- 目标测试覆盖率80%+

### 多语言支持
使用 l10n 包进行多语言支持
- 按 `l10n.yaml` 修改 `lib/l10n/app_zh.arb` 和相应语言资源
- 使用 `flutter gen-l10n` 命令生成本地化代码
