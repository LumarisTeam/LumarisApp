# 鸿蒙安全存储入口

此目录仅通过 `ohos/flutter_overrides.yaml` 在鸿蒙开发时启用。
它将现有 `package:flutter_secure_storage/flutter_secure_storage.dart` 导入
转发给 CPF-Flutter 的鸿蒙安全存储实现；标准平台仍使用 pub.dev 原包。

上游：https://gitcode.com/CPF-Flutter/fluttertpc_flutter_secure_storage
固定提交：`79fefc87cdd24da6a2e109857c6910782d192b9b`。

该提交提供与应用所用 API 兼容的 `FlutterSecureStorage`、`MacOsOptions` 等
类型，并在鸿蒙上选择 OHOS 配置和原生加密存储，不将凭据降级到普通偏好存储。
此目录不复制上游源代码。
