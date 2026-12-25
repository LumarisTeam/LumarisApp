import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/features/developer/services/developer_redactor.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/auth_state_notifier.dart';
import 'package:ios_club_app/state/bus_page_notifier.dart';
import 'package:ios_club_app/state/bus_tile_store.dart';
import 'package:ios_club_app/state/course_store.dart';
import 'package:ios_club_app/state/electricity_store.dart';
import 'package:ios_club_app/state/map_notifier.dart';
import 'package:ios_club_app/state/map_state.dart';
import 'package:ios_club_app/state/payment_store.dart';
import 'package:ios_club_app/state/program_page_notifier.dart';
import 'package:ios_club_app/state/schedule_store.dart';
import 'package:ios_club_app/state/schedule_style_store.dart';
import 'package:ios_club_app/state/school_store.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/tile_edit_notifier.dart';
import 'package:ios_club_app/state/user_store.dart';

/// 已观察到的 Store 状态快照条目。
class DeveloperObservedStore {
  const DeveloperObservedStore({
    required this.key,
    required this.title,
    required this.value,
    required this.observedAt,
    this.serializedState,
  });

  final String key;
  final String title;
  final Object? value;
  final DateTime observedAt;
  final Map<String, Object?>? serializedState;

  Map<String, Object?> toJson() => <String, Object?>{
    'store': key,
    'title': title,
    'observedAt': observedAt.toIso8601String(),
    'state': serializedState ?? _serializeState(key, value),
  };
}

Map<String, Object?> _serializeState(String key, Object? value) {
  if (value is Map && value['failed'] == true) {
    return <String, Object?>{
      'failed': true,
      'errorType': value['errorType']?.toString(),
    };
  }
  try {
    final serialized = _serializeStateRaw(key, value);
    final redacted = DeveloperRedactor().redactEntry(
      rawValue: serialized,
      allowUnknownFields: true,
    );
    final redactedValue = redacted.value;
    if (redactedValue is Map) {
      return Map<String, Object?>.unmodifiable(
        redactedValue.map((key, item) => MapEntry(key.toString(), item)),
      );
    }
  } catch (_) {
    // 摘要序列化失败时退回不含原始值的占位摘要。
  }
  return <String, Object?>{'store': key};
}

