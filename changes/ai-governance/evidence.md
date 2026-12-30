# 光序 AI 编码治理实施证据

实施日期：2026-12-30 · 工作目录：`/Users/luckyfish/Documents/Project/FlutterProjects/ios_club_app` · 分支：`master`（基线 `2dd5d316`）

本文件记录 `task.md` 每项对应的变更、命令结果和复核结论；完整规则与用法见 [tool/governance/README.md](../../tool/governance/README.md)。

## A · P0 覆盖率与 CI

### A1 回归用例先行

新增 `test/tool/coverage_check_test.dart`，用临时目录和假 `flutter` 命令隔离每次运行，覆盖：

- 测试失败且本地旧报告达标：脚本返回非零，**不读取旧报告也不覆盖 `coverage/lcov.info`**，临时报告目录被清理。
- 测试成功但没有生成报告：返回 2，提示报告无效，旧报告不变。
- 测试成功但报告损坏（非法 DA 行）：返回 2，旧报告不变。
- 正常报告：校验后更新本地报告；恰好 80% 通过；`19999/25000`（79.996%，显示为 80.00%）严格模式失败；`--report-only` 下只提示差距返回 0。
- 原脚本问题（`git show 2dd5d316:scripts/check_coverage.sh` 可对照）：`flutter test --coverage` 后未检查测试退出码，直接读取仓库根目录旧报告；缺少 `lcov` 时打印警告并 `exit 0`；依赖 `lcov` 与 `bc`。新回归用例针对这些失败路径断言正确行为，新增实现后全部通过。

### A2 独立输出、LCOV 解析与阈值分离

- `tool/coverage/lcov.dart`：纯 Dart 解析 LCOV；按源文件和行号合并重复记录，任一命中即覆盖；统一相对/绝对路径；缺少行数计算带 `1e-12` 容差，避免非 80% 阈值浮点误差多算 1 行；拒绝空报告、没有可统计行的报告、缺失 `end_of_record`、未知记录和非法 `DA`/计数记录。
- `tool/coverage/coverage_check.dart`：分开“报告校验”和“阈值判定”；用未舍入比值判定；输出命中行数、总行数、比例、阈值是否执行、差距百分点和至少还需覆盖行数；支持 `--json`、`--report-only`、`--threshold`、`--root`。退出码：`0` 正常、`1` 严格模式低于阈值、`2` 报告/参数无效。
- `scripts/check_coverage.sh`：每次用 `mktemp -d` 独立临时报告；`flutter test` 失败立即退出，不更新本地报告；只有校验通过的本次报告才会原子更新 `coverage/lcov.info`；不调用 `lcov` 或 `bc`。本地默认严格执行 80%，`--report-only` 退回只报告。

### A3 CI 与实测

- `.github/workflows/ci.yml` 把原来的 `flutter test` 改为单次 `flutter test --coverage`，下一步用 `dart tool/coverage/coverage_check.dart --report coverage/lcov.info --report-only --root .` 复用同一报告：测试失败阻断，报告缺失/损坏阻断，有效报告低于 80% 只输出差距和还需覆盖行数，不强制阈值。主分支基线已收集（基线 57.35%，17843/31111，301 个文件；本次实测 57.59%，18023/31294，302 个文件，详见下），是否升级为强制 80% 留给后续根据基线决定，未排除低覆盖文件或补视觉测试。
- `AGENTS.md` 与 `docs/development.md` 已更新脚本说明和校验命令。
- 真实仓库全量运行：见下方“最终实测”。

## B · P0 隐私与网络边界

### B1 捕获实际输出

- `test/unit/app_logger_test.dart` 用 `Logger.addOutputListener` 捕获 `AppLogger` 交给日志库的最终输出行，使用合成哨兵 `SYNTH_TOKEN_9f3a7c2e`、`SYNTH_COOKIE_4b1d8e6f`、`SYNTH_PASSWORD_a7c9`、`20269999`，覆盖 debug/info/warning/error/trace/fatal、`NetworkException`、`DioException`、带敏感值的堆栈、嵌套 Map、URL 查询串和自定义 `toString` 对象。7 个用例断言输出保留操作名、错误类型和状态码，且不出现任何哨兵值，未知对象不调用 `toString`。
- `test/unit/log_redactor_test.dart` 14 个用例覆盖键值大小写/中文标签、Cookie 头、URL 查询串和 userinfo、`headers/body/data` 多行与嵌套括号块、未闭合多行段落缩进兜底、`Token`/`Digest` 方案、带转义引号的 JSON 值、结构化嵌套、严格幂等（无 `[REDACTED]]` 叠加）、错误摘要和堆栈脱敏。
- `test/unit/error_logger_test.dart` 2 个用例捕获 `ErrorLogger.logError`/`logWarning`/`logInfo` 实际输出，验证只输出异常类型摘要、不调用异常原文 `toString()`、堆栈脱敏且保留帧信息。

