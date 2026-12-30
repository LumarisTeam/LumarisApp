# C3 · 重复纠正记录：日志明文直出

记录日期：2026-12-30 · 类型：日志隐私 · 状态：已修复并有自动回归证据

## 脱敏复现步骤

以下样例只使用合成哨兵值，不含真实凭据。

1. 准备合成数据：`token=SYNTH_TOKEN_9f3a7c2e`、`cookie=SYNTH_COOKIE_4b1d8e6f`、`password=SYNTH_PASSWORD_a7c9`、`studentId=20269999`。
2. 通过统一日志出口失败路径记录一次教务请求失败：
   - 消息带操作名与 `token=...`；
   - 异常为 `NetworkException('原始响应 SYNTH_PASSWORD_a7c9', 500, 1001)`；
   - 堆栈文本中放入 `password=SYNTH_PASSWORD_a7c9`；
   - 另以嵌套 Map 传入 `headers`、`request`、`studentId`、`cookie` 和未知对象。
3. 用 `Logger.addOutputListener` 捕获 `AppLogger` 最终交给日志库的输出（不是只断言“不抛异常”）。
4. 修复前路径核对：旧 `AppLogger` 直接把原始 `message`、`error`、`stackTrace` 交给 `PrettyPrinter`，后者会对异常和消息调用 `toString()`；旧 `test/unit/app_logger_test.dart` 只断言 `returnsNormally`，不检查输出。旧 `ErrorLogger` 在 release 写文件时直接写入 `error.toString()` 和原始堆栈；`campus_map_page.dart`、`external_navigation_service.dart`、`image_brightness*.dart` 还有 6 处 `debugPrint` 绕过统一出口。
5. 修复后同一用例断言：输出保留操作名、错误类型和状态码，且不包含任何一个合成哨兵值；`AppLogger` 测试共 7 个（覆盖 debug/info/warning/error/trace/fatal、异常、DioException、嵌套 Map、URL 和未知对象），`LogRedactor` 测试 14 个（含多行 JSON body、未闭合段、`Token`/`Digest`、转义引号和严格幂等），`ErrorLogger` 测试 2 个。

> 说明：这是对旧代码路径和回归用例的对照记录，旧实现没有在改动前另存一份输出快照；下面的自动测试是当前可重复执行的证据。

## 根因

- 统一出口没有真正的输出级脱敏，异常对象和自由文本原样进入日志库；调用方即使写了“避免打印敏感信息”也依赖自觉。
- 存在绕过统一出口的直接 `debugPrint`，且没有测试捕获最终输出，导致同类问题反复出现（历史提交 `e0c61972 feat(core): 将print和debugPrint替换为AppLogger` 曾做过一次批量替换，但仍漏下 6 处）。
- 面向人的说明只写在指南和注释里，没有可执行的自动检查，无法阻挡再次引入。

## 修复位置

- `lib/core/utils/log_redactor.dart`：统一日志/错误摘要/堆栈脱敏；保留错误类型与状态码，未知对象不调用 `toString()`，URL 查询串、凭据键值、headers/body/data 段落和嵌套结构均脱敏。
- `lib/core/utils/app_logger.dart`：所有级别统一经 `LogRedactor`；日志级别放开到 `trace`（debug 模式）并使用 `ProductionFilter`，确保 release 仍输出 info 及以上；精简重复的脱敏说明，只保留指向 `LogRedactor` 的引用。
- `lib/core/utils/error_logger.dart`：`logError` 只写入错误安全摘要，写文件前同样脱敏消息和堆栈，不再直接写 `error.toString()`。
- `lib/ui/pages/campus_map_page/campus_map_page.dart`、`lib/core/services/external_navigation_service.dart`、`lib/core/utils/image_brightness.dart`、`lib/core/utils/image_brightness_io.dart`：6 处 `debugPrint` 改为通过 `AppLogger.debug` 记录操作名和错误对象，不再拼接 `$error` 文本。
- 自动检查：`tool/governance/log_rules.dart` + `tool/governance/rules.json` 增加 `log-sensitive-direct` 和 `log-bypass-exit`（当前仅提示，先报告存量；敏感输出测试和报告有效性直接阻断），`test/tool/governance_scan_test.dart` 用正反样例、基点增量比较和例外测试覆盖。

## 删除的重复说明

`app_logger.dart` 类注释原先重复列出“保留操作名、错误类型和状态码，不输出凭据、请求头/体、含查询参数 URL、未知对象不调用 toString”等规则；这些保证现已由 `LogRedactor` 实现和 23 个自动测试直接验证，注释只保留指向实现与测试维护点的说明，避免文档和实现各自漂移。`AGENTS.md` 中面向调用方的“使用 AppLogger 记录脱敏日志”仍保留，因为自由文本仍需要人工判断。

## 验证结果

```text
flutter test test/unit/log_redactor_test.dart test/unit/app_logger_test.dart test/unit/error_logger_test.dart
  All tests passed (23)
flutter test test/tool/governance_scan_test.dart
  All tests passed (16)
dart tool/governance/governance_scan.dart --base HEAD
  log-sensitive-direct: 共 0，新增 0
  log-bypass-exit: 共 0，新增 0
```

同文件新增违规、行号移动、同一调用出现次数变化、基点不可用、例外到期和规则阻断行为均由 `test/tool/governance_scan_test.dart` 在临时 Git 仓库中验证；扫描报告只含规则、文件、行号、声明、指纹和建议，断言报告本身不含合成哨兵值。

本项没有改变页面布局、组件或文案，因此不涉及页面实看；相关页面视觉未验证，属于无需验证项。