Map<String, Object?> _serializeStateRaw(String key, Object? value) {
  switch (key) {
    case 'schedule':
      final state = value! as ScheduleState;
      final allCourseCount = state.allCourses.fold<int>(
        0,
        (sum, bucket) => sum + bucket.length,
      );
      final currentCourses =
          state.currentWeek >= 0 && state.currentWeek < state.allCourses.length
          ? state.allCourses[state.currentWeek]
          : const [];
      return <String, Object?>{
        'isLoading': state.isLoading,
        'maxWeek': state.maxWeek,
        'currentWeek': state.currentWeek,
        'currentPage': state.currentPage,
        'height': state.height,
        'isYanTa': state.isYanTa,
        'showTomorrow': state.showTomorrow,
        'weekNow': state.weekNow,
        'courseBuckets': state.allCourses.length,
        'allCoursesCount': allCourseCount,
        'currentCourses': currentCourses
            .map((course) => course.toJson())
            .toList(growable: false),
      };
    case 'course':
      final state = value! as CourseState;
      return <String, Object?>{
        'courseCount': state.courses.length,
        'courses': state.courses
            .map((course) => course.toJson())
            .toList(growable: false),
        'ignoreCourses': state.ignoreCourses,
      };
    case 'user':
      final state = value! as UserState;
      return <String, Object?>{
        'isLogin': state.isLogin,
        'userData': state.userData?.toJson(),
      };
    case 'settings':
      final state = value! as SettingsState;
      return <String, Object?>{
        'isRemind': state.isRemind,
        'remindTime': state.remindTime,
        'isShowTomorrow': state.isShowTomorrow,
        'pageIndex': state.pageIndex,
        'enableHapticFeedback': state.enableHapticFeedback,
        'liquidGlass': state.liquidGlass,
        'updateIgnored': state.updateIgnored,
        'fontFamily': state.fontFamily,
        'showCourseGrid': state.showCourseGrid,
        'themeMode': state.themeMode.name,
        'themeColor': state.themeColor.name,
        'localeCode': state.localeCode.name,
        'scheduleBackground': state.scheduleBackground,
        'customBackgroundImage': state.customBackgroundImage,
        'customBackgroundIsDark': state.customBackgroundIsDark,
        'customBackgroundImageLight': state.customBackgroundImageLight,
        'customBackgroundImageDark': state.customBackgroundImageDark,
        'customBackgroundIsDarkLight': state.customBackgroundIsDarkLight,
        'customBackgroundIsDarkDark': state.customBackgroundIsDarkDark,
        'schoolId': state.schoolId,
        'hasAcceptedAgreement': state.hasAcceptedAgreement,
      };
    case 'school':
      final state = value! as SchoolStoreState;
      return <String, Object?>{
        'isLoading': state.isLoading,
        'errorMessage': state.errorMessage.isEmpty ? null : state.errorMessage,
        'school': state.school?.toJson(),
      };
    case 'electricity':
      final state = value! as ElectricityState;
      return <String, Object?>{
        'isLoading': state.isLoading,
        'hasData': state.hasData,
        'hasConfiguredSource': state.hasConfiguredSource,
        'sourceError': state.sourceError?.name,
        'electricity': state.electricity,
        'tiles': state.tiles,
        'weeklyData': state.weeklyData
            .map((item) => item.toJson())
            .toList(growable: false),
      };
    case 'payment':
      final state = value! as PaymentState;
      return <String, Object?>{
        'isLoading': state.isLoading,
        'hasData': state.hasData,
        'errorMessage': state.errorMessage.isEmpty ? null : state.errorMessage,
        'records': state.records
            .map((record) => record.toJson())
            .toList(growable: false),
        'totalRecharge': state.totalRecharge,
        'isShowTile': state.isShowTile,
        'openQrCodeFromTile': state.openQrCodeFromTile,
        'password': state.password.isEmpty
            ? ''
            : DeveloperRedactor.credentialMask,
      };
    case 'busTile':
      final state = value! as BusTileState;
      return <String, Object?>{
        'isLoading': state.isLoading,
        'busCount': state.busCount,
      };
    case 'tileEdit':
      final state = value! as TileEditState;
      return <String, Object?>{
        'isEditMode': state.isEditMode,
        'isLoading': state.isLoading,
        'config': state.config.toJson(),
      };
    case 'busPage':
      final state = value! as BusPageState;
      return <String, Object?>{
        'selectedDate': state.selectedDate,
        'selectedCampus': state.selectedCampus,
        'campusOptions': state.campusOptions,
        'busData': state.busData
            .map((item) => item.toJson())
            .toList(growable: false),
        'todayBusData': state.todayBusData
            .map((item) => item.toJson())
            .toList(growable: false),
        'isLoading': state.isLoading,
        'errorMessage': state.errorMessage.isEmpty ? null : state.errorMessage,
        'isShowBus': state.isShowBus,
        'tiles': state.tiles,
      };
    case 'program':
      final state = value! as ProgramState;
      return <String, Object?>{
        'programs': state.programs
            .map((program) => program.toJson())
            .toList(growable: false),
        'isLoading': state.isLoading,
        'isError': state.isError,
        'errorMessage': state.errorMessage.isEmpty ? null : state.errorMessage,
      };
    case 'map':
      final state = value! as MapState;
      return <String, Object?>{
        'currentLocation': state.currentLocation == null
            ? null
            : <String, Object?>{
                'latitude': state.currentLocation!.latitude,
                'longitude': state.currentLocation!.longitude,
              },
        'isLoadingLocation': state.isLoadingLocation,
        'isLoadingPOIs': state.isLoadingPOIs,
        'poiCount': state.campusPOIs.length,
        'campusPOIs': state.campusPOIs
            .map(
              (poi) => <String, Object?>{
                'name': poi.name,
                'description': poi.description,
                'latitude': poi.position.latitude,
                'longitude': poi.position.longitude,
              },
            )
            .toList(growable: false),
        'searchQuery': state.searchQuery,
      };
    case 'scheduleStyle':
      final state = value! as ScheduleStyleState;
      return <String, Object?>{
        'headerHeight': state.headerHeight,
        'hideSectionTime': state.hideSectionTime,
        'hideDateUnderDay': state.hideDateUnderDay,
        'timeColumnWidth': state.timeColumnWidth,
        'showStartTime': state.showStartTime,
        'hideLocation': state.hideLocation,
        'pageTextColor': state.pageTextColor,
        'courseTextColor': state.courseTextColor,
        'hideTeacher': state.hideTeacher,
        'centerHorizontally': state.centerHorizontally,
        'centerVertically': state.centerVertically,
        'borderStyle': state.borderStyle.name,
        'fontScale': state.fontScale,
        'cornerRadius': state.cornerRadius,
        'innerPadding': state.innerPadding,
        'outerPadding': state.outerPadding,
        'opacity': state.opacity,
        'lightColorPoolThemeId': state.lightColorPoolThemeId,
        'darkColorPoolThemeId': state.darkColorPoolThemeId,
        'customColorPoolThemes': state.customColorPoolThemes.map(
          (key, theme) => MapEntry(key, <String, Object?>{
            'name': theme.name,
            'colors': theme.colors,
          }),
        ),
        'courseColorOverrides': state.courseColorOverrides,
      };
    case 'authState':
      final state = value! as AuthStateView;
      return <String, Object?>{
        'authState': state.authState.name,
        'relogMessage': state.relogMessage.isEmpty ? null : state.relogMessage,
      };
    default:
      return <String, Object?>{'store': key};
  }
}

class _TrackedStoreSpec {
  const _TrackedStoreSpec(this.key, this.title);

  final String key;
  final String title;
}

