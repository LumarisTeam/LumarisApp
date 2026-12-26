# 光序 Patrol 端到端测试接入方案

本方案从 Android 模拟器开始，先验证 XAUAT 登录、退出及系统授权，再复用 Dart 用例覆盖 iOS。现有 `flutter test` 继续负责业务逻辑和组件回归。

## 当前进度

| 内容 | 状态 |
| --- | --- |
| 接入步骤 1–10 | 已完成 |
| P0-01、P0-02 | Android（API 34）和 iOS（27.2）模拟器均已连续通过三次 |
| P0-03、P0-04 | 2026-12-27 用后端内置测试账号在两个平台的模拟器上通过。未覆盖真实教务系统认证 |
| CI | 已添加 PR 检查（分析和测试），尚未在 GitHub 上运行。Patrol 未接入 CI |

## 第一阶段验收

### 环境

- 使用专用、无个人数据的手机模拟器：API 34、宽度小于 600dp（更宽会切到平板布局）、系统语言 zh-CN、浅色模式、关闭系统动画。API 33 可作补充。
- 制作名为 `patrol-clean` 的快照：未安装光序，已关闭系统密码保存提示，已完成上述设置。每个测试文件运行前都恢复它，不能连续运行多个文件而不恢复。
- 先跑免账号用例，再单独运行一次真实登录。真实账号仅用于受控测试，禁止在个人设备清数据。

### 用例

| 用例 | 操作 | 通过条件 |
| --- | --- | --- |
| P0-01 首次启动 | 恢复快照，启动应用，拒绝通知权限。进入个人页，再点击底部“首页”返回 | 通知权限弹窗必须出现，拒绝后首页可交互、能打开个人页并返回。除通知权限外出现其他弹窗即失败 |
| P0-02 登录校验 | 游客进入登录页，检查未同意协议时按钮禁用，再勾选协议并空表单提交 | 显示本地空凭据提示，仍为游客。无需真实账号 |
| P0-03 登录和退出 | 游客从个人页进入登录页，核对学校、服务地址和模式，填写凭据，勾选协议，表单只提交一次。返回个人页后点击账号，确认退出，不勾选移除密钥副本 | 登录页消失，个人页显示已登录状态，显示的账号与输入一致，且 `userData.studentId` 非空。退出后恢复游客入口，安全存储中的账号和密码均已删除，再次点击可进入登录页，且登录页在转场结束后仍然存在 |
| P0-04 课表读取 | 在 P0-03 登录成功后、退出前进入课表，手动触发一次刷新，单独记录结果 | 本次刷新的数据来自服务器、没有错误，且课程总数大于 0。网络错误、超时、鉴权失败分别报告 |

几点说明：

- P0-01 不要用系统返回键从个人页返回。个人页是底部标签页，系统返回键会退出应用。
- 应用每次冷启动都会对未授权的权限再次发起请求，不记录用户是否拒绝过。产品已确认允许再次询问，不作为检查项。用例与应用在同一进程，也无法在用例中强制停止再启动。
- P0-03 显示的账号来自本机保存的输入值，只能证明显示和存储正确，所以另外检查 `studentId`。如需核对服务端身份，先人工确认 `studentId` 与登录账号的对应关系。
- P0-04 读取 `ScheduleState.lastRefresh` 判断结果，不看提示文字。
- P0-04 要求测试账号当前学期有课程。已登录但没有课程时，页面只有空网格，没有空状态提示。课程总数取服务器返回的数量，不依赖当前周。登录后首次进入课表为空白是现有行为，要刷新后再判断。

若真实登录失败，不循环重试。按学校配置、授权弹窗、教务认证、会话存储、数据刷新五个阶段定位。若账号出现验证码或锁定提示，停止后续认证。

“只提交一次”限制的是登录表单。登录成功后，应用遇到 401/403 或会话超过 20 分钟时，会用保存的密码自动重新登录。在线用例要监听 `authStateNotifierProvider`：出现 `relogging` 时记录，出现 `relogFailed` 时立即停止并退出。

### 网络访问和副作用

