# 开发与调试指南

本文档面向参与「光序」开发与调试的贡献者，说明本地环境配置、组件预览、环境变量以及原生桌面小组件相关说明。

## 环境要求

- **Flutter SDK**：官方平台使用 [.fvmrc](../.fvmrc) 指定的版本；Dart SDK 约束见 [pubspec.yaml](../pubspec.yaml)（`>=3.11.0 <4.0.0`）。鸿蒙继续使用现有 OHOS SDK，不随官方 Flutter 升级。
- **平台构建工具**：Android Studio / Xcode / Visual Studio / Linux GTK 工具链（按目标平台安装）
- **Git**

## 本地运行与常用命令

```bash
# 克隆仓库
git clone https://github.com/LumarisTeam/LumarisApp.git
cd LumarisApp

# 安装依赖
flutter pub get

# 运行应用
flutter run
```

常用开发辅助命令：

```bash
# 生成 freezed / json_serializable / hive 代码
dart run build_runner build --delete-conflicting-outputs

# 重新生成多语言本地化文件
flutter gen-l10n

# 静态分析与代码格式化
flutter analyze
dart format .

# 运行测试
flutter test

# 运行测试并生成本地覆盖率报告（默认严格检查 80%）
./scripts/check_coverage.sh
# 只校验本次报告并提示与 80% 的差距，不判定失败
./scripts/check_coverage.sh --report-only
# 单独校验已有报告
dart tool/coverage/coverage_check.dart --report coverage/lcov.info --report-only

# 治理扫描：与基点比较新增命中（规则说明见 tool/governance/README.md）
dart tool/governance/governance_scan.dart --base origin/master

# 核对项目技能清单、锁文件哈希与复查日期
dart tool/governance/skills_check.dart
```

## 环境变量说明

在项目根目录的 `.env` 中配置更新渠道（也可以在打包时通过 `--dart-define` 传入）：

```env
# 可选值:
# - gitee (默认，使用发行版更新检查)
# - appstore (应用商店版本，不检查更新)
UPDATE_CHANNEL=gitee
```

在构建命令中覆盖更新渠道：

```bash
flutter build apk --dart-define=UPDATE_CHANNEL=appstore
```

## 开发时组件预览

项目使用 Flutter 官方 [Widget Previewer](https://docs.flutter.dev/tools/widget-previewer)，通过 `@Preview` 单独渲染组件，修改代码后自动更新。

### VS Code

安装 Dart 和 Flutter 扩展，打开项目后执行 `Developer: Reload Window`。工作区已配置自动启动预览服务；在命令面板执行 `Flutter: Show Widget Preview`，即可在编辑器旁显示预览。如果只显示当前文件的预览，可关闭预览面板中的文件过滤。

可以先打开这些已有预览的文件：

- `lib/ui/components/schedule/schedule_import_empty_state.dart`：课表导入空状态。
- `lib/ui/components/study_credit_card.dart`：学分卡片加载状态，含浅色和深色。
- `lib/ui/pages/school_bus_page/school_bus_page.dart`：校车时刻表，使用示例数据。
- `lib/ui/pages/campus_map_page/navigation_app_picker.dart`：地图导航应用选择。

工作区通过 `.vscode/settings.json` 中的 `dart.flutterSdkPath` 使用本机官方 Flutter SDK。鸿蒙 SDK 仍在 `dart.flutterSdkPaths` 切换列表中，可点击 VS Code 状态栏中的 Flutter 版本切换；其他开发者需要将 SDK 路径改为自己的路径。

预览使用官方 SDK：当前预览环境解析的第三方 UI 包未适配鸿蒙 SDK 的 `TargetPlatform.ohos`，会出现 switch 分支不完整的编译错误。切换 SDK 后先执行 `flutter pub get`；如果预览仍引用旧 SDK，停止预览并删除生成的 `.widget_preview/` 目录，再重新启动。

### 浏览器

在 VS Code 执行 `Tasks: Run Task` → `Flutter: Widget Preview`，会使用工作区配置的 SDK 启动浏览器预览。也可以在项目根目录执行：

```bash
flutter widget-preview start
```

终端命令使用 PATH 中的 Flutter，应与 IDE 配置的官方 SDK 一致；也可以用 SDK 的完整路径执行该命令。首次启动会生成 `.widget_preview/` 缓存，已加入 Git 忽略。终端中按 `Ctrl+C` 停止服务。

### 添加预览

在组件文件中导入 `package:flutter/widget_previews.dart`，为无必填参数的公开顶层函数添加注解：

```dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter/widget_previews.dart';

@Preview(name: 'Example card', size: Size(360, 240))
Widget exampleCardPreview() => const MaterialApp(
  home: Scaffold(body: Center(child: Card(child: Text('Preview')))),
);
```

实际组件若依赖主题、本地化或 Provider，应在预览函数中提供对应上下文。预览运行在 Web 环境，调用原生插件、文件系统或登录态服务时需要改用示例数据或注入模拟实现。修改全局状态后可使用预览工具的 Hot Restart 按钮重置。

## 平台特定功能

### Android 桌面小组件

- **`TodayCoursesWidgetProvider`**：提供 AppWidget，用于在 Android 桌面上显示当天课程。
- **`CourseListRemoteViewsService` 与 `CourseListRemoteViewsFactory`**：支持 AppWidget 的远程视图服务和数据绑定。
- **深色模式支持**：所有 Android 原生小组件均支持深色主题，可根据系统设置自动适配亮色与暗色外观。

### iOS 桌面小组件

iOS 小组件基于 SwiftUI 实现，完整配置与 App Groups 设置说明请查看 [iOS 小组件设置指南](../IOS_WIDGET_SETUP.md)。
