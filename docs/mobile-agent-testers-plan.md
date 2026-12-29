# 光序移动端探索式测试

光序使用独立的 `lumaris-agent-testers` 项目管理 [mobile-agent-testers](https://github.com/pierridotite/mobile-agent-testers) 配置。应用不增加 SDK 和发布依赖，主仓库 CI 不触发模型调用。定制工作流已在本地准备，上传独立测试仓后才会出现在 GitHub。

## 手动运行

打开独立测试仓的 **Actions → 光序 · DeepSeek 测试 → Run workflow**，保留默认分支，选择测试档位、按需填写指定页面，并勾选是否加入登录后测试。

| 档位 | 设备 | 游客模式（默认） | 勾选「加入登录后测试」 |
| --- | --- | --- | --- |
| 快速测试（默认） | 1 台 Android（中文、深色、高对比度、200% 字号） | 必填 `target_pages`，定向测试指定页面（30 步） | 先自动登录，再定向测试指定页面（35 步） |
| UI 测试 | 4 台 Android + 2 台 iOS（中文小屏、深色大字、德语、平板、iPhone SE、英文 iPad） | 多设备 UI 视觉与兼容性检查（30 步/台） | 登录后全设备检查真实数据界面的视觉与兼容性（40 步/台） |
| 完整测试 | 同上 6 台设备 | 游客全功能与 UI 整体探索（45 步/台） | 登录后全覆盖整体测试（基础功能 + 校园工具/地图 + 教务功能；60 步/台） |

工作流固定读取 `LumarisTeam/LumarisApp` 的 `master` 分支，使用 [.fvmrc](../.fvmrc) 指定的 Flutter 版本和 `--dart-define=UPDATE_CHANNEL=appstore`，构建 Android Debug APK 和 iOS 模拟器应用。模型为 `deepseek-flash`，Claude Code 通过 [DeepSeek 兼容接口](https://api-docs.deepseek.com/zh-cn/guides/anthropic_api/) 驱动测试。三种档位都会产生模型用量。

## 独立测试仓配置

使用已适配的本地副本，参照该目录的 `LUMARIS.md`。确认 `origin` 指向独立测试仓后，运行 `./setup.sh` 初始化报告密钥，并在目标仓配置 `ARTIFACT_PASSPHRASE` 和 `LLM_API_KEY`（DeepSeek）。把生成的 `results_public.pem` 公钥和项目文件推送到测试仓默认分支。私钥只保存在本机。

勾选登录后测试另需 Secret `TEST_ACCOUNT`，使用[后端内置测试账号](patrol-test-plan.md#账号和日志)。登录后测试会校验公开学校目录，再由登录准备阶段完成登录并删除临时凭据。截图、控件信息和登录准备所需的凭据会发给模型服务，禁止使用真实学生账号。游客任务不会传入测试账号。

命令行也可从独立测试仓运行以下命令。多远程仓时，先用 `gh repo set-default OWNER/REPO` 选定测试仓。

~~~sh
gh workflow run agent-testers.yml -f mode=快速测试 -f target_pages="课表页、设置-多语言"
gh workflow run agent-testers.yml -f mode="UI 测试"
gh workflow run agent-testers.yml -f mode=完整测试 -f include_login=true
gh run list --workflow agent-testers.yml --limit 5
~~~

完成后，在持有私钥的本机执行 `bash scripts/collect.sh <运行ID>` 查看 `runs/<运行ID>/SUMMARY.md`。用 `python3 scripts/dashboard.py runs/<运行ID>` 查看界面地图。先复核截图和操作步骤，再决定是否修复或补充回归用例。

## 与现有测试体系的分工

| 层级 | 工具 | 运行时机 | 是否阻塞 | 覆盖目标 |
| --- | --- | --- | --- | --- |
| 单元 / 组件 / 性能 | `flutter test`（[ci.yml](../.github/workflows/ci.yml)） | 每次 PR | 是 | 业务逻辑、Store 状态、组件回归 |
| 确定性端到端 | Patrol（[patrol-test-plan.md](patrol-test-plan.md)） | 本地 / 后续独立 CI | 逐步必过 | 启动权限、登录/退出、课表刷新、安全存储 |
| 探索式 UI / 多语言体检 | `mobile-agent-testers`（本方案） | 发版前手动触发 | **否** | 多语言截断、大字体溢出、深浅色对比度、小屏/平板适配、无障碍热区、陌生用户交互死角 |

> 说明：AI 探索结果具有非确定性，可能存在误报，**不可替代 Patrol，也不可作为 PR 合并门禁**。同时，光序冷启动会弹出通知权限弹窗，其实验性 Android Replay（转 Maestro）容易被首次弹窗阻断，暂不依赖 Replay 功能。

## 本地验证记录

从光序项目根目录进入同级的 `../lumaris-agent-testers`。本地操作说明在该目录的 `LUMARIS.md`，首轮结果在 `runs/guest-20261229/SUMMARY.md`。这两个路径属于独立本地副本。截图及报告不进入主仓库。

- 使用 Flutter 3.47.9 在干净源码副本构建 Android x64、ARM64 及 iOS Simulator Debug 包。原始锁文件的 `luamris_ui` 指向本地相邻目录，严格安装失败。临时副本执行 `flutter pub get` 后按 pubspec.yaml 解析到 Git v0.7.0，再次严格安装通过。主仓锁文件及本机覆盖配置未改。
- 四台模拟器完成游客态检查。Android 两台均为 API 34，iPhone SE 和 iPad Air 使用本机 iOS 27.2。结果来自无模型机器人和本地点按。现有密钥被 Gemini API 拒绝，未生成 Gemini 报告。
- 在独立目录执行 `python3 scripts/lumaris_review.py runs/guest-20261229` 可离线核对首轮截图清单。设置 `DEEPSEEK_API_KEY` 或 `LLM_API_KEY` 后显式添加 `--send`，才会把这四组截图提交给 DeepSeek 复核。