账号密码不直接提交给学校，而是发往应用后端，由后端代为登录教务系统。允许访问的主机：

| 主机 | 用途 |
| --- | --- |
| `xauatapi.xauat.site` | 登录、教务和校园服务数据、用户密钥接口 |
| `luminous.xauat.site` | 学校配置和更新检查，只读 |

- 登录地址来自远程学校配置，没有主机白名单。P0-03 填写密码前，断言登录页所选学校的 `website` 等于 `https://xauatapi.xauat.site/v1`，不符则不填写密码，按“学校配置”阶段失败处理。2026-12-27 在模拟器上读取的线上配置与此一致。
- 用例不创建课程，不创建、撤销或恢复密钥。但应用登录后会自动调用 `POST /v1/me/keys/session` 建立密钥管理会话，并读取密钥列表。
- 测试账号若有有效密钥，应用还会调用 `POST /v1/me/sync`，更新服务器上的共享数据。当前测试账号没有密钥，密钥服务也尚未部署，自动同步会失败并只记录一条日志。密钥服务部署后须重新确认。
- 登录后首页和个人页还会自动读取考试、学业进度、校车和饭卡流水等数据，均为只读。

## 账号和日志

使用后端内置的测试账号。账号和密码见 EduApi 的 `TEST_ACCOUNT_USERNAME`、`TEST_ACCOUNT_PASSWORD` 配置，不要写入本仓库。服务器须设置 `TEST_ACCOUNT_ENABLED=true`，该开关默认关闭。账号和密码由连字符连接的单词组成，必须完全一致，单词顺序写反时会返回“账号或密码错误”（20002）。

命中测试账号时，后端直接返回固定数据（课表为 10 门课），不访问教务系统。因此用例验证的是应用到后端的完整链路，不包括教务系统的认证、验证码和真实课表。

学校参数为 `xauat`。对比学校代码时统一转为大写 `XAUAT`，与 [School.defaultCode](../lib/features/basic/models/school.dart) 一致。暂按本科生模式，提交前显式检查选中项。若账号类型未匹配，先核实，避免轮流试登。账号按字符串输入，保留连字符。

实施时先将根目录的 `/.patrol.env` 和 `/patrol_test/test_bundle.dart` 加入 .gitignore，并用 `git check-ignore .patrol.env patrol_test/test_bundle.dart` 确认。现有的 .env 规则不覆盖 .patrol.env。仅在运行在线用例时由本地凭据管理器或 CI Secrets 生成权限为 600 的临时 .patrol.env，运行结束清除。patrol 每次运行都会读取这个文件，运行免账号用例时它不得存在。文件格式如下，空值仅表示占位。

```dotenv
E2E_SCHOOL="xauat"
E2E_USERNAME=""
E2E_PASSWORD=""
```

值一律用双引号包裹。未加引号时，`#` 及其后的内容会被当作注释丢弃，且不报错，用例会提交错误密码。生成文件的脚本要按同样规则读回，确认与来源一致，只输出是否一致。

- 在 patrol_test/ 下通过 const String.fromEnvironment 读取变量。在线入口缺少任一项时在提交前失败，只报告变量名。提交前还会核对输入框内容与参数一致，不一致就不提交。免账号用例不读取凭据。
- 使用 PatrolTester.enterText 的 enablePatrolLog 参数关闭输入记录，例如 `await $.enterText($(#loginPassword), secret, enablePatrolLog: false);`。账号同样处理。不要用 `$.platform` 的原生 enterText 输入凭据。
- 不要用账号文本构造 finder，例如 `$(username)`，否则账号会写入步骤日志和超时异常。用 profileAccountTitle 定位控件，读出文本后只断言布尔值：`expect(actual == username, isTrue, reason: '账号不匹配')`。
- 避免让断言输出账号、密码、请求体或会话。先用无效占位文本检查日志路径，不向服务器提交占位文本。
- 在线任务禁用录屏、自动截图和详细网络日志，禁止使用 patrol 的 `--verbose` 及 Gradle 的详细输出，它们会打印凭据或其 base64 形式。不在多人共用的机器上运行。
- 凭据会写入 build/ 之外的位置，包括 .dart_tool、android/.gradle 和 iOS 的 Generated.xcconfig，只换构建目录不够。在线用例只在一次性的完整工作区中运行，结束后删除整个工作区，不上传测试包、原始日志或复用到发布任务。

