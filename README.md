<div align="center">
  <img src="assets/icon.png" alt="光序图标" width="112" height="112" />

  <h1>光序</h1>

  <p><strong>致力于为大学生提供更好的跨平台校园生活与课表助手</strong></p>

  <p>
    <a href="https://github.com/LumarisTeam/LumarisApp/releases"><img src="https://img.shields.io/github/v/release/LumarisTeam/LumarisApp?style=flat-square&label=%E6%9C%80%E6%96%B0%E7%89%88%E6%9C%AC" alt="最新版本" /></a>
    <a href="https://github.com/LumarisTeam/LumarisApp/blob/master/LICENSE"><img src="https://img.shields.io/github/license/LumarisTeam/LumarisApp?style=flat-square&label=%E5%BC%80%E6%BA%90%E5%8D%8F%E8%AE%AE" alt="MIT 开源协议" /></a>
    <img src="https://img.shields.io/badge/Flutter-3.x-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/badge/%E5%B9%B3%E5%8F%B0-iOS%20%7C%20Android%20%7C%20macOS%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-4CAF50?style=flat-square" alt="支持平台" />
  </p>

  <p>
    <a href="#功能特性">功能特性</a> ·
    <a href="#下载安装">下载安装</a> ·
    <a href="#支持平台">支持平台</a> ·
    <a href="#快速开始">快速开始</a> ·
    <a href="#文档导航">文档导航</a> ·
    <a href="#参与贡献">参与贡献</a>
  </p>
</div>

---

**光序** 是一款基于 Flutter 构建的跨平台校园应用，由西安建筑科技大学 iOS Club（**Lumaris Team**）出品。应用围绕日常学业与校园生活场景设计，支持多校课表导入、西建大教务与校园服务集成、桌面小组件以及 AI（MCP）课表接入，并提供各平台自适应的原生界面体验。

## 功能特性

### 课表与学业

- **智能课表管理**：支持多校课表导入与作息时间同步、西建大本科生/研究生系统登录、自定义课程与忽略课程。
- **个性化外观**：支持自定义主题色、课表样式、课程配色、深色模式与 Liquid Glass 视觉效果。
- **学业信息一站式查看**：集成成绩查询、培养方案、考试安排、空教室查询与待办事项管理。

### 校园生活服务

- **电费与饭卡**：查看宿舍电费余额与趋势图表、校园卡消费记录，支持首页快捷打开校园卡离线支付码。
- **校园出行与导览**：内置校车时刻表与校园地图，支持指南针回正及调起主流地图应用导航。
- **常用服务直达**：聚合校园常用链接、意见反馈与系统通知提醒。

### 桌面小组件与开放生态

- **桌面小组件**：支持 iOS（SwiftUI）与 Android 原生桌面课表小组件，自动跟随节次与深浅色主题切换。
- **光序 MCP 与日历订阅**：支持在设置中配置光序 MCP，将课表接入支持 MCP 的 AI 客户端；同时支持日历订阅导出。
- **多语言界面**：内置简体中文、繁體中文、English、日本語、한국어、Français、Deutsch、Русский 共 8 种语言。

## 下载安装

- **GitHub Releases**：前往 [Releases 页面](https://github.com/LumarisTeam/LumarisApp/releases) 下载最新的 Android（`.apk`）与 Linux 安装包。
- **Gitee 发行版**：国内用户可前往 [Gitee 发行版](https://gitee.com/luckyfishisdashen/iOSClub.AppMobile/releases) 获取安装包。
- **iOS / macOS / Windows**：支持通过对应商店渠道或参照[打包与发布指南](docs/release.md)从源码构建安装。

## 支持平台

| 平台 | 界面形态 | 说明 |
| --- | --- | --- |
| **iOS** | 移动端原生体验（支持 Liquid Glass 与桌面小组件） | 支持 iOS 14+ 小组件与快捷指令 |
| **Android** | 移动端自适应界面（支持桌面小组件） | 提供分架构 APK 与 AAB 构建 |
| **macOS** | 原生侧边栏桌面布局 | 支持 `.pkg` / `.app` 构建 |
| **Windows** | Fluent 侧边栏桌面布局 | 支持 MSIX 打包 |
| **Linux** | 桌面端侧边栏布局 | 提供 `x64` 压缩包 |
| **Web** | 响应式布局 | 支持 WebAssembly（WASM）构建 |

## 快速开始

确保本地已安装 [Flutter SDK](https://docs.flutter.dev/get-started/install)（Dart SDK `>=3.11.0 <4.0.0`），然后执行：

```bash
git clone https://github.com/LumarisTeam/LumarisApp.git
cd LumarisApp
flutter pub get
flutter run
```

更多关于代码生成、环境变量、Widget Previewer 组件预览以及原生小组件调试的细节，请阅读 [开发与调试指南](docs/development.md)。

## 文档导航

| 文档 | 说明 |
| --- | --- |
| [开发与调试指南](docs/development.md) | 环境要求、常用命令、环境变量、Widget Previewer 组件预览与 Android 小组件说明 |
| [打包与发布指南](docs/release.md) | 各平台构建命令、`scripts/release.sh`、自建分发平台、App Store Connect 与 GitHub Actions 自动发布 |
| [iOS 小组件配置指南](IOS_WIDGET_SETUP.md) | Xcode 中配置 `TodayCoursesWidget` 与 App Groups 的完整步骤 |
| [更新日志](CHANGELOG.md) | 各版本新增功能、问题修复与体验优化记录 |
| [用户协议](docs/user_agreement.md) / [隐私政策](docs/privacy.md) | 应用使用条款与隐私保护说明 |

## 技术栈

- **框架与 UI**：Flutter、[`luamris_ui`](https://github.com/LumarisTeam/luamris_ui)、`material_ui`、`cupertino_ui`
- **状态与路由**：Riverpod (`flutter_riverpod`)、GoRouter (`go_router`)、Freezed
- **网络与存储**：Dio、Hive (`hive_ce`)、`flutter_secure_storage`、`shared_preferences`
- **特色能力**：`curriculum`、`flutter_map`、`home_widget`、`flutter_local_notifications`

## 参与贡献

欢迎提交 Issue 反馈问题或建议，也欢迎通过 Pull Request 参与共建：

1. Fork 本仓库并创建你的特性分支（`git checkout -b feat/your-feature`）。
2. 完成修改并通过 `flutter analyze` 与 `flutter test` 检查。
3. 提交更改并向主分支发起 Pull Request。

遇到使用疑问或想了解我们的其他项目，也可以访问 [西建大 iOS Club 主页](https://iosclub.org)。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
