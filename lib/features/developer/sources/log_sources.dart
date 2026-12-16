import 'package:ios_club_app/core/utils/error_logger.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/sources/developer_source_utils.dart';

/// 日志数据源：接入既有 ErrorLogger 日志尾部的脱敏预览。
List<DeveloperDataSource> buildLogSources({
  Future<ErrorLogPreview> Function({int maxBytes})? previewLoader,
}) {
  final loader =
      previewLoader ??
      ({int maxBytes = 32768}) => ErrorLogger.previewLogs(maxBytes: maxBytes);

  return <DeveloperDataSource>[
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'logs.error_log',
        section: DeveloperSection.logs,
        titleKey: 'developerSourceErrorLog',
        location: 'Application documents/app_errors.log (tail preview)',
        readApi: 'ErrorLogger.previewLogs(maxBytes: 32768)',
        sensitivity: DeveloperSensitivity.personal,
        sideEffectNotes: '只读取日志文件尾部有上限字节；不初始化日志文件、不清空、不写入日志。日志文本统一脱敏。',
        platformNotes: '日志文件仅包含 release 模式下已落盘的历史错误，范围与时间以文件为准。',
      ),
      handler: (_) async {
        try {
          final preview = await loader(
            maxBytes: DeveloperCollectionLimits.maxLogBytes,
          );
          final entry = DeveloperRawEntry(
            id: 'error_log',
            name: 'Error log tail preview',
            key: 'app_errors.log',
            type: 'text',
            rawValue: <String, Object?>{
              'path': preview.path,
              'exists': preview.exists,
              'sizeBytes': preview.sizeBytes,
              'readBytes': preview.readBytes,
              'truncated': preview.truncated,
              'content': preview.content,
            },
            status: preview.exists
                ? DeveloperReadStatus.success
                : DeveloperReadStatus.notFound,
            truncated: preview.truncated,
            originalSize: preview.exists ? preview.sizeBytes : null,
            allowUnknownFields: true,
          );
          return DeveloperRawSourceResult(
            status: entry.status,
            entries: <DeveloperRawEntry>[entry],
          );
        } catch (error) {
          return DeveloperRawSourceResult(
            status: DeveloperReadStatus.failed,
            message: 'Read failed: ${error.runtimeType}',
          );
        }
      },
    ),
  ];
}
