import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// 应用信息读取结果（只读本地包信息与平台）。
class DeveloperAppInfo {
  const DeveloperAppInfo({
    this.appName,
    this.version,
    this.buildNumber,
    required this.platform,
    this.error,
  });

  final String? appName;
  final String? version;
  final String? buildNumber;
  final String platform;
  final String? error;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': appName,
    'version': version,
    'buildNumber': buildNumber,
    'platform': platform,
  };
}

String developerPlatformName() {
  if (kIsWeb) return 'web';
  try {
    return Platform.operatingSystem;
  } catch (_) {
    return 'unknown';
  }
}

Future<DeveloperAppInfo> loadDeveloperAppInfo() async {
  final platform = developerPlatformName();
  try {
    final packageInfo = await PackageInfo.fromPlatform();
    return DeveloperAppInfo(
      appName: packageInfo.appName,
      version: packageInfo.version,
      buildNumber: packageInfo.buildNumber,
      platform: platform,
    );
  } catch (error) {
    return DeveloperAppInfo(
      platform: platform,
      error: error.runtimeType.toString(),
    );
  }
}
