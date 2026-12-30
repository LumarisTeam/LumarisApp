# 治理检查工具

本目录实现 `changes/ai-governance/plan.md` 中的源码扫描、例外登记与项目技能清单核对。所有规则对人和 AI 的提交同样适用。

## 检查内容

| 规则 | 范围 | 初始级别 | 说明 |
| --- | --- | --- | --- |
| `log-sensitive-direct` | `lib/` 非生成 Dart 文件 | 仅提示 | 直接向 `print`、`debugPrint`、`dart:developer`、`stdout`/`stderr` 或 `Logger` 输出凭据、请求头/体、响应或带查询参数的 URL |
| `log-bypass-exit` | `lib/` 非生成 Dart 文件 | 仅提示 | 绕过 `AppLogger` 的直接日志调用 |
| `ui-network-direct` | `lib/ui/` 非生成 Dart 文件 | 仅提示 | 页面直接使用 Dio、`package:http` 或 `dart:io` 的 `HttpClient` 发起请求；仅导入包、引用异常类型、声明工厂参数和接收器类型已知的业务同名方法不判违规 |
| `ui-network-review` | `lib/ui/` 非生成 Dart 文件 | 仅复核 | 发送类调用无法解析接收者类型；只提示人工复核，不计入违规 |
| `ui-bottom-sheet-direct` | `lib/ui/` 非生成 Dart 文件 | 仅提示 | 直接调用 `showModalBottomSheet`，提示改用 `luamris_ui` 的 `showMcBottomSheet` |
| `ui-visible-literal` | `lib/ui/` 非生成 Dart 文件 | 仅提示 | `Text`/`TextSpan` 及 `title`、`message`、`text`、`label`、提示和语义标签等参数中的中英文可见字面量与插值；本地化资源、日志、路由名和生成文件不告警 |

- 扫描规则先以提示运行，不直接阻断；敏感输出与报告有效性的自动化测试、报告解析失败、基点缺失、检查器异常和过期例外会显式失败。
- 规则级别在 `tool/governance/rules.json` 中维护。把某条规则升级为阻断前，先报告并人工核对真实命中和误报、补齐正反样例，再把 `blocking` 改为 `true`；升级后在 PR 检查中加 `--fail-on-blocking`。
- 报告只输出规则、文件、行号、列号、所在声明、调用指纹和修复建议，不输出源码片段或可疑值。

## 用法

```bash
# 扫描当前工作区（文本显示）
dart tool/governance/governance_scan.dart

# 机器可读报告与单独报告文件
dart tool/governance/governance_scan.dart --json --report changes/ai-governance/scan-baseline.json

# 与 PR 合并基点比较：只把相对基点新增的命中计为新增
dart tool/governance/governance_scan.dart --base origin/master --fail-on-blocking

# 指定基准日期核对例外是否到期
dart tool/governance/governance_scan.dart --now 2026-12-30
```

退出码：`0` 正常（仅提示模式下即使有命中也为 0），`1` 启用 `--fail-on-blocking` 且存在阻断规则的新增违规，`2` 配置错误、无法解析 Dart 文件、无法取得基点或存在已到期例外。

### 增量比较

`--base <git-ref>` 先校验引用可解析，再通过 `git show <ref>:<文件>` 读取基点内容。命中按“规则 + 相对路径 + 所在声明 + 调用特征”生成指纹（字符串与数字字面量归一化，因此行号移动不影响匹配），按出现次数做多重集比较：同文件新增一条相同调用会让计数大于基点而报告新增；无法取得基点、解析失败或检查器异常直接返回 `2`，不会显示成零问题。

### 例外

例外写入 `tool/governance/exceptions.json`，必须限定到具体调用，禁止通配符、整目录或过期条目：

```json
{
  "exceptions": [
    {
      "rule": "ui-bottom-sheet-direct",
      "file": "lib/ui/pages/example_page.dart",
      "declaration": "ExamplePage.build",
      "fingerprint": "0123456789ab",
      "count": 1,
      "reason": "平台特例：需要原生底部弹窗",
      "owner": "team-ui",
      "reviewBy": "2027-03-31"
    }
  ]
}
```

`fingerprint` 和 `declaration` 从扫描报告获取，`count` 表示该精确调用可持续豁免的出现次数。例外优先于基点存量匹配，两者不叠加：同一调用同时存在于基线和例外时只记为 `exception`，总放行上限为 `max(基线次数, 例外 count)`，因此例外生效后同声明再多出的同指纹调用仍会算作新增。`reviewBy` 当天仍有效，次日仍未清理则检查失败并输出到期信息；未匹配到命中的例外会出现在 `unusedExceptions` 中便于清理。当前仓库无例外。

## 项目技能清单

`.agents/skills/` 与 `skills-lock.json` 的上游技能由 `tool/governance/skills_check.dart` 核对：入口 `SKILL.md` 与 frontmatter、文件内容哈希、`.claude/skills` 和 `.gemini/skills` 相对符号链接、相对引用，以及项目本地维护技能的登记与复查日期。

当前共 25 个技能（上游锁文件 21 个、本地登记 4 个）；2026-12-30 移除的 6 个冲突技能及恢复方式见 [skills-audit.md](../../changes/ai-governance/skills-audit.md)。4 个项目本地技能登记在 `tool/governance/skills-local.json`，不写入上游来源字段，避免伪造来源。下一次人工复查日期为 **2027-03-31**。修改技能或升级后运行：

```bash
dart tool/governance/skills_check.dart
```

核查记录和逐项保留依据见 `changes/ai-governance/skills-audit.md`。
