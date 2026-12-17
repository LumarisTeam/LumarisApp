import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/services/network_exception.dart';
import '../core/utils/app_logger.dart';
import '../core/utils/stale_request_guard.dart';
import '../features/education/apis/classroom_api.dart';
import '../features/education/models/classroom_models.dart';
import 'app_states.dart';

/// 空教室接口的仓库。单测通过 override 这个 provider 注入假实现。
final classroomRepositoryProvider = Provider<ClassroomRepository>(
  (ref) => ClassroomApi(),
);

/// 空教室查询页状态。
///
/// 用 autoDispose：离开页面即销毁，满足「不缓存表单和结果」的要求。
final emptyClassroomStoreProvider =
    NotifierProvider.autoDispose<EmptyClassroomNotifier, EmptyClassroomState>(
      EmptyClassroomNotifier.new,
    );

class EmptyClassroomNotifier extends AutoDisposeNotifier<EmptyClassroomState> {
  final StaleRequestGuard _filterGuard = StaleRequestGuard();
  final StaleRequestGuard _queryGuard = StaleRequestGuard();
  bool _disposed = false;

  @override
  EmptyClassroomState build() {
    ref.onDispose(() {
      _disposed = true;
      _filterGuard.beginRequest();
      _queryGuard.beginRequest();
    });

    final DateTime today = DateTime.now();
    const int campusId = 2;
    Future<void>.microtask(() => _loadFilters(campusId));
    return EmptyClassroomState(
      campusId: campusId,
      selectedDate: _formatDate(today),
    );
  }

  ClassroomRepository get _repository => ref.read(classroomRepositoryProvider);

  /// 切换校区：清空旧选项和结果，重新拉取节次与教学楼。
  void selectCampus(int campusId) {
    if (campusId == state.campusId) return;
    _queryGuard.beginRequest();
    state = state.copyWith(
      campusId: campusId,
      buildings: const <ClassroomOption>[],
      units: const <ClassroomUnit>[],
      selectedBuildingId: 0,
      selectedUnits: const <String>[],
      results: const <FreeRoom>[],
      isQuerying: false,
      hasQueried: false,
      authExpired: false,
      filterError: false,
      errorMessage: '',
    );
    unawaited(_loadFilters(campusId));
  }

  void selectBuilding(int buildingId) {
    if (buildingId == state.selectedBuildingId) return;
    _invalidateResults();
    state = state.copyWith(selectedBuildingId: buildingId);
  }

  void selectRoomType(int roomTypeId) {
    if (roomTypeId == state.selectedRoomTypeId) return;
    _invalidateResults();
    state = state.copyWith(selectedRoomTypeId: roomTypeId);
  }

  void selectDate(DateTime date) {
    final String formatted = _formatDate(date);
    if (formatted == state.selectedDate) return;
    _invalidateResults();
    state = state.copyWith(selectedDate: formatted);
  }

  void toggleUnit(String value) {
    final List<String> next = List<String>.of(state.selectedUnits);
    if (next.remove(value)) {
      // 已选中，取消。
    } else {
      next.add(value);
    }
    _invalidateResults();
    state = state.copyWith(selectedUnits: next);
  }

  /// 快捷按钮：上午 / 中午 / 下午 / 晚上 / 全天。
  void selectUnits(Iterable<String> values) {
    final Set<String> available = state.units.map((unit) => unit.value).toSet();
    _invalidateResults();
    state = state.copyWith(
      selectedUnits: values.where(available.contains).toList(),
    );
  }

  void setMinSeats(String text) {
    // 只保留数字，避免把 “abc” 静默当成“不限”。
    final String sanitized = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (sanitized == state.minSeats) return;
    _invalidateResults();
    state = state.copyWith(minSeats: sanitized);
  }

  Future<void> retryLoadFilters() => _loadFilters(state.campusId);

  Future<void> retry() => query();

