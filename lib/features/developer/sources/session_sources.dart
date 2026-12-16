import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_credentials.dart';
import 'package:ios_club_app/features/developer/sources/developer_source_utils.dart';

/// 会话与凭据数据源：会话上下文摘要和凭据存在状态（绝不含凭据原文）。
List<DeveloperDataSource> buildSessionSources({
  DeveloperCredentialReader? credentialReader,
}) {
  final reader = credentialReader ?? const DeveloperCredentialReader();
  return <DeveloperDataSource>[
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'session.auth',
        section: DeveloperSection.session,
        titleKey: 'developerSourceAuth',
        location: 'AuthSessionGuard / LoginModeService / Prefs USER_DATA key',
        readApi:
            'DeveloperCollectionContext.capture() + epoch/school/loginMode',
        sensitivity: DeveloperSensitivity.personal,
        sideEffectNotes: '只读取当前会话上下文与登录模式，不刷新 Token、不发起网络请求。',
      ),
      handler: (context) async => DeveloperRawSourceResult(
        status: DeveloperReadStatus.success,
        entries: <DeveloperRawEntry>[
          DeveloperRawEntry(
            id: 'auth_context',
            name: 'Auth session context',
            key: 'auth_context',
            type: 'object',
            rawValue: <String, Object?>{
              'sessionEpoch': context.epoch,
              'loginMode': context.loginMode,
              'schoolKey': context.schoolKey,
              'hasStudentId':
                  context.studentId.isNotEmpty ||
                  context.persistedStudentId.isNotEmpty,
              if (context.studentId.isNotEmpty) 'studentId': context.studentId,
            },
            allowUnknownFields: true,
          ),
        ],
      ),
    ),
    DeveloperFunctionSource(
      descriptor: const DeveloperSourceDescriptor(
        id: 'session.credentials',
        section: DeveloperSection.session,
        titleKey: 'developerSourceCredentials',
        location:
            'flutter_secure_storage keychain + macOS fallback prefix + legacy prefs',
        readApi:
            'DeveloperCredentialReader.inspect + SecureStorageService.inspectReadOnly',
        sensitivity: DeveloperSensitivity.credential,
        sideEffectNotes: '仅检查存在状态与来源；不写入、不迁移 macOS 回退项；单项查看才按需只读读取。',
        platformNotes: '无安全存储实现的平台/测试环境可能报告读取失败而非崩溃。',
      ),
      handler: (_) async {
        final entries = <DeveloperRawEntry>[];
        for (final spec in DeveloperCredentialRegistry.specs) {
          try {
            final status = await reader.inspect(spec);
            entries.add(
              DeveloperRawEntry(
                id: spec.id,
                name: spec.label,
                key: 'credential_status',
                type: 'credential',
                rawValue: status.toMetadata(),
                status: status.readFailed
                    ? DeveloperReadStatus.failed
                    : status.contentStatus == 'empty'
                    ? DeveloperReadStatus.empty
                    : status.hasPresence
                    ? DeveloperReadStatus.success
                    : DeveloperReadStatus.notFound,
                sensitivity: DeveloperSensitivity.credential,
                credentialKey: spec.id,
                errorMessage: status.readFailed
                    ? 'Credential read failed'
                    : null,
                allowUnknownFields: true,
              ),
            );
          } catch (error) {
            entries.add(
              DeveloperRawEntry(
                id: spec.id,
                name: spec.label,
                key: 'credential_status',
                type: 'credential',
                rawValue: <String, Object?>{
                  'credentialId': spec.id,
                  'configured': false,
                  'sources': const <String>[],
                  'readFailed': true,
                },
                status: DeveloperReadStatus.failed,
                sensitivity: DeveloperSensitivity.credential,
                credentialKey: spec.id,
                errorMessage: 'Credential read failed: ${error.runtimeType}',
                allowUnknownFields: true,
              ),
            );
          }
        }
        return DeveloperRawSourceResult(
          status: entries.isEmpty
              ? DeveloperReadStatus.empty
              : DeveloperReadStatus.success,
          entries: entries,
        );
      },
    ),
  ];
}
