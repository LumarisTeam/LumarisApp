# 光序 AI 编码治理任务清单

[实施方案与验收标准](plan.md) · [实施证据](evidence.md) · [Skills 盘点](skills-audit.md) · [C3 重复纠正](c3-repeated-correction.md) · 2026-12-30 完成实施

## A · P0 覆盖率与 CI

- [x] A1 在临时目录编写脚本回归用例，先复现测试失败后误读旧报告和缺少工具时误通过。
  - `test/tool/coverage_check_test.dart`：用假 `flutter` 在临时目录验证测试失败保留旧报告、测试成功但无报告、损坏报告、临时目录清理。
- [x] A2 隔离本次输出，验证 LCOV 解析、重复行合并、空报告和 80% 边界。区分只报告与严格模式。
  - `tool/coverage/lcov.dart`、`tool/coverage/coverage_check.dart`、`scripts/check_coverage.sh`：合并重复记录、拒绝空/坏报告、校验与阈值分离、`19999/25000`（显示 80.00%）严格失败、`--report-only` 只提示差距。
- [x] A3 接入 PR 的单次测试运行，验证测试失败和无效报告均能阻断。记录实测覆盖率与耗时，更新共用指南中的脚本说明。
  - `.github/workflows/ci.yml` 改为单次 `flutter test --coverage` + `coverage_check.dart --report-only`；`AGENTS.md`、`docs/development.md` 已更新；实测结果和既有失败测试见 [evidence.md](evidence.md#最终实测2026-12-30)。

## B · P0 隐私与网络边界

- [x] B1 捕获 AppLogger 实际输出，用合成数据验证各日志级别、异常、嵌套字段和 URL 的脱敏结果。
  - `test/unit/app_logger_test.dart`（7 例）用 `Logger.addOutputListener` 捕获最终输出；`test/unit/log_redactor_test.dart`（10 例）覆盖脱敏细节。
- [x] B2 实现统一脱敏，排查绕过出口的调用。验证扫描报告本身不会暴露敏感值。
  - `lib/core/utils/log_redactor.dart`、`app_logger.dart`、`error_logger.dart`；移除 6 处 `debugPrint`；`governance_scan_test.dart` 断言报告及报告文件不含合成哨兵值。
- [x] B3 建立 Dart 源码检查工具，先用网络调用、类型引用、别名及同名方法验证识别精度。
  - `tool/governance/network_rule.dart` + `test/tool/governance_scan_test.dart`：覆盖 Dio、`package:http`、`dart:io HttpClient`、导入别名、类型引用、工厂参数、业务同名方法和未知接收者复核。
- [x] B4 试跑存量扫描和 PR 增量比较，验证同文件新增、行号变化、基点缺失和例外到期。分别记录两条规则能否阻断及依据。
  - 存量/`--base HEAD` 结果与阻断依据见 [evidence.md](evidence.md#b4-存量增量与阻断依据)；临时 Git 仓库测试覆盖同文件重复新增、行号移动、缺失基点、例外计数/到期/通配和阻断规则。

## C · P1 组件、多语言与反馈

- [x] C1 试运行底部弹窗组件检查，复核原生控件例外。涉及页面变更时附实看场景或明确未验证。
  - `ui-bottom-sheet-direct` 存量 0 命中、无例外登记；正反样例通过；本批无页面布局/组件/文案变更，未做页面实看（见 [evidence.md](evidence.md#c1-底部弹窗试运行)）。
- [x] C2 试运行可见文案检查，验证多语言、插值、日志和生成文件等正反样例。
  - `ui-visible-literal` 覆盖中英文、插值、提示/按钮/语义标签，跳过 l10n/日志/路由/生成文件；存量 15 条仅提示并已分类（见 [evidence.md](evidence.md#c2-可见文案试运行)）。
- [x] C3 选取一次真实重复纠正，记录根因与已有或新增的自动验证证据，删除已被代码完全替代的重复说明。
  - 见 [c3-repeated-correction.md](c3-repeated-correction.md)：日志明文直出的修复、23 个输出/脱敏测试、扫描器零绕过及 `AppLogger` 重复说明清理。

## D · P2 Skills

- [x] D1 比对项目技能入口和锁文件，列出缺失引用、来源差异及职责重叠项。
  - 见 [skills-audit.md](skills-audit.md)：原 31 个技能、锁文件 27 条哈希全匹配、4 个本地技能未登记、职责相近组对比。
- [x] D2 逐项记录保留、合并或移除的依据，核对受影响引用和恢复方式，登记下次复查时间。
  - 保留 25 个（21 上游 + 4 本地），移除 6 个冲突技能并同步 `skills-lock.json`；恢复命令与哈希已记录；下次复查 2027-03-31，由 `tool/governance/skills_check.dart` 到期检查。

## 每批交付

- [x] 对本批改动执行相关测试和静态分析。改动共享逻辑时运行完整 Flutter 测试，记录失败和未验证项。
  - `flutter analyze` 无问题；相关测试 66 个全部通过；完整覆盖率运行和 1 个主分支既有失败见 [evidence.md](evidence.md#最终实测2026-12-30)。
- [x] 分开列出已阻断、仅提示和仍需人工判断的规则，记录回退办法。仅修改文档时校验引用和空白差异。
  - 见 [evidence.md](evidence.md#规则分类与回退办法) 与 [tool/governance/README.md](../../tool/governance/README.md)。