  Future<void> query() async {
    if (state.isQuerying || state.isLoadingFilters || state.filterError) return;
    if (state.selectedUnits.isEmpty) {
      state = state.copyWith(
        errorMessage: 'period_required',
        filterError: false,
      );
      return;
    }
    final String rawMinSeats = state.minSeats.trim();
    final int? minSeats = rawMinSeats.isEmpty
        ? null
        : int.tryParse(rawMinSeats);
    if (rawMinSeats.isNotEmpty && minSeats == null) {
      state = state.copyWith(
        errorMessage: 'invalid_min_seats',
        filterError: false,
      );
      return;
    }

    final List<String> units = List<String>.of(state.selectedUnits)
      ..sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));
    final int requestId = _queryGuard.beginRequest();
    state = state.copyWith(
      isQuerying: true,
      hasQueried: true,
      results: const <FreeRoom>[],
      authExpired: false,
      filterError: false,
      errorMessage: '',
    );

    try {
      final List<FreeRoom> results = await _repository.queryFreeRooms(
        FreeRoomQuery(
          campusId: state.campusId,
          buildingId: state.selectedBuildingId,
          roomTypeId: state.selectedRoomTypeId,
          date: state.selectedDate,
          units: units,
          minSeats: minSeats,
        ),
      );
      if (_disposed || !_queryGuard.isCurrent(requestId)) return;
      state = state.copyWith(results: results, isQuerying: false);
    } on AuthenticationException catch (error, stackTrace) {
      if (_disposed || !_queryGuard.isCurrent(requestId)) return;
      _logQueryError('空教室查询登录态失效', error, stackTrace);
      state = state.copyWith(
        isQuerying: false,
        authExpired: true,
        filterError: false,
        errorMessage: '',
      );
    } on NetworkException catch (error, stackTrace) {
      if (_disposed || !_queryGuard.isCurrent(requestId)) return;
      _logQueryError('空教室查询失败', error, stackTrace);
      state = state.copyWith(
        isQuerying: false,
        filterError: false,
        errorMessage: _errorCode(error),
      );
    } catch (error, stackTrace) {
      if (_disposed || !_queryGuard.isCurrent(requestId)) return;
      _logQueryError('空教室查询失败', error, stackTrace);
      state = state.copyWith(
        isQuerying: false,
        filterError: false,
        errorMessage: 'load_failed',
      );
    }
  }

  Future<void> _loadFilters(int campusId) async {
    final int requestId = _filterGuard.beginRequest();
    _queryGuard.beginRequest();
    state = state.copyWith(
      isLoadingFilters: true,
      isQuerying: false,
      hasQueried: false,
      results: const <FreeRoom>[],
      filterError: false,
      errorMessage: '',
    );

    try {
      final ClassroomFilters filters = await _repository.getFilters(campusId);
      if (_disposed || !_filterGuard.isCurrent(requestId)) return;

      final List<ClassroomOption> campuses = filters.campuses;
      if (campuses.isNotEmpty &&
          !campuses.any((campus) => campus.id == campusId)) {
        // 默认校区（2）不在后端选项里时，回退到列表第一项重新加载。
        state = state.copyWith(campusId: campuses.first.id);
        unawaited(_loadFilters(campuses.first.id));
        return;
      }

      state = state.copyWith(
        isLoadingFilters: false,
        campuses: campuses,
        roomTypes: filters.roomTypes,
        units: filters.units,
        buildings: filters.buildings,
        selectedBuildingId: 0,
        selectedUnits: filters.units.map((unit) => unit.value).toList(),
        authExpired: false,
        filterError: false,
        errorMessage: '',
      );
    } on AuthenticationException catch (error, stackTrace) {
      if (_disposed || !_filterGuard.isCurrent(requestId)) return;
      _logQueryError('加载空教室筛选条件登录态失效', error, stackTrace);
      state = state.copyWith(
        isLoadingFilters: false,
        buildings: const <ClassroomOption>[],
        units: const <ClassroomUnit>[],
        selectedUnits: const <String>[],
        authExpired: true,
        filterError: false,
        errorMessage: '',
      );
    } catch (error, stackTrace) {
      if (_disposed || !_filterGuard.isCurrent(requestId)) return;
      _logQueryError('加载空教室筛选条件失败', error, stackTrace);
      state = state.copyWith(
        isLoadingFilters: false,
        buildings: const <ClassroomOption>[],
        units: const <ClassroomUnit>[],
        selectedUnits: const <String>[],
        authExpired: false,
        filterError: true,
        errorMessage: error is NetworkException
            ? _errorCode(error)
            : 'load_failed',
      );
    }
  }

  /// 筛选条件变化后，旧结果不再对应当前表单，清空并让在途查询失效。
  void _invalidateResults() {
    _queryGuard.beginRequest();
    state = state.copyWith(
      results: const <FreeRoom>[],
      hasQueried: false,
      isQuerying: false,
      // 表单变化不能清除筛选加载失败，否则用户会失去重新加载入口。
      errorMessage: state.filterError ? state.errorMessage : '',
    );
  }

  String _errorCode(Object error) {
    if (error is ConnectionException) return 'network_error';
    if (error is NetworkException && error.statusCode == 408) {
      return 'network_error';
    }
    return 'load_failed';
  }

  String _formatDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

  void _logQueryError(String message, Object error, StackTrace stackTrace) {
    AppLogger.error(message, error: error, stackTrace: stackTrace);
  }
}