/// 被动记录已初始化 Store 状态，不读取 Provider、不触发加载副作用。
class DeveloperProviderObservation {
  DeveloperProviderObservation._() {
    AuthSessionGuard.revision.addListener(clear);
  }

  static final DeveloperProviderObservation instance =
      DeveloperProviderObservation._();

  static final Map<Object, _TrackedStoreSpec>
  _specs = <Object, _TrackedStoreSpec>{
    scheduleStoreProvider: const _TrackedStoreSpec('schedule', 'scheduleStore'),
    courseStoreProvider: const _TrackedStoreSpec('course', 'courseStore'),
    userStoreProvider: const _TrackedStoreSpec('user', 'userStore'),
    settingsStoreProvider: const _TrackedStoreSpec('settings', 'settingsStore'),
    schoolStoreProvider: const _TrackedStoreSpec('school', 'schoolStore'),
    electricityStoreProvider: const _TrackedStoreSpec(
      'electricity',
      'electricityStore',
    ),
    paymentStoreProvider: const _TrackedStoreSpec('payment', 'paymentStore'),
    busTileStoreProvider: const _TrackedStoreSpec('busTile', 'busTileStore'),
    tileEditControllerProvider: const _TrackedStoreSpec(
      'tileEdit',
      'tileEditController',
    ),
    busControllerProvider: const _TrackedStoreSpec('busPage', 'busController'),
    programControllerProvider: const _TrackedStoreSpec(
      'program',
      'programController',
    ),
    mapNotifierProvider: const _TrackedStoreSpec('map', 'mapNotifier'),
    scheduleStyleStoreProvider: const _TrackedStoreSpec(
      'scheduleStyle',
      'scheduleStyleStore',
    ),
    authStateNotifierProvider: const _TrackedStoreSpec(
      'authState',
      'authStateNotifier',
    ),
  };

  static List<String> get trackedStoreOrder =>
      _specs.values.map((spec) => spec.key).toList(growable: false);

  final Map<String, Map<String, Object?>> _states =
      <String, Map<String, Object?>>{};
  final Map<String, DateTime> _observedAt = <String, DateTime>{};
  final Map<String, String> _failures = <String, String>{};

  void onProvider(Object provider, Object? value) {
    final spec = _specs[provider];
    if (spec == null) return;
    _states[spec.key] = _serializeState(spec.key, value);
    _failures.remove(spec.key);
    _observedAt[spec.key] = DateTime.now();
  }

  void onProviderFailed(Object provider, Object error) {
    final spec = _specs[provider];
    if (spec == null) return;
    _states.remove(spec.key);
    _failures[spec.key] = error.runtimeType.toString();
    _observedAt[spec.key] = DateTime.now();
  }

  void onProviderDisposed(Object provider) {
    final spec = _specs[provider];
    if (spec == null) return;
    _states.remove(spec.key);
    _observedAt.remove(spec.key);
    _failures.remove(spec.key);
  }

  bool hasAnyObservedState() => _states.isNotEmpty || _failures.isNotEmpty;

  List<DeveloperObservedStore> snapshotObservedStores() {
    final result = <DeveloperObservedStore>[];
    for (final spec in _specs.values) {
      if (_states.containsKey(spec.key)) {
        final state = _states[spec.key]!;
        result.add(
          DeveloperObservedStore(
            key: spec.key,
            title: spec.title,
            value: state,
            observedAt: _observedAt[spec.key] ?? DateTime.now(),
            serializedState: state,
          ),
        );
      } else if (_failures.containsKey(spec.key)) {
        final failure = <String, Object?>{
          'failed': true,
          'errorType': _failures[spec.key],
        };
        result.add(
          DeveloperObservedStore(
            key: spec.key,
            title: spec.title,
            value: failure,
            observedAt: _observedAt[spec.key] ?? DateTime.now(),
            serializedState: failure,
          ),
        );
      }
    }
    return result;
  }

  void clear() {
    _states.clear();
    _observedAt.clear();
    _failures.clear();
  }
}

/// 挂载到 ProviderContainer 的观察者：只记录已登记 Store 的状态。
class DeveloperStateObserver extends ProviderObserver {
  DeveloperStateObserver([DeveloperProviderObservation? observation])
    : _observation = observation ?? DeveloperProviderObservation.instance;

  final DeveloperProviderObservation _observation;

  @override
  void didAddProvider(
    ProviderBase<Object?> provider,
    Object? value,
    ProviderContainer container,
  ) {
    _observation.onProvider(provider, value);
  }

  @override
  void didUpdateProvider(
    ProviderBase<Object?> provider,
    Object? previousValue,
    Object? newValue,
    ProviderContainer container,
  ) {
    _observation.onProvider(provider, newValue);
  }

  @override
  void providerDidFail(
    ProviderBase<Object?> provider,
    Object error,
    StackTrace stackTrace,
    ProviderContainer container,
  ) {
    _observation.onProviderFailed(provider, error);
  }

  @override
  void didDisposeProvider(
    ProviderBase<Object?> provider,
    ProviderContainer container,
  ) {
    _observation.onProviderDisposed(provider);
  }
}