### B2 统一脱敏与绕过排查

- 新增 `lib/core/utils/log_redactor.dart`，`AppLogger` 所有级别统一经过它；修复 `trace` 在 debug 下被级别过滤和 release 下被 `DevelopmentFilter` 全部过滤的问题。
- `ErrorLogger.logError` 改为只记录错误安全摘要，写文件前同样脱敏消息和堆栈，不再写入 `error.toString()` 原文；同文件 4 处 `catch` 的 `$e` 插值改为 `AppLogger.debug(..., error: e)`，避免进入 `AppLogger` 前展开异常全文。
- 排查并移除 6 处绕过统一出口的 `debugPrint`：`campus_map_page.dart`、`external_navigation_service.dart`（4 处）、`image_brightness.dart`、`image_brightness_io.dart`；均改为把操作名和错误对象交给 `AppLogger`。
- 新增 `tool/governance/log_rules.dart` 与规则配置；报告只包含规则、文件、行列、声明、指纹和建议，不包含源码片段或值。测试 `should_flag_direct_sensitive_output_and_bypass_without_echoing_values` 断言报告 JSON 和报告文件中不含合成哨兵值。

### B3 Dart 源码检查工具

- `tool/governance/network_rule.dart` 基于 `package:analyzer` 语法树和导入/类型解析，覆盖 Dio（含 `DioForNative`/`DioForBrowser` 和 `getUri`/`postUri`/`putUri`/`deleteUri`/`patchUri`/`headUri`/`requestUri`/`downloadUri`）、`package:http`、`dart:io HttpClient` 常见入口，支持 `as` 导入别名、局部变量/参数/字段类型、链式构造调用、类内辅助方法返回值和同文件返回值推断。字段与方法返回类型按声明类/mixin/extension 隔离，避免同文件多类同名字段互相覆盖。
- 仅导入包、引用异常类型、接收工厂参数（如 `user_keys_page.dart`）、服务层合法调用、已知非网络类型的同名业务方法（`get`/`fetch`/`send`/`request`）不判违规；无法解析接收者类型且参数形状像请求时只输出 `ui-network-review` 供人工复核，不混入违规计数。`tool/governance/rules.json` 中所有扫描规则当前 `blocking: false`。
- 正反样例见 `test/tool/governance_scan_test.dart` 的“UI 网络规则”与“组件与文案规则”分组。

### B4 存量、增量与阻断依据

- 存量扫描（工作区，`--now 2026-12-30`）：`log-sensitive-direct` 0、`log-bypass-exit` 0、`ui-network-direct` 0、`ui-network-review` 0、`ui-bottom-sheet-direct` 0、`ui-visible-literal` 15；耗时约 0.8 秒（全量工作区）。
- PR 增量试跑（`--base HEAD`，基线 `2dd5d316`）：耗时约 5.6 秒，6 条规则中前 5 条均为 0，`ui-visible-literal` 共 15、新增 0、存量 15、例外 0；`new=0` 证明行号变化和本次日志修改未产生噪声。
- 两条 B 规则**当前都不能阻断**：日志和 UI 网络扫描规则均为 `blocking: false`（仅报告）。依据：先报告存量、核对真实命中和误报、补正反样例后才能升级；单靠“敏感输出测试和报告有效性”直接阻断（见下）。`ui-network-review` 永远只供人工复核。后续升级条件：真实 PR 持续无新增、正反样例稳定、误报清零后把对应规则 `blocking` 改为 `true`，并在 CI 加 `--fail-on-blocking`。
- 例外验证：`exceptions.json` 必须具体到规则+文件+声明+指纹，禁止通配/整目录；`count` 控制可豁免次数（同一声明多出一次仍算新增）；例外优先于基点存量匹配且不叠加，总放行上限为 `max(基线数, exception.count)`，基线已含例外时同指纹后续新增仍算 `new` 并阻断；`reviewBy` 当天有效、次日到期令检查返回 2；未命中例外列入 `unusedExceptions`。
- 基点/异常：`--base missing-ref`、语法错误文件、缺失/非法配置均返回 2 且不输出“零问题”摘要；这些情况不会显示成功。

## C · P1 组件、多语言与重复错误

### C1 底部弹窗试运行

- `ui-bottom-sheet-direct` 存量扫描 0 命中，`exceptions.json` 当前为空；没有需要登记的原生控件例外。`showCupertinoModalPopup`（AGENTS 允许承载 `McActionSheet` 的自定义行）不属于此规则；已有封装 `showMcBottomSheet` 不重复报告。
- 正样例（直接 `showModalBottomSheet`）和反样例（`showMcBottomSheet`、作为值引用的函数、方法声明）由 `test/tool/governance_scan_test.dart` 验证。
- 本批不改任何页面布局、组件或文案；仅将 `campus_map_page.dart` 等位置的调试打印改为 `AppLogger`，不改变视觉表现。未做新增页面实看，页面视觉未验证项为“无新增页面改动”。

