import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/developer_mode_store.dart';

String developerSectionTitle(AppLocalizations l10n, DeveloperSection section) {
  return switch (section) {
    DeveloperSection.overview => l10n.developerSectionOverview,
    DeveloperSection.business => l10n.developerSectionBusiness,
    DeveloperSection.runtime => l10n.developerSectionRuntime,
    DeveloperSection.storage => l10n.developerSectionStorage,
    DeveloperSection.session => l10n.developerSectionSession,
    DeveloperSection.system => l10n.developerSectionSystem,
    DeveloperSection.logs => l10n.developerSectionLogs,
  };
}

String developerSourceTitle(
  AppLocalizations l10n,
  DeveloperSourceDescriptor descriptor,
) {
  return switch (descriptor.titleKey) {
    'developerSourceAppInfo' => l10n.developerSourceAppInfo,
    'developerSourceUserProfile' => l10n.developerSourceUserProfile,
    'developerSourceCourses' => l10n.developerSourceCourses,
    'developerSourceCoursesLegacy' => l10n.developerSourceCoursesLegacy,
    'developerSourceIgnoreCourses' => l10n.developerSourceIgnoreCourses,
    'developerSourceCustomCourses' => l10n.developerSourceCustomCourses,
    'developerSourceGuestCourses' => l10n.developerSourceGuestCourses,
    'developerSourceWarehouseImport' => l10n.developerSourceWarehouseImport,
    'developerSourceSemester' => l10n.developerSourceSemester,
    'developerSourceTimeInfo' => l10n.developerSourceTimeInfo,
    'developerSourceScheduleTime' => l10n.developerSourceScheduleTime,
    'developerSourceScores' => l10n.developerSourceScores,
    'developerSourceScoresLegacy' => l10n.developerSourceScoresLegacy,
    'developerSourceExams' => l10n.developerSourceExams,
    'developerSourceInfo' => l10n.developerSourceInfo,
    'developerSourceProgram' => l10n.developerSourceProgram,
    'developerSourceBus' => l10n.developerSourceBus,
    'developerSourceElectricity' => l10n.developerSourceElectricity,
    'developerSourceElectricityPrefs' => l10n.developerSourceElectricityPrefs,
    'developerSourcePayment' => l10n.developerSourcePayment,
    'developerSourceMap' => l10n.developerSourceMap,
    'developerSourceStores' => l10n.developerSourceStores,
    'developerSourceStaticCaches' => l10n.developerSourceStaticCaches,
    'developerSourceWarehouseRepo' => l10n.developerSourceWarehouseRepo,
    'developerSourcePrefs' => l10n.developerSourcePrefs,
    'developerSourceHiveBoxes' => l10n.developerSourceHiveBoxes,
    'developerSourceRequestCache' => l10n.developerSourceRequestCache,
    'developerSourceAuth' => l10n.developerSourceAuth,
    'developerSourceCredentials' => l10n.developerSourceCredentials,
    'developerSourceNotifications' => l10n.developerSourceNotifications,
    'developerSourceWidget' => l10n.developerSourceWidget,
    'developerSourceSchoolConfig' => l10n.developerSourceSchoolConfig,
    'developerSourceWarehouseFiles' => l10n.developerSourceWarehouseFiles,
    'developerSourceFiles' => l10n.developerSourceFiles,
    'developerSourceErrorLog' => l10n.developerSourceErrorLog,
    _ => descriptor.titleKey,
  };
}

String developerStatusLabel(AppLocalizations l10n, DeveloperReadStatus status) {
  return switch (status) {
    DeveloperReadStatus.success => l10n.developerStatusSuccess,
    DeveloperReadStatus.empty => l10n.developerStatusEmpty,
    DeveloperReadStatus.notLoaded => l10n.developerStatusNotLoaded,
    DeveloperReadStatus.notFound => l10n.developerStatusNotFound,
    DeveloperReadStatus.failed => l10n.developerStatusFailed,
    DeveloperReadStatus.unsupported => l10n.developerStatusUnsupported,
  };
}

String developerSensitivityLabel(
  AppLocalizations l10n,
  DeveloperSensitivity sensitivity,
) {
  return switch (sensitivity) {
    DeveloperSensitivity.public => l10n.developerSensitivityPublic,
    DeveloperSensitivity.personal => l10n.developerSensitivityPersonal,
    DeveloperSensitivity.credential => l10n.developerSensitivityCredential,
  };
}

IconData developerStatusIcon(DeveloperReadStatus status) {
  return switch (status) {
    DeveloperReadStatus.success => CupertinoIcons.check_mark_circled_solid,
    DeveloperReadStatus.empty => CupertinoIcons.circle,
    DeveloperReadStatus.notLoaded => CupertinoIcons.pause_circle,
    DeveloperReadStatus.notFound => CupertinoIcons.question_circle,
    DeveloperReadStatus.failed => CupertinoIcons.exclamationmark_triangle_fill,
    DeveloperReadStatus.unsupported => CupertinoIcons.nosign,
  };
}

IconData developerSectionIcon(DeveloperSection section) {
  return switch (section) {
    DeveloperSection.overview => CupertinoIcons.info_circle,
    DeveloperSection.business => CupertinoIcons.briefcase,
    DeveloperSection.runtime => CupertinoIcons.gear_alt,
    DeveloperSection.storage => CupertinoIcons.archivebox,
    DeveloperSection.session =>
      CupertinoIcons.person_crop_circle_badge_checkmark,
    DeveloperSection.system => CupertinoIcons.device_phone_portrait,
    DeveloperSection.logs => CupertinoIcons.doc_text,
  };
}

String formatDeveloperTimestamp(DateTime? value) {
  if (value == null) return '—';
  final local = value.toLocal();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

int developerEntrySizeBytes(DeveloperDataEntry entry) {
  if (entry.sizeBytes > 0) return entry.sizeBytes;
  final value = entry.value;
  if (value is String) return value.length;
  if (value is List) return value.length;
  if (value is Map) return value.length;
  return 0;
}

/// 页面与路由双重保护：关闭开发者模式后立即退出开发者页面。
class DeveloperAccessGuard extends ConsumerStatefulWidget {
  const DeveloperAccessGuard({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DeveloperAccessGuard> createState() =>
      _DeveloperAccessGuardState();
}

class _DeveloperAccessGuardState extends ConsumerState<DeveloperAccessGuard> {
  bool _redirectScheduled = false;

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(
      developerModeStoreProvider.select((state) => state.enabled),
    );
    if (!enabled) {
      if (!_redirectScheduled) {
        _redirectScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _redirectScheduled = false;
          if (!mounted) return;
          AppRouter.go(AppRoutes.about);
        });
      }
      return const SizedBox.shrink();
    }
    return widget.child;
  }
}
