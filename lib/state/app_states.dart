import 'package:material_ui/material_ui.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/education/models/electric_data.dart';
import 'package:ios_club_app/core/models/tile_configuration.dart';
import 'package:ios_club_app/features/education/models/bus_model.dart';
import 'package:ios_club_app/features/education/models/classroom_models.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/models/payment_model.dart';
import 'package:ios_club_app/features/education/models/plan_course.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/core/services/app_locale_service.dart';
import 'package:ios_club_app/state/schedule_color_themes.dart';
import '../features/education/services/electricity_service.dart';
import '../ui/theme/app_theme_color.dart';

part 'app_states.freezed.dart';

enum AuthState { normal, relogging, relogSuccess, relogFailed }

/// 课表课程块的边框样式。
enum ScheduleBorderStyle { none, solid, dashed }

/// 课表浅色模式默认颜色池：Lumaris 旧版按课程名生成颜色时的预览色板。
///
/// 浅/深色池仍分开存储活动主题，分别可编辑；两者默认均为 Lumaris。
const List<Color> scheduleDefaultLightColorPool =
    ScheduleColorThemeCatalog.lumarisPreviewColors;

/// 课表深色模式默认颜色池：Lumaris 旧版按课程名生成颜色时的预览色板。
const List<Color> scheduleDefaultDarkColorPool =
    ScheduleColorThemeCatalog.lumarisPreviewColors;

/// 浅色池默认主题（Lumaris）。
const String scheduleDefaultLightThemeId = ScheduleColorThemeCatalog.lumarisId;

/// 深色池默认主题（Lumaris）。
const String scheduleDefaultDarkThemeId = ScheduleColorThemeCatalog.lumarisId;

/// 课表个性化样式。
///
/// 只承载纯外观字段；壁纸、网格线开关和格子高度分别由
/// SettingsStore / ScheduleStore 管理。颜色池本身由活动主题派生，
/// 避免颜色列表与主题 ID 出现两份数据源。
@freezed
abstract class ScheduleStyleState with _$ScheduleStyleState {
  const ScheduleStyleState._();

  const factory ScheduleStyleState({
    @Default(45.0) double headerHeight,
    @Default(false) bool hideSectionTime,
    @Default(false) bool hideDateUnderDay,
    @Default(45.0) double timeColumnWidth,
    @Default(false) bool showStartTime,
    @Default(false) bool hideLocation,
    Color? pageTextColor,
    Color? courseTextColor,
    @Default(false) bool hideTeacher,
    @Default(false) bool centerHorizontally,
    @Default(false) bool centerVertically,
    @Default(ScheduleBorderStyle.none) ScheduleBorderStyle borderStyle,
    @Default(1.0) double fontScale,
    @Default(8.0) double cornerRadius,
    @Default(4.0) double innerPadding,
    @Default(2.0) double outerPadding,
    @Default(1.0) double opacity,
    @Default(scheduleDefaultLightThemeId) String lightColorPoolThemeId,
    @Default(scheduleDefaultDarkThemeId) String darkColorPoolThemeId,
    @Default(<String, ScheduleColorTheme>{})
    Map<String, ScheduleColorTheme> customColorPoolThemes,
    @Default(<String, Color>{}) Map<String, Color> courseColorOverrides,
  }) = _ScheduleStyleState;

  List<Color> get lightColorPool => ScheduleColorThemeCatalog.resolvePool(
    themeId: lightColorPoolThemeId,
    customThemes: customColorPoolThemes,
  );

  List<Color> get darkColorPool => ScheduleColorThemeCatalog.resolvePool(
    themeId: darkColorPoolThemeId,
    customThemes: customColorPoolThemes,
  );
}

