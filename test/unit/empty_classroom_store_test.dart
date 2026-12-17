import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/network_exception.dart';
import 'package:ios_club_app/features/education/apis/classroom_api.dart';
import 'package:ios_club_app/features/education/models/classroom_models.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/empty_classroom_store.dart';

const List<ClassroomUnit> _units = <ClassroomUnit>[
  ClassroomUnit(
    value: '1',
    name: '第一节',
    time: '08:00-08:50',
    dayPart: 'MORNING',
  ),
  ClassroomUnit(
    value: '2',
    name: '第二节',
    time: '09:00-09:50',
    dayPart: 'MORNING',
  ),
];

const List<ClassroomOption> _campuses = <ClassroomOption>[
  ClassroomOption(id: 1, name: '默认校区'),
  ClassroomOption(id: 2, name: '雁塔校区'),
  ClassroomOption(id: 3, name: '东校区'),
  ClassroomOption(id: 4, name: '草堂校区'),
];

const List<ClassroomOption> _roomTypes = <ClassroomOption>[
  ClassroomOption(id: 20, name: '普通教室'),
];

const List<ClassroomOption> _buildings = <ClassroomOption>[
  ClassroomOption(id: 58, name: '主楼'),
];

const List<ClassroomOption> _otherBuildings = <ClassroomOption>[
  ClassroomOption(id: 100, name: '草堂楼'),
];

const List<FreeRoom> _rooms = <FreeRoom>[
  FreeRoom(
    id: 1,
    name: 'A101',
    buildingName: '主楼',
    campusName: '雁塔校区',
    roomTypeName: '普通教室',
    floor: 1,
    seats: 40,
    remark: '',
  ),
];

class _FakeClassroomRepository implements ClassroomRepository {
  _FakeClassroomRepository({
    this.delays = const <int, Duration>{},
    this.queryError,
    this.filterError,
    this.campuses,
  });

  final Map<int, Duration> delays;
  final Object? queryError;
  Object? filterError;
  final List<ClassroomOption>? campuses;

  int filterCalls = 0;
  int queryCalls = 0;
  FreeRoomQuery? lastQuery;

  @override
  Future<ClassroomFilters> getFilters(int campusId) async {
    filterCalls++;
    await _delay(campusId);
    final Object? error = filterError;
    if (error != null) throw error;
    return ClassroomFilters(
      campuses: campuses ?? _campuses,
      roomTypes: _roomTypes,
      units: _units,
      buildings: campusId == 3 ? _otherBuildings : _buildings,
    );
  }

  @override
  Future<List<FreeRoom>> queryFreeRooms(FreeRoomQuery query) async {
    queryCalls++;
    lastQuery = query;
    final Object? error = queryError;
    if (error != null) throw error;
    return _rooms;
  }

  Future<void> _delay(int campusId) async {
    final Duration? delay = delays[campusId];
    if (delay != null) {
      await Future<void>.delayed(delay);
    }
  }
}

