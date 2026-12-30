# D · 项目 Skills 盘点和处理记录

盘点日期：2026-12-30 · 基线提交：`2dd5d316` · 下次人工复查：**2027-03-31**

范围仅限仓库内 `.agents/skills/`、`skills-lock.json`、`.claude/skills`、`.gemini/skills` 和 `tool/governance/skills-local.json`；未修改个人全局 Skills。

## 盘点结果

- 共享目录原有 31 个技能（上游锁文件 27 个 + 本地未登记 4 个）。
- `.claude/skills -> ../.agents/skills`、`.gemini/skills -> ../.agents/skills` 两个入口符号链接存在且解析到同一目录；`CLAUDE.md` 和 `GEMINI.md` 均只导入 `AGENTS.md`。
- `skills-lock.json` 的 27 条记录全部存在对应目录。按“相对路径 + 文件内容”计算目录哈希（与锁文件原有值一致：单文件技能为 `SKILL.md` 内容，含 `RECIPES.md` 等附加文件时按相对路径排序拼接）后，27 条全部匹配，无内容漂移。
- 缺失锁文件登记：`find-skills`（1.9.4）、`flutter-development`、`release-notes`、`skill-creator`（1.9.4）。它们是本地维护或内置副本，来源无法从仓库确认，没有伪造上游 `source`；已单独登记到 `tool/governance/skills-local.json`（含哈希、保留依据、责任人、复查日期）。
- 相对引用：所有 `SKILL.md` 的 Markdown 相对链接（`RECIPES.md`、`API.md`、`CATALOG.md`、`AUDIT.md`、`PLAN-TEMPLATE.md`、`PICKER.md`、`STANDARDS.md`）均可解析；`release-notes/scripts/collect_commits.sh` 存在。
- 上游来源分布（移除前）：`emilkowalski/skills` 17 个，`flutter/skills` 10 个。

## 职责相近技能对比

用同一任务“为页面加一个动效并判断是否该保留”比较职责相近的技能，按内容而不是名称区分：

| 任务 | 技能 | 实际职责 | 结论 |
| --- | --- | --- | --- |
| 从零写动效 | `animate` | Web 动效构建，含 CSS/Motion 选型 | 保留；与 `animate-expo` 分属不同技术栈，不是重复 |
| 从零写动效 | `animate-expo` | React Native/Expo 动效构建 | 保留；项目是 Flutter，但动效决策与手势原则可作参考，API 示例不直接套用 |
| 审查页面是否该动 | `review-animations` | 对变更中的动效逐条审查并默认挑错 | 保留；与构建类技能职责不同 |
| 找出没做好的动效 | `improve-animations` | 审计代码库并输出实施计划 | 保留；与 `review-animations`（变更审查）和 `find-animation-opportunities`（找机会）输出不同 |
| 找出可加动效的位置 | `find-animation-opportunities` | 只读搜索候选并给具体参数 | 保留 |
| 删除多余动效 | `remove-animations` | 识别并删除不该存在的动效 | 保留 |
| 多元素协同 | `choreograph` | 编排多个元素的时间、顺序和重叠 | 保留 |
| 动效性能 | `animation-performance` | 帧预算、合成属性、主线程诊断 | 保留 |
| 动效术语 | `animation-vocabulary` | 把模糊描述映射为术语 | 保留 |
| 清洁度 | `emil-design-eng` / `apple-design` | 设计哲学与 Apple 手势/材质原则（示例多为 Web） | 保留为设计参考；实现以 `AGENTS.md` 和 `luamris_ui` 为准 |
| 极端数据破界面 | `break-ui` | 用最坏数据测试界面稳健性 | 保留 |
| 多方案视觉探索 | `prototype` | 产出多个变体并挑选（示例为 HTML） | 保留为设计探索参考；实际页面验收仍以 Flutter 预览和真机为准 |
| iOS 原生 | `write-swift` | Swift 6 并发、值类型与 SwiftUI | 保留；iOS 原生小组件和平台代码需要 |
| Flutter 通用 | `flutter-development` | Flutter 入门与通用示例 | 保留，但开头已声明光序使用 Riverpod/GoRouter/luamris_ui；Provider/BLoC 和 Material 示例仅参考 |
| Flutter 架构 | `flutter-apply-architecture-best-practices` | UI/Logic/Data 分层 | 保留；与 `AGENTS.md` 项目架构一致，项目细则以 `AGENTS.md` 为准 |
| Flutter 测试 | `flutter-add-widget-test` | WidgetTester 组件测试 | 保留，但仅用于行为/布局风险；不替代页面实看，也不违反“不为颜色、间距、组件树新增断言” |
| Flutter 预览 | `flutter-add-widget-preview` | `@Preview` 组件预览 | 保留；与 `docs/development.md` 的预览流程一致 |
| Flutter 布局 | `flutter-build-responsive-layout` | 响应式布局工具 | 保留；与项目平板/桌面自适应目标一致 |
| Flutter 布局错误 | `flutter-fix-layout-issues` | 溢出/无界约束排查 | 保留；排查手段参考，修复后补最小布局测试 |
| Flutter 路由 | `flutter-setup-declarative-routing` | 新建项目接入 `go_router` | 保留为参考；项目路由已配置，修改以 `lib/routes/router.dart` 和 `AGENTS.md` 为准 |
| Flutter 本地化 | `flutter-setup-localization` | 新项目初始化 l10n | 保留为参考；项目已配置 `l10n.yaml`，文案流程以 `AGENTS.md` 和现有导入为准 |

