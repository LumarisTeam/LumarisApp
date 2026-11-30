# 上游与本地补丁

来源：https://github.com/LumarisTeam/feedback_sdk
版本：0.1.0
提交：46547065f193d38bf6b691e1119b8d635082c16f

仅将 lib、pubspec.yaml、README.md 和分析配置纳入本地依赖。

本地修改：DeviceInfoHelper.collect 的平台 switch 将 fuchsia 分支改为 default 分支。
在鸿蒙等未适配平台上保留平台名称，并尽力采集应用版本，跳过设备信息原生调用；
其他平台继续使用原有的采集逻辑。使用 default 避免直接引用标准 Flutter
中不存在的 TargetPlatform.ohos。

公共入口保留库文档，移除不必要的库名称以通过当前 Flutter 的静态分析。

此补丁仅解决 Dart 编译兼容性，原生插件需另外配置鸿蒙实现。