## 接入步骤

1. **固定基线。** 基线为提交 a403427e。pubspec.lock 原先把 luamris_ui 记录为本机路径 `../luamris_ui`，其他机器无法严格安装，现已改回 git 来源的 v0.6.2。本机有 pubspec_overrides.yaml 时，`flutter pub get` 会把它改回本机路径，提交前要检查。本机 luamris_ui 比 v0.6.2 多一个滑动操作的提交，用例不依赖它。
2. **加入依赖。** patrol 固定为 4.12.0，锁文件只新增 patrol、patrol_finders、patrol_log、dispose_scope、equatable 五项。命令行工具用 `dart pub global activate patrol_cli 4.10.0` 安装。pubspec.yaml 中的配置如下，缺少包名时，patrol 不会在测试前后卸载应用，也不会报错。

   ```yaml
   patrol:
     app_name: 光序
     android:
       package_name: com.example.ios_club_app
     ios:
       bundle_id: com.example.iosClubApp
   ```

   Flutter 目前不会从 iOS 和 macOS 的 release 包中排除 dev 依赖插件（[flutter#163874](https://github.com/flutter/flutter/issues/163874)）。实测 iOS 和 macOS 的 release 都能构建，iOS 包未压缩体积由 35.0 MB 增至 37.1 MB。自动化服务只在设置 `PATROL_ENABLED=1` 时编译，发布环境不得设置它。若不接受体积增加，发布构建前移除 patrol。
3. **配置 Android。** 按[官方安装说明](https://patrol.leancode.co/documentation)的 Groovy 配置修改 [Android 工程](../android/app/build.gradle)，加入 PatrolJUnitRunner、`clearPackageData: "true"`、Test Orchestrator 1.5.1及 androidTest 下的 MainActivityTest。包名为 com.example.ios_club_app。现有 FlutterFragmentActivity 及快捷操作逻辑未改动。
4. **让刷新结果可判断。** 原先刷新失败时，[course_service.dart](../lib/features/education/services/course_service.dart) 会回退到本地数据，页面照样提示“更新完成”。现在快照带有失败原因，[schedule_store.dart](../lib/state/schedule_store.dart) 把它归为 network、timeout、auth、server、unknown 五类，连同服务器返回的课程数写入 `ScheduleState.lastRefresh`。失败时页面提示“更新失败”，有本地课程时说明当前显示的是本地数据。游客刷新只重新读取本地课表，提示不变。断网、500、401 和超时均有单元测试。
5. **调整应用入口。** [应用入口](../lib/main.dart) 已改为 `Future<void> main() async`，初始化顺序不变，用例可以等待它。官方建议测试中不调用 `WidgetsFlutterBinding.ensureInitialized()` 和 `runApp()`，这里复用 main() 是有意的取舍，由启动用例验证，升级 Patrol 或 Flutter 时重新确认。main() 中不得改写 `FlutterError.onError`。每个 patrolTest 独立启动，不在同一进程反复初始化全局服务。
6. **编写启动和等待辅助方法。**
   - 等待首个可操作控件，避免依赖全局动画停止或固定睡眠。登录和课表加载时有持续转动的指示器，点击登录和刷新时使用 `SettlePolicy.noSettle`，再轮询成功状态和错误提示。
   - 权限请求没有被 main() 等待，弹窗出现时间不固定。P0-01 用 `expect(await $.platform.mobile.isPermissionDialogVisible(timeout: const Duration(seconds: 10)), isTrue)` 确认弹窗出现，再调用 denyPermission()。只有其他用例才可以写成“出现则处理”。
   - 应用内提示约 3 秒后消失，且不响应点击，waitUntilVisible 找不到它们。改用 waitUntilExists 或轮询。退出对话框的内容也要这样判断：它的中心点落在两行之间的空隙。
   - 用例名不能包含 `/`，否则 Patrol 拒绝运行。
   - 所有 patrol 命令加 `--dart-define=UPDATE_CHANNEL=appstore`，关闭启动时的更新检查，避免更新弹窗随线上版本随机出现。
7. **添加 Key。** 使用 Key 定位，提示文本使用当前 l10n。课表页的刷新按钮为 scheduleRefresh。
   - [个人页](../lib/ui/pages/profile_page/profile_page.dart)：profileGuest、profileSignedIn、profileAccountTitle。
   - [登录页](../lib/ui/pages/login_page/login_page.dart)：loginSchool、loginMode、loginUsername、loginPassword、loginAgreement、loginSubmit。
   - loginSchool 加在 SchoolSelector 上，读取 `selectedSchool`。loginMode 加在整个 McSegmentedControl 上，读取 `groupValue` 并断言为 `LoginMode.undergraduate`。不要给分段选项加 Key 或用 KeyedSubtree 包裹：在 iOS 26 上，前者会丢失，后者会让控件退回旧样式。
   - 退出对话框的按钮和底部导航项不是组件，不能加 Key。给对话框内容加 logoutDialog，确认它出现后，按 `l10n.logout` 查找最后一个匹配的按钮。底部导航在 McBottomBar 范围内按文字查找，但不要点击当前已选中的标签：iOS 液态玻璃的选中层会盖住文字，点不到。
8. **处理登录和退出时序。** 登录请求上限为 20 秒，后续刷新上限为 10 秒。提交后最多等待 40 秒，检测到明确错误立即失败。登录成功时，表单会在页面退场动画中短暂重现，所以只有表单重现且仍未登录才算失败。登录后用 `SecureStorageService.inspectReadOnly` 检查账号和密码是否已保存，只输出布尔值，不可用时单独报告，即使登录页已关闭也要记录。不要用课表有无课程判断身份。退出时，游客入口会先出现，数据清理随后完成。应用原先在清理后再跳转到个人页，会关掉刚打开的登录页，现已去掉这次跳转，并有组件测试覆盖。
9. **补组件测试。** [login_validation_test.dart](../test/widget/login_validation_test.dart) 覆盖未同意协议时按钮禁用、空表单提示和默认选项。它们是 P0-02 的主要回归手段，Patrol 用例只确认真机流程。
10. **接入 iOS。** 工程使用 Swift Package Manager，已新增 RunnerUITests，RunnerTests 和 TodayCoursesWidget 保留不变。
    - RunnerUITests 链接 FlutterGeneratedPluginSwiftPackage，配置文件和部署版本与 Runner 一致，关闭脚本沙盒，并在首尾各加一个 xcode_backend 脚本阶段。
    - Runner scheme 中所有测试目标都已关闭并行执行，否则 Xcode 会自行克隆模拟器。
    - 模拟器系统语言必须是英语。Patrol 的 iOS 权限接口不支持中文，在中文系统上会直接报错。应用跟随系统显示英文，用例按当前 l10n 查找文本，不受影响。
    - 每次运行都从基准模拟器克隆一份，用完删除，通知权限和钥匙串随之清除。不用 `simctl erase`，它会把系统语言一起重置。
    - 目前只支持模拟器。真机只能用 release 模式，并需要为测试目标配置签名。

## 运行和扩展

xauat_session_test.dart 只包含一个 patrolTest，因为 clearPackageData 会在各个 patrolTest 之间清除登录状态。它依次执行登录、P0-04、退出。P0-04 失败时先记录，继续验证退出，最后汇总抛出，并分别输出 P0-03 登录、P0-04、P0-03 退出的结果。finally 仅在仍处于登录状态时尝试退出，其异常单独记录，不覆盖原始错误。

应用内退出只验证产品行为，不作为清理手段，例如饭卡流水缓存不会随退出删除。进程崩溃时 finally 也不会执行。可靠的清理由外层脚本完成。

使用 [run_patrol.sh](../scripts/run_patrol.sh) 运行，每次一个文件。脚本只接受专用模拟器：Android 在运行前后恢复 `patrol-clean` 快照，iOS 克隆基准模拟器并在结束时删除。两个平台都会在结束时删除 .patrol.env。免账号用例运行时若存在 .patrol.env，脚本会拒绝执行。不要使用 `--no-uninstall`。

首次准备 Android 模拟器，已有快照时跳过。`sdkmanager`、`avdmanager` 和 `emulator` 位于 Android SDK 目录下：

```sh
sdkmanager "system-images;android-34;google_apis;arm64-v8a"
avdmanager create avd -n lumaris_patrol_api34 -k "system-images;android-34;google_apis;arm64-v8a" -d pixel_6
emulator -avd lumaris_patrol_api34 -port 5584 -no-snapshot-save

# 启动完成后，在另一个终端中设置语言、浅色模式、动画和密码保存提示
adb -s emulator-5584 root
adb -s emulator-5584 shell "setprop persist.sys.locale zh-CN; setprop ctl.restart zygote"
# 等桌面重新出现后继续
for key in window_animation_scale transition_animation_scale animator_duration_scale; do
  adb -s emulator-5584 shell settings put global "$key" 0
done
adb -s emulator-5584 shell "settings put secure autofill_service null; cmd uimode night no"
adb -s emulator-5584 emu avd snapshot save patrol-clean
```

首次准备 iOS 基准模拟器。名称必须以 `lumaris-patrol-` 开头，准备好后保持关机：

```sh
xcrun simctl create lumaris-patrol-base "iPhone 17"
xcrun simctl bootstatus lumaris-patrol-base -b
xcrun simctl spawn lumaris-patrol-base defaults write -g AppleLanguages -array en-US
xcrun simctl spawn lumaris-patrol-base defaults write -g AppleLocale en_US
xcrun simctl shutdown lumaris-patrol-base
```

执行顺序，iOS 把 `E2E_DEVICE` 换成 `lumaris-patrol-base`：

```sh
export E2E_DEVICE=emulator-5584
flutter analyze
flutter test
patrol doctor
scripts/run_patrol.sh patrol_test/startup_test.dart
scripts/run_patrol.sh patrol_test/login_validation_test.dart
# 在一次性工作区中生成 .patrol.env 后再运行
scripts/run_patrol.sh patrol_test/xauat_session_test.dart
```

前两个文件不需要教务账号，但不是离线用例：启动和登录页会请求学校配置。断言要在接口成功和失败时都成立。

### CI

按以下顺序建立：

1. [ci.yml](../.github/workflows/ci.yml) 在 PR 上运行 `flutter pub get --enforce-lockfile`、`flutter analyze` 和 `flutter test`，不使用 Secrets。已添加。
2. 免账号 Patrol 用例使用单独的工作流，写明运行器、模拟器镜像、超时和产物策略。先设为非阻塞。
3. 在目标 CI 环境累计至少 20 次运行，且没有产品以外的原因导致失败，再设为必过。之后若一周内出现两次环境类失败，退回非阻塞并指定负责人处理。

真实账号任务在首阶段只允许从可信分支手动触发，禁止在外部 PR 中提供 Secrets。以后若要定时运行，所有真实账号任务共用一个 concurrency 组，且不取消正在运行的任务。出现鉴权失败、验证码或锁定后停用定时任务，人工确认后再恢复。报告仅保留基线提交号、版本、设备、用例编号、耗时、失败阶段和脱敏错误类型。

### 第二阶段

- **校园地图：** 验证拒绝定位后仍能浏览，授权后在模拟坐标下定位。
- **课程提醒：** 验证从系统通知栏返回应用。先授予通知和精确闹钟权限，Android 14 起后者默认拒绝，缺少时应用会跳过排期。在应用进程内通过 NotificationService 安排约 1 分钟后的提醒，确认排期成功后再等待通知，不修改系统时间。通过条件是应用回到前台，不要求进入特定页面。

长期后台调度和省电策略另做真机测试。

参考 [Patrol 版本兼容表](https://patrol.leancode.co/documentation/compatibility-table) 和 [测试命令](https://patrol.leancode.co/cli-commands/test)。