## 逐项处理决定

### 保留（25 个 = 上游锁文件 21 + 本地登记 4）

| 技能 | 来源 | 决定 | 依据 |
| --- | --- | --- | --- |
| `animate` | `emilkowalski/skills` | 保留 | 动效构建方法可迁移到 Flutter 交互；与审查/性能技能职责不同 |
| `animate-expo` | `emilkowalski/skills` | 保留 | 手势和动效决策可参考；不改项目 Flutter 实现 |
| `animation-performance` | `emilkowalski/skills` | 保留 | 帧预算和卡顿诊断原则可迁移 |
| `animation-vocabulary` | `emilkowalski/skills` | 保留 | 术语查询，与实现/审查不重叠 |
| `apple-design` | `emilkowalski/skills` | 保留 | iOS 风格与手势原则参考；不照搬 Web API |
| `break-ui` | `emilkowalski/skills` | 保留 | 极端数据验收清单适用所有客户端 |
| `choreograph` | `emilkowalski/skills` | 保留 | 多元素动效编排，与单组件构建不同 |
| `emil-design-eng` | `emilkowalski/skills` | 保留 | 通用设计工程原则参考 |
| `find-animation-opportunities` | `emilkowalski/skills` | 保留 | 只读找动效机会，和审查/移除不重复 |
| `flutter-add-widget-preview` | `flutter/skills` | 保留 | 与项目 `@Preview` 流程直接对应 |
| `flutter-add-widget-test` | `flutter/skills` | 保留 | 行为/布局回归测试规范；受 `AGENTS.md` 页面验收规则约束 |
| `flutter-apply-architecture-best-practices` | `flutter/skills` | 保留 | 与项目分层一致；项目细则以 `AGENTS.md` 为准 |
| `flutter-build-responsive-layout` | `flutter/skills` | 保留 | 手机/平板/桌面自适应有用 |
| `flutter-fix-layout-issues` | `flutter/skills` | 保留 | 布局异常排查参考 |
| `flutter-setup-declarative-routing` | `flutter/skills` | 保留 | 仅作 `go_router` 参考，不重新初始化项目 |
| `flutter-setup-localization` | `flutter/skills` | 保留 | 仅作 l10n 参考，以 `l10n.yaml` 和 `AGENTS.md` 为准 |
| `improve-animations` | `emilkowalski/skills` | 保留 | 代码库审计并产出计划，和 diff 审查产出不同 |
| `prototype` | `emilkowalski/skills` | 保留 | 多方案视觉探索参考；实际页面仍用 Flutter 预览验收 |
| `remove-animations` | `emilkowalski/skills` | 保留 | 删除多余动效的判断清单 |
| `review-animations` | `emilkowalski/skills` | 保留 | 动效变更审查，和构建/审计区分 |
| `write-swift` | `emilkowalski/skills` | 保留 | 覆盖 iOS 原生 Swift 代码 |
| `find-skills` | 本地登记（Cherry Studio 内置副本，1.9.4） | 保留 | 技能发现入口；来源不写入上游锁文件，下次复查确认 |
| `flutter-development` | 本地登记 | 保留 | 有光序开头说明；通用示例仅参考，不覆盖项目规范 |
| `release-notes` | 本地登记（项目专用） | 保留 | 与 `CHANGELOG.md` 和 `release.yml` 的 tag 说明格式绑定；脚本随技能维护 |
| `skill-creator` | 本地登记（Anthropic 1.9.4 本地修改版） | 保留 | 技能创建和评估仍需要；开头已声明本项目统一用 `.agents/skills/` |