@freezed
abstract class SettingsState with _$SettingsState {
  const factory SettingsState({
    @Default(false) bool isRemind,
    @Default(15) int remindTime,
    @Default(false) bool isShowTomorrow,
    @Default(0) int pageIndex,
    @Default(false) bool enableHapticFeedback,
    @Default(true) bool liquidGlass,
    @Default(false) bool updateIgnored,
    @Default('') String fontFamily,
    @Default(false) bool showCourseGrid,
    @Default(ThemeMode.system) ThemeMode themeMode,
    @Default(AppThemeColor.blue) AppThemeColor themeColor,
    @Default(AppLocaleCode.system) AppLocaleCode localeCode,
    @Default('') String scheduleBackground,
    @Default('') String customBackgroundImage,
    bool? customBackgroundIsDark,
    @Default('') String customBackgroundImageLight,
    @Default('') String customBackgroundImageDark,
    bool? customBackgroundIsDarkLight,
    bool? customBackgroundIsDarkDark,
    @Default(School.defaultCode) String schoolId,
    @Default(false) bool hasAcceptedAgreement,
  }) = _SettingsState;
}

@freezed
abstract class UserState with _$UserState {
  const factory UserState({@Default(false) bool isLogin, UserData? userData}) =
      _UserState;
}

@freezed
abstract class CourseState with _$CourseState {
  const factory CourseState({
    @Default(<CourseModel>[]) List<CourseModel> courses,
    @Default(<String>[]) List<String> ignoreCourses,
  }) = _CourseState;
}

/// 课表刷新失败的类型，不携带账号、地址等请求细节。
enum ScheduleRefreshError { network, timeout, auth, server, unknown }

/// 一次课表刷新的结果。
@freezed
abstract class ScheduleRefreshResult with _$ScheduleRefreshResult {
  const factory ScheduleRefreshResult({
    /// 失败类型；为 null 表示课程来自服务器。
    ScheduleRefreshError? error,

    /// 服务器返回的课程数；失败时为 0，不计入本地缓存。
    @Default(0) int courseCount,
  }) = _ScheduleRefreshResult;
}

@freezed
abstract class ScheduleState with _$ScheduleState {
  const factory ScheduleState({
    @Default(<List<CourseModel>>[]) List<List<CourseModel>> allCourses,
    @Default(true) bool isLoading,
    @Default(0) int maxWeek,
    @Default(0) int currentWeek,
    @Default(0) int currentPage,
    @Default(55.0) double height,
    @Default(false) bool isYanTa,
    @Default(false) bool showTomorrow,
    @Default(0) int weekNow,

    /// 最近一次刷新的结果；尚未刷新、刷新中或结果已作废时为 null。
    ScheduleRefreshResult? lastRefresh,
  }) = _ScheduleState;
}

@freezed
abstract class ElectricityState with _$ElectricityState {
  const factory ElectricityState({
    @Default(true) bool isLoading,
    @Default(false) bool hasData,
    @Default(false) bool hasConfiguredSource,
    ElectricitySourceError? sourceError,
    @Default(0.0) double electricity,
    @Default(<String>[]) List<String> tiles,
    @Default(<ElectricData>[]) List<ElectricData> weeklyData,
  }) = _ElectricityState;
}

@freezed
abstract class PaymentState with _$PaymentState {
  const factory PaymentState({
    @Default(true) bool isLoading,
    @Default(false) bool hasData,
    @Default('') String errorMessage,
    @Default(<PaymentModel>[]) List<PaymentModel> records,
    @Default(0.0) double totalRecharge,
    @Default(false) bool isShowTile,
    @Default(false) bool openQrCodeFromTile,
    @Default('') String password,
  }) = _PaymentState;
}

@freezed
abstract class BusTileState with _$BusTileState {
  const factory BusTileState({
    @Default(true) bool isLoading,
    @Default(0) int busCount,
  }) = _BusTileState;
}

@freezed
abstract class TileEditState with _$TileEditState {
  const factory TileEditState({
    @Default(false) bool isEditMode,
    required TileConfigurationList config,
    @Default(false) bool isLoading,
  }) = _TileEditState;
}

@freezed
abstract class AuthStateView with _$AuthStateView {
  const factory AuthStateView({
    @Default(AuthState.normal) AuthState authState,
    @Default('') String relogMessage,
  }) = _AuthStateView;
}

@freezed
abstract class BaseStoreState with _$BaseStoreState {
  const factory BaseStoreState({
    @Default(false) bool isLoading,
    @Default('') String errorMessage,
  }) = _BaseStoreState;
}

@freezed
abstract class ProgramState with _$ProgramState {
  const factory ProgramState({
    @Default(<PlanCourseList>[]) List<PlanCourseList> programs,
    @Default(true) bool isLoading,
    @Default(false) bool isError,
    @Default('') String errorMessage,
  }) = _ProgramState;
}