### C2 可见文案试运行

- `ui-visible-literal` 覆盖 `Text`/`TextSpan` 的中英文、插值和提示/按钮/语义文案参数，支持 `material_ui`、`flutter/material.dart`、`flutter/cupertino.dart`、`flutter/widgets.dart`、`cupertino_ui`、`luamris_ui` 导入；本地化资源、`AppLogger` 日志、路由的 `name`/`path`、生成文件（`.g.dart`、`.freezed.dart`、`app_localizations*.dart`）不告警，测试样例覆盖上述正反场景（含仅导入 `package:flutter/cupertino.dart` 的样例）。
- 存量 15 条（全部仅提示，不计错误）：`schedule_color_picker` 的 `label: H/S/V`（3）、`author_page` 的 `Lumaris Team` 与版权行（2）、`login_page` 的 `' 和 '`（1）、`score_page` 的 `label: GPA`（1）、`setting_page` 的备案号与 `debug: reason=...`（2）、`action_page` 的 `title: Emoji`（2）、`mcp_connection` 的 `Streamable HTTP · POST`、`MCP ${protocolVersion}`、`JSON`、`Claude Code`（4）。
- 人工复核：规则未产生“非字面量误报”（15 条都是真实可见字面量）；其中 `' 和 '` 是明确的本地化候选，`debug: reason=...` 是开发者诊断文本需人工决定保留或移除；其余多为品牌名、协议名、单字母/缩写标签，按计划只提示不阻断。后续如确认品牌名保留，在 `exceptions.json` 按具体调用登记。
- 文案修复流程仍按 `l10n.yaml` 与 `flutter gen-l10n`；本批未修改 arb 资源。

### C3 重复纠正记录

已归档到 [c3-repeated-correction.md](c3-repeated-correction.md)：日志明文直出的脱敏复现步骤、根因（统一出口未真正脱敏、6 处 `debugPrint` 绕过、旧测试只断言不抛异常）、修复位置、自动验证结果，以及删除 `AppLogger` 注释中已被 `LogRedactor` 实现和测试替代的重复说明。

## D · P2 项目 Skills

详见 [skills-audit.md](skills-audit.md)。

- 盘点 31 个目录与 `skills-lock.json`（27 条上游记录、哈希全部匹配）；发现 4 个未登记本地技能（`find-skills`、`flutter-development`、`release-notes`、`skill-creator`），登记到 `tool/governance/skills-local.json`。
- 用同一任务比较职责相近技能后，保留 25 个（21 上游 + 4 本地）；移除 6 个与技术栈或项目规范直接冲突的技能（`ask-sonner`、`mobile-native`、`pick-ui-library`、`flutter-use-http-package`、`flutter-implement-json-serialization`、`flutter-add-integration-test`），同步更新 `skills-lock.json`，逐项记录原来源、哈希、引用核对与 `git checkout 2dd5d316 -- ...` 恢复方式。
- 新增 `tool/governance/skills_check.dart` 与 9 个测试（含 CRLF frontmatter、目录链接）；当前运行结果：`25 个技能（锁文件 21，本地登记 4，下次人工复查 2027-03-31）`。

## 最终实测（2026-12-30）

命令与结果：

```text
flutter analyze
  No issues found!

flutter test test/tool test/unit/log_redactor_test.dart test/unit/app_logger_test.dart test/unit/error_logger_test.dart
  All tests passed (66)

dart tool/governance/skills_check.dart
  技能清单检查通过：25 个技能（锁文件 21，本地登记 4，下次人工复查 2027-03-31）

dart tool/governance/governance_scan.dart --base HEAD
  合计: 共 15，新增 0，存量 15，例外 0，阻断性新增 0

flutter test --coverage --coverage-path=<临时独立报告>
  1438 个通过、1 个既有失败（campus_map_back_button_test），real 133.00s，退出码 1

dart tool/coverage/coverage_check.dart --report <本次报告> --report-only --root .
  源文件 302；命中 18023；总行数 31294；行覆盖率 57.59%；仅报告模式：低于 80% 22.41 个百分点（还需覆盖 7013 行），阈值未执行，退出码 0
```

- 基线全量测试在本次改动前（`2dd5d316`）即有 1 个失败；审核修复后的全量覆盖率运行仍只有这同一个失败：`test/widget/campus_map_back_button_test.dart: should_keep_search_below_island_when_top_insets_change (variant: TargetPlatform.iOS)` 断言 `>= 59` 实际 `36.0`；该测试与本次改动无关，未修改或跳过它，按“失败和未验证项”记录。
- 因此真实仓库运行 `scripts/check_coverage.sh` 或 CI 的测试步骤会在测试失败处立即返回非零，不校验、不更新本地覆盖率报告；报告只在校验独立生成的本次 LCOV 后给出。未把本地目标写成已通过的 CI 检查。