void main() {
  ProviderContainer createContainer(_FakeClassroomRepository repository) {
    final container = ProviderContainer(
      overrides: <Override>[
        classroomRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    container.listen(emptyClassroomStoreProvider, (_, _) {});
    return container;
  }

  Future<void> pump([Duration duration = const Duration(milliseconds: 20)]) {
    return Future<void>.delayed(duration);
  }

  test('should_preserve_filter_retry_when_form_changes', () async {
    final repository = _FakeClassroomRepository(
      filterError: NetworkException('加载失败', 502),
    );
    final container = createContainer(repository);
    await pump();
    final notifier = container.read(emptyClassroomStoreProvider.notifier);

    notifier.selectDate(DateTime(2026, 12, 25));
    notifier.setMinSeats('30');
    await notifier.query();
    final state = container.read(emptyClassroomStoreProvider);
    expect(state.filterError, isTrue);
    expect(state.errorMessage, 'load_failed');
    expect(repository.queryCalls, 0);

    repository.filterError = null;
    await notifier.retryLoadFilters();
    expect(container.read(emptyClassroomStoreProvider).filterError, isFalse);
    expect(container.read(emptyClassroomStoreProvider).units, isNotEmpty);
    await notifier.query();
    expect(repository.queryCalls, 1);
  });

  test('should_reset_query_state_when_filters_reload_after_login', () async {
    final repository = _FakeClassroomRepository(
      queryError: AuthenticationException('登录失效'),
    );
    final container = createContainer(repository);
    await pump();
    final notifier = container.read(emptyClassroomStoreProvider.notifier);
    await notifier.query();
    expect(container.read(emptyClassroomStoreProvider).authExpired, isTrue);

    await notifier.retryLoadFilters();
    final state = container.read(emptyClassroomStoreProvider);
    expect(state.authExpired, isFalse);
    expect(state.hasQueried, isFalse);
    expect(state.results, isEmpty);
    expect(repository.queryCalls, 1);
  });

  test('should_load_filters_and_select_all_periods_on_start', () async {
    final repository = _FakeClassroomRepository();
    final container = createContainer(repository);
    await pump();

    final EmptyClassroomState state = container.read(
      emptyClassroomStoreProvider,
    );

    expect(state.campuses, hasLength(4));
    expect(state.roomTypes.single.name, '普通教室');
    expect(state.units, hasLength(2));
    expect(state.buildings, hasLength(1));
    expect(state.selectedUnits, <String>['1', '2']);
    expect(state.selectedBuildingId, 0);
    expect(state.isLoadingFilters, isFalse);
    expect(state.errorMessage, '');
  });

  test(
    'should_reload_filters_and_reset_building_when_campus_changes',
    () async {
      final repository = _FakeClassroomRepository();
      final container = createContainer(repository);
      await pump();

      final notifier = container.read(emptyClassroomStoreProvider.notifier);
      notifier.selectCampus(3);
      await pump();

      final EmptyClassroomState state = container.read(
        emptyClassroomStoreProvider,
      );
      expect(state.campusId, 3);
      expect(state.buildings.single.name, '草堂楼');
      expect(state.selectedBuildingId, 0);
      expect(repository.filterCalls, 2);
    },
  );

  test('should_fall_back_to_first_campus_when_default_is_missing', () async {
    final repository = _FakeClassroomRepository(
      campuses: const <ClassroomOption>[ClassroomOption(id: 4, name: '草堂校区')],
    );
    final container = createContainer(repository);
    await pump();

    final EmptyClassroomState state = container.read(
      emptyClassroomStoreProvider,
    );
    expect(state.campusId, 4);
    expect(state.campuses.single.name, '草堂校区');
    expect(state.units, hasLength(2));
    expect(repository.filterCalls, 2);
  });

  test('should_store_results_when_query_succeeds', () async {
    final repository = _FakeClassroomRepository();
    final container = createContainer(repository);
    await pump();

    final notifier = container.read(emptyClassroomStoreProvider.notifier);
    await notifier.query();

    final EmptyClassroomState state = container.read(
      emptyClassroomStoreProvider,
    );
    expect(state.results, hasLength(1));
    expect(state.results.single.name, 'A101');
    expect(state.hasQueried, isTrue);
    expect(state.isQuerying, isFalse);
    expect(state.authExpired, isFalse);
    expect(repository.lastQuery?.units, <String>['1', '2']);
    expect(repository.lastQuery?.date, isNotEmpty);
    expect(repository.lastQuery?.buildingId, 0);
  });

  test('should_pass_selected_filters_to_query', () async {
    final repository = _FakeClassroomRepository();
    final container = createContainer(repository);
    await pump();

    final notifier = container.read(emptyClassroomStoreProvider.notifier);
    notifier.selectBuilding(58);
    notifier.selectRoomType(20);
    notifier.setMinSeats('30');
    notifier.selectDate(DateTime(2026, 12, 25));
    await notifier.query();

    final FreeRoomQuery? query = repository.lastQuery;
    expect(query?.buildingId, 58);
    expect(query?.roomTypeId, 20);
    expect(query?.minSeats, 30);
    expect(query?.date, '2026-12-25');
  });

  test('should_set_authExpired_when_query_requires_login', () async {
    final repository = _FakeClassroomRepository(
      queryError: AuthenticationException('登录已失效'),
    );
    final container = createContainer(repository);
    await pump();

    final notifier = container.read(emptyClassroomStoreProvider.notifier);
    await notifier.query();

    final EmptyClassroomState state = container.read(
      emptyClassroomStoreProvider,
    );
    expect(state.authExpired, isTrue);
    expect(state.errorMessage, '');
    expect(state.isQuerying, isFalse);
  });

  test('should_not_query_when_no_period_selected', () async {
    final repository = _FakeClassroomRepository();
    final container = createContainer(repository);
    await pump();

    final notifier = container.read(emptyClassroomStoreProvider.notifier);
    notifier.selectUnits(const <String>[]);
    await notifier.query();

    final EmptyClassroomState state = container.read(
      emptyClassroomStoreProvider,
    );
    expect(state.errorMessage, 'period_required');
    expect(repository.queryCalls, 0);
  });

  test('should_set_authExpired_when_filters_require_login', () async {
    final repository = _FakeClassroomRepository(
      filterError: AuthenticationException('登录已失效'),
    );
    final container = createContainer(repository);
    await pump();

    final EmptyClassroomState state = container.read(
      emptyClassroomStoreProvider,
    );
    expect(state.authExpired, isTrue);
    expect(state.units, isEmpty);
    expect(state.buildings, isEmpty);
  });

  test('should_clear_results_when_a_filter_changes', () async {
    final repository = _FakeClassroomRepository();
    final container = createContainer(repository);
    await pump();

    final notifier = container.read(emptyClassroomStoreProvider.notifier);
    await notifier.query();
    expect(container.read(emptyClassroomStoreProvider).results, isNotEmpty);

    notifier.selectRoomType(20);

    final EmptyClassroomState state = container.read(
      emptyClassroomStoreProvider,
    );
    expect(state.results, isEmpty);
    expect(state.hasQueried, isFalse);
  });

  test('should_keep_only_digits_in_min_seats', () async {
    final repository = _FakeClassroomRepository();
    final container = createContainer(repository);
    await pump();

    final notifier = container.read(emptyClassroomStoreProvider.notifier);
    notifier.setMinSeats('1a2');

    expect(container.read(emptyClassroomStoreProvider).minSeats, '12');
  });

  test('should_sort_selected_units_numerically_when_querying', () async {
    final repository = _FakeClassroomRepository();
    final container = createContainer(repository);
    await pump();

    final notifier = container.read(emptyClassroomStoreProvider.notifier);
    notifier.selectUnits(const <String>['2', '1']);
    await notifier.query();

    expect(repository.lastQuery?.units, <String>['1', '2']);
  });

  test('should_ignore_stale_campus_response', () async {
    final repository = _FakeClassroomRepository(
      delays: const <int, Duration>{2: Duration(milliseconds: 60)},
    );
    final container = createContainer(repository);
    await pump(const Duration(milliseconds: 1));

    final notifier = container.read(emptyClassroomStoreProvider.notifier);
    notifier.selectCampus(3);
    await pump(const Duration(milliseconds: 100));

    final EmptyClassroomState state = container.read(
      emptyClassroomStoreProvider,
    );
    expect(state.campusId, 3);
    expect(state.buildings.single.name, '草堂楼');
  });
}
