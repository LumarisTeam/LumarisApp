import 'dart:io';

import 'package:ios_club_app/core/utils/error_logger.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_app_info.dart';
import 'package:ios_club_app/features/developer/services/developer_credentials.dart';
import 'package:ios_club_app/features/developer/sources/business_sources.dart';
import 'package:ios_club_app/features/developer/sources/log_sources.dart';
import 'package:ios_club_app/features/developer/sources/overview_sources.dart';
import 'package:ios_club_app/features/developer/sources/runtime_sources.dart';
import 'package:ios_club_app/features/developer/sources/session_sources.dart';
import 'package:ios_club_app/features/developer/sources/storage_sources.dart';
import 'package:ios_club_app/features/developer/sources/system_sources.dart';

/// 构建默认注册的全部开发者模式数据源（覆盖概览/业务/运行时/存储/会话/系统/日志）。
///
/// 可选注入参数供测试替换平台相关读取器；所有来源默认保持只读。
List<DeveloperDataSource> buildDefaultDeveloperSources({
  Future<DeveloperAppInfo> Function()? appInfoLoader,
  DeveloperCredentialReader? credentialReader,
  Future<Directory> Function()? documentsDirectoryResolver,
  Future<Directory> Function()? supportDirectoryResolver,
  Future<Directory> Function()? tempDirectoryResolver,
  Future<List<String>> Function()? widgetDataKeysLoader,
  Future<ErrorLogPreview> Function({int maxBytes})? logPreviewLoader,
  List<DeveloperDataSource> extraSources = const <DeveloperDataSource>[],
}) {
  final sources = <DeveloperDataSource>[
    ...buildOverviewSources(appInfoLoader: appInfoLoader),
    ...buildBusinessSources(),
    ...buildRuntimeSources(),
    ...buildStorageSources(),
    ...buildSessionSources(credentialReader: credentialReader),
    ...buildSystemSources(
      documentsDirectoryResolver: documentsDirectoryResolver,
      supportDirectoryResolver: supportDirectoryResolver,
      tempDirectoryResolver: tempDirectoryResolver,
      widgetDataKeysLoader: widgetDataKeysLoader,
    ),
    ...buildLogSources(previewLoader: logPreviewLoader),
    ...extraSources,
  ];
  final seen = <String>{};
  for (final source in sources) {
    final id = source.descriptor.id;
    if (!seen.add(id)) {
      throw StateError('Duplicate developer data source id: $id');
    }
  }
  return List<DeveloperDataSource>.unmodifiable(sources);
}