## 第 1 轮审核修复记录（2026-12-30）

- **日志脱敏**：`LogRedactor.redactText` 改为先处理括号块、再处理段落，并对未闭合的开括号段落按缩进兜底；修复占位符 `[REDACTED]` 被再次替换导致的 `[REDACTED]]` 叠加，严格幂等；补充 `Token`/`Digest` 方案、带转义引号的 JSON 值处理；新增 4 个回归用例（现共 14 个）。
- **增量与例外叠加**：`runner.dart` 改为例外优先消费并同步扣减 `remainingBase`，总放行上限为 `max(baseCount, exceptionCount)`，移除未使用的 `appliedExceptions`；新增“基线存量 + 例外 + 同指纹新增必须阻断”回归用例。
- **UI 网络规则**：补齐 Dio `getUri`/`postUri`/`putUri`/`deleteUri`/`patchUri`/`headUri`/`requestUri`/`downloadUri` 发送与复核方法；字段与方法返回类型按声明类/mixin/extension 隔离；新增多类同名字段、类内辅助方法返回值和 `*Uri` 方法的回归用例。
- **可见文案规则**：`_flutterUiPackages` 补充 `flutter/cupertino.dart`，新增仅导入 `package:flutter/cupertino.dart` 的回归用例。
- **ErrorLogger**：同文件 4 处 `catch` 的 `$e` 插值改为 `AppLogger.debug(..., error: e)`；新增 2 个输出脱敏单测。
- **低优先级顺手处理**：`missingLines` 加浮点容差并补单测（覆盖率测试共 18 个）；日志规则支持 `Logger` 变量调用与 `debugPrintThrottled` 并补样例（治理扫描测试共 16 个）；技能检查 frontmatter 仅匹配文件开头并兼容 CRLF、相对链接用文件系统实体类型判断目录并补样例（技能检查测试共 9 个）。
- **未在本轮处理**：审核意见低优先级第 4 条提到的业务调用方（`retry_policy.dart`、`edu_http_client.dart`）既有 `AppLogger` 字符串插值属于后续收口范围，本轮未改动，记录为后续排查项；页面视觉未验证项同前。

## 规则分类与回退办法

### 已阻断（测试或检查器失败）

- 全量/相关 Flutter 测试失败；`AppLogger`/`LogRedactor`/`ErrorLogger` 脱敏断言失败。
- 覆盖率报告缺失、损坏、空报告或没有可统计行；严格模式覆盖率低于 80%（本地默认）；`--fail-on-blocking` 下阻断规则的新增违规。
- 治理扫描配置非法、Dart 文件无法解析、无法取得基点、例外到期；技能清单哈希不一致、入口链接错误、相对引用缺失、复查过期。

### 仅提示/仅复核（不阻断）

- 全部 6 条源码扫描规则当前 `blocking: false`：日志敏感直出、日志绕过统一出口、UI 直接网络调用、UI 未知接收者复核、直接 `showModalBottomSheet`、可见文案字面量。`ui-network-review` 属人工复核项。
- PR CI 暂未接入治理扫描步骤；待规则升级为阻断时再拉取基点并加 `--fail-on-blocking`。当前 CI 通过 `flutter test` 自动运行治理工具的正反样例、基线与报告隐私测试。

### 仍需人工判断

- 无法可靠判断的自由文本日志（未带敏感字段名、非标准格式）。
- `ui-network-review` 的未知接收者调用、命名/品牌类可见文案是否保留、`debug:` 诊断文案、页面实际视觉效果与真机交互。页面验收不以扫描结果代替。

### 回退办法

- **A**：回退 `scripts/check_coverage.sh`、`tool/coverage/`、`test/tool/coverage_check_test.dart` 和 `.github/workflows/ci.yml` 中覆盖率步骤。若 CI 集成异常，先移除 `Validate coverage report` 步骤、恢复原有 `flutter test` 分析/测试步骤，并明确标记“覆盖率未验证”；不要恢复旧脚本“缺工具/测试失败仍通过”的行为。
- **B/C 规则**：某个新规则持续误拦截时，只把 `tool/governance/rules.json` 中该规则的 `blocking` 降回 `false` 并补复现用例；日志脱敏代码不回退为明文，敏感输出测试和报告有效性校验始终保留。
- **D**：删除的技能可通过 `git checkout 2dd5d316 -- .agents/skills/<name> skills-lock.json` 恢复（原哈希见 `skills-audit.md`）；同步更新 `tool/governance/skills-local.json` 后运行 `dart tool/governance/skills_check.dart`。
- 所有改动都在工作区未提交状态，未执行提交、推送、合并或部署。