@freezed
abstract class BusPageState with _$BusPageState {
  const factory BusPageState({
    @Default('') String selectedDate,
    @Default('') String selectedCampus,
    @Default(<String>[]) List<String> campusOptions,
    @Default(<BusItem>[]) List<BusItem> busData,
    @Default(<BusItem>[]) List<BusItem> todayBusData,
    @Default(false) bool isLoading,
    @Default('') String errorMessage,
    @Default(false) bool isShowBus,
    @Default(<String>[]) List<String> tiles,
  }) = _BusPageState;
}

/// 空教室查询页的瞬时状态。
///
/// 不做持久化，也不进 freezed 代码生成——项目锁定的 build_runner 2.4.13
/// 与当前 Dart SDK 不兼容，这里用手写不可变类避免动代码生成链。
class EmptyClassroomState {
  const EmptyClassroomState({
    this.campusId = 2,
    this.selectedDate = '',
    this.selectedBuildingId = 0,
    this.selectedRoomTypeId = 0,
    this.selectedUnits = const <String>[],
    this.minSeats = '',
    this.campuses = const <ClassroomOption>[],
    this.roomTypes = const <ClassroomOption>[],
    this.buildings = const <ClassroomOption>[],
    this.units = const <ClassroomUnit>[],
    this.results = const <FreeRoom>[],
    this.isLoadingFilters = false,
    this.isQuerying = false,
    this.hasQueried = false,
    this.authExpired = false,
    this.filterError = false,
    this.errorMessage = '',
  });

  /// 默认雁塔校区（id=2）：实测有教学楼与节次数据。
  final int campusId;
  final String selectedDate;

  /// 0 表示全部教学楼。
  final int selectedBuildingId;

  /// 0 表示全部类型。
  final int selectedRoomTypeId;
  final List<String> selectedUnits;
  final String minSeats;
  final List<ClassroomOption> campuses;
  final List<ClassroomOption> roomTypes;
  final List<ClassroomOption> buildings;
  final List<ClassroomUnit> units;
  final List<FreeRoom> results;
  final bool isLoadingFilters;
  final bool isQuerying;
  final bool hasQueried;
  final bool authExpired;

  /// 当前错误是否来自筛选条件加载（决定重试按钮重新拉筛选还是重新查询）。
  final bool filterError;
  final String errorMessage;

  EmptyClassroomState copyWith({
    int? campusId,
    String? selectedDate,
    int? selectedBuildingId,
    int? selectedRoomTypeId,
    List<String>? selectedUnits,
    String? minSeats,
    List<ClassroomOption>? campuses,
    List<ClassroomOption>? roomTypes,
    List<ClassroomOption>? buildings,
    List<ClassroomUnit>? units,
    List<FreeRoom>? results,
    bool? isLoadingFilters,
    bool? isQuerying,
    bool? hasQueried,
    bool? authExpired,
    bool? filterError,
    String? errorMessage,
  }) {
    return EmptyClassroomState(
      campusId: campusId ?? this.campusId,
      selectedDate: selectedDate ?? this.selectedDate,
      selectedBuildingId: selectedBuildingId ?? this.selectedBuildingId,
      selectedRoomTypeId: selectedRoomTypeId ?? this.selectedRoomTypeId,
      selectedUnits: selectedUnits ?? this.selectedUnits,
      minSeats: minSeats ?? this.minSeats,
      campuses: campuses ?? this.campuses,
      roomTypes: roomTypes ?? this.roomTypes,
      buildings: buildings ?? this.buildings,
      units: units ?? this.units,
      results: results ?? this.results,
      isLoadingFilters: isLoadingFilters ?? this.isLoadingFilters,
      isQuerying: isQuerying ?? this.isQuerying,
      hasQueried: hasQueried ?? this.hasQueried,
      authExpired: authExpired ?? this.authExpired,
      filterError: filterError ?? this.filterError,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

@freezed
abstract class SchoolStoreState with _$SchoolStoreState {
  const factory SchoolStoreState({
    @Default(false) bool isLoading,
    @Default('') String errorMessage,
    School? school,
  }) = _SchoolStoreState;
}
