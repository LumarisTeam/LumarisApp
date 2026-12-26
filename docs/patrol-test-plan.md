# 光序 Patrol 端到端测试接入方案

本方案从 Android 模拟器开始，先验证 XAUAT 登录、退出及系统授权，再复用 Dart 用例覆盖 iOS。现有 `flutter test` 继续负责业务逻辑和组件回归。这里列出的测试文件、Key 和命令是实施计划，尚未接入。

## 第一阶段验收

在专用、无个人数据的 Android 13 或更高版本模拟器上，先跑免账号用例，再单独运行一次真实登录。每次从干净快照启动，关闭系统密码保存提示。登录用例只允许访问已核对的 XAUAT 服务，不创建课程、不修改服务器数据、不删除密钥。真实账号仅用于受控测试，禁止在个人设备清数据。

| 用例 | 操作 | 通过条件 |
| --- | --- | --- |
| P0-01 首次启动 | 恢复快照，启动应用，系统询问通知权限时拒绝，处理其余已知弹窗 | 首页可交互，能打开个人页，返回后不反复请求。预期出现的系统弹窗缺失时检查快照和权限状态，不直接判通过 |
| P0-02 登录校验 | 游客进入登录页，检查未同意协议时按钮禁用，再勾选协议并空表单提交 | 显示本地空凭据提示，仍为游客。无需真实账号 |
| P0-03 登录和退出 | 游客从个人页进入登录页，核对学校和模式，填写凭据，勾选协议，提交一次。返回个人页后点击账号，确认退出并保留密钥副本 | 登录页消失、个人页显示已登录状态且账号匹配。退出后恢复游客入口，再次点击可进入登录页。不能只检查路由返回 |
| P0-04 课表读取 | 在 P0-03 登录成功后、退出前进入课表，触发一次刷新，记录独立结果 | 刷新成功并显示课程或明确空状态。网络错误、超时、鉴权失败单独报告，不能把已有缓存或空白页算作成功 |

若真实登录失败，不循环重试。按学校配置、授权弹窗、教务认证、会话存储、数据刷新五个阶段定位。若账号出现验证码或锁定提示，停止后续认证。测试失败也应在结束时恢复专用快照。

## 账号和日志

使用已提供的测试账号，学校参数为 `xauat`。对比学校代码时统一转为大写 `XAUAT`，与 [School.defaultCode](../lib/features/basic/models/school.dart) 一致。暂按本科生模式，提交前显式检查选中项。若账号类型未匹配，先核实，避免轮流试登。账号按字符串输入，保留连字符。

实施时先将根目录的 `/.patrol.env` 和 `/patrol_test/test_bundle.dart` 加入 .gitignore，并用 `git check-ignore .patrol.env patrol_test/test_bundle.dart` 确认。现有的 .env 规则不覆盖 .patrol.env。仅在运行在线用例时由本地凭据管理器或 CI Secrets 生成权限为 600 的临时 .patrol.env，运行结束清除。文件格式如下，空值仅表示占位。

```dotenv
E2E_SCHOOL=xauat
E2E_USERNAME=
E2E_PASSWORD=
```

- 在 patrol_test/ 下通过 const String.fromEnvironment 读取变量。在线入口缺少任一项时在提交前失败，只报告变量名。离线用例不读取凭据。
- 使用 PatrolTester.enterText 的 enablePatrolLog 参数关闭输入记录，例如 `await $.enterText($(#loginPassword), password, enablePatrolLog: false);`。账号同样处理。避免让断言输出账号、密码、请求体或会话。先用无效占位文本检查日志路径，不向服务器提交占位文本。
- 在线任务禁用录屏、自动截图和详细网络日志。Dart 编译参数可能进入构建产物，使用隔离构建目录或临时工作区，结束后销毁，不上传测试包、原始日志或复用到发布任务。

## 接入步骤

1. 将 patrol 4.12.0 加入 dev_dependencies，选用兼容的 patrol_cli 4.x 稳定版（至少 4.7.0）并固定版本，运行 patrol doctor。当前 Flutter 3.47.9 的依赖试算已通过。实际接入时在独立提交中核对锁文件差异。
2. 按[官方安装说明](https://patrol.leancode.co/documentation)的 Groovy 配置修改 [Android 工程](../android/app/build.gradle)，加入 PatrolJUnitRunner、Test Orchestrator 及 androidTest 下的 MainActivityTest。包名为 com.example.ios_club_app。保留现有 FlutterFragmentActivity 及快捷操作逻辑。先运行只检查首页的启动用例。
3. [应用入口](../lib/main.dart) 当前是 void main() async，不能直接 await app.main()。改为 Future<void> main() async，保留初始化顺序。启动辅助方法等待首个可操作控件，并处理启动期间的原生权限对话框。避免依赖全局动画停止或固定睡眠。每个测试独立启动，不在同一进程反复初始化全局服务。
4. 在[个人页](../lib/ui/pages/profile_page/profile_page.dart)增加 profileGuest、profileSignedIn，在[登录页](../lib/ui/pages/login_page/login_page.dart)增加 loginSchool、loginUndergraduate、loginUsername、loginPassword、loginAgreement、loginSubmit。优先给实际控件加 ValueKey，不支持 key 的组件使用 KeyedSubtree。补充个人页导航和退出确认 Key。使用 Key 定位，提示文本使用当前 l10n。
5. 登录请求上限为 20 秒，后续刷新上限为 10 秒。提交后最多等待 40 秒，检测到明确错误立即失败。安全存储不可用时单独报告，即使登录页已关闭也要记录。不要用课表有无课程判断身份。
6. Android 验收后，按 Swift Package Manager 流程为 iOS 新增 RunnerUITests，目标应用为 com.example.iosClubApp，保留 RunnerTests 和 TodayCoursesWidget。复用业务步骤，分别处理 iOS 权限弹窗和钥匙串残留。双平台串行使用测试账号。

## 运行和扩展

以下命令在接入完成、仅连接一台专用模拟器后运行。前两个文件不依赖教务账号，最后一个文件串联 P0-03 和 P0-04，在 finally 中尝试退出。

```sh
flutter analyze
flutter test
patrol doctor
patrol test --target patrol_test/startup_test.dart
patrol test --target patrol_test/login_validation_test.dart
patrol test --target patrol_test/xauat_session_test.dart
```

首轮完成后，免账号用例连续运行三次均通过再加入 PR 检查。真实账号任务仅对可信分支手动触发或定时运行，禁止在外部 PR 中提供 Secrets。报告仅保留版本、设备、用例编号、耗时、失败阶段和脱敏错误类型。

第二阶段优先验证校园地图拒绝定位后仍能浏览、授权后在模拟坐标下定位，以及课程提醒从系统通知栏返回应用。提醒使用可控的短延时测试数据，单独验证通知点击行为。长期后台调度和省电策略另做真机测试。

参考 [Patrol 版本兼容表](https://patrol.leancode.co/documentation/compatibility-table) 和 [测试命令](https://patrol.leancode.co/cli-commands/test)。