### 移除（6 个，已同步删除目录并更新 `skills-lock.json`）

| 技能 | 原来源 / 哈希 | 移除依据 | 引用核对与恢复方式 |
| --- | --- | --- | --- |
| `ask-sonner` | `emilkowalski/skills` / `8bd257b845985f4b35b603b510a126604176521094af79c4b7347ffeb8a8f7ab` | React 的 Sonner toast 库说明，项目为 Flutter 且用 `McFeedback` 等组件，无法直接使用 | 仓库内无引用；`git checkout 2dd5d316 -- .agents/skills/ask-sonner skills-lock.json` 可恢复，或从上游 `skills/ask-sonner/SKILL.md` 重新获取 |
| `mobile-native` | `emilkowalski/skills` / `f221cea36642168df6d3d6d7f236237cbf1ae669138ff7df07775674223d49ad` | Web/PWA 的 viewport、CSS、浏览器 chrome 修补，和原生 Flutter 无关 | 无引用；`git checkout 2dd5d316 -- .agents/skills/mobile-native skills-lock.json` 恢复 |
| `pick-ui-library` | `emilkowalski/skills` / `5d2a77bf0ecafbda85aa95fb49999b6d77945d9066ec83d970b62e5b388cd686` | 面向 JS/React 的第三方库清单，与 `luamris_ui`/Flutter 选型冲突 | 无引用；`git checkout 2dd5d316 -- .agents/skills/pick-ui-library skills-lock.json` 恢复 |
| `flutter-use-http-package` | `flutter/skills` / `17efcf4da9933afaf9c1d41940bd6b92f1ae73dcae4bf6c59cfe24f7e487ee9f` | 要求用 `package:http` 发请求，和 `AGENTS.md` 的 Dio/`BaseHttpClient` 边界相反，且 `http` 不是直接依赖 | 无引用；`git checkout 2dd5d316 -- .agents/skills/flutter-use-http-package skills-lock.json` 恢复 |
| `flutter-implement-json-serialization` | `flutter/skills` / `0eed26f25308d78c6a9036ec936db93342f064d64f2cbac5e0e8648ba6b9db3f` | 教手写 `fromJson`/`toJson`，和 `AGENTS.md` 的 `json_serializable`/`freezed` + `build_runner` 流程冲突 | 无引用；`git checkout 2dd5d316 -- .agents/skills/flutter-implement-json-serialization skills-lock.json` 恢复 |
| `flutter-add-integration-test` | `flutter/skills` / `9ead37fef54371fed6ad07a9ba3de7a908135a0867b05baf74c28b7095343999` | 教 Flutter Driver/`integration_test`，项目已选 Patrol（`patrol_test/`、`docs/patrol-test-plan.md`） | 无引用；`git checkout 2dd5d316 -- .agents/skills/flutter-add-integration-test skills-lock.json` 恢复 |

移除后技能总数为 25（上游锁文件 21 条、本地登记 4 条，均与内容哈希一致）。共删除 7 个文件（`ask-sonner` 含 `API.md`）和 `skills-lock.json` 中对应 6 条记录；恢复时连同 `skills-lock.json` 从基线提交取回即可，原始来源与哈希保留在上表作为可恢复版本记录。

## 自动核对与复查

- 新增 `tool/governance/skills_check.dart` 和 `test/tool/skills_check_test.dart`：核对锁文件/本地清单哈希、入口符号链接、`SKILL.md` frontmatter、相对引用和复查日期；异常或过期时返回非零。
- 本地清单统一登记下次复查日期 `2027-03-31`（每季度人工复查一次）；到期后检查器显式报“复查已到期”，不会静默通过。
- 以后新增或升级技能时同步运行 `dart tool/governance/skills_check.dart`，修改本地技能后更新 `skills-local.json` 或 `skills-lock.json` 中的 `computedHash`；删除上游技能时同步更新锁文件并在此类记录中保留原哈希和恢复方式。
