import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/models/login_mode.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/auth_service.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/user_key_sync_service.dart';
import 'package:ios_club_app/features/user_keys/key_expiry_reminders.dart';
import 'package:ios_club_app/features/user_keys/shared_data_refresh.dart';
import 'package:ios_club_app/features/user_keys/user_key_auto_sync.dart';
import 'package:ios_club_app/features/user_keys/user_key_client.dart';
import 'package:ios_club_app/features/user_keys/user_key_session.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/user_store.dart';

import '../helpers/fake_user_key_server.dart';

class _RecordingSync extends UserKeySyncService {
  final List<(String, bool)> calls = [];

  @override
  Future<void> syncIfAuthorized(UserData user, {bool force = false}) async {
    calls.add((user.studentId, force));
  }

  final List<Set<String>> refreshed = [];

  @override
  Future<void> syncRefreshed(UserData user, Set<String> scopes) async =>
      refreshed.add(scopes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final user = UserData(studentId: '123', cookie: 'ignored');
  late FakeUserKeyServer server;
  late FakeExpiryTransport transport;
  late DateTime now;

  setUp(() async {
    server = FakeUserKeyServer();
    transport = FakeExpiryTransport();
    now = DateTime.now();
    await signInForTest();
  });
  tearDown(resetSignInForTest);

  UserKeySyncService service() => UserKeySyncService(
    clientFactory: server.client,
    reminders: KeyExpiryReminderService(transport),
    now: () => now,
  );

  Iterable<Object?> syncs() => server.calls('POST', '/v1/me/sync');

  test('should_sync_existing_authorizations_without_creating_keys', () async {
    server.addKey('a');
    await service().syncIfAuthorized(user);
    expect(syncs(), hasLength(1));
    expect(server.calls('POST', '/v1/me/keys'), isEmpty);
    expect(transport.values, hasLength(1));
  });

  test('should_not_sync_when_no_key_is_active', () async {
    server.addKey('expired', expiresIn: const Duration(days: -1));
    await service().syncIfAuthorized(user);
    expect(syncs(), isEmpty);
  });

  test('should_not_send_requests_for_unsupported_accounts', () async {
    await PrefsService.instance.setInt(
      PrefsKeys.LOGIN_MODE,
      LoginMode.graduate.value,
    );
    await service().syncIfAuthorized(user, force: true);
    expect(server.requests, isEmpty);
  });

  test('should_throttle_per_account_for_six_hours_after_success', () async {
    server.addKey('a');
    await service().syncIfAuthorized(user);
    now = now.add(const Duration(hours: 5, minutes: 59));
    await service().syncIfAuthorized(user);
    expect(syncs(), hasLength(1));

    await service().syncIfAuthorized(
      UserData(studentId: '456', cookie: 'ignored'),
    );
    expect(syncs(), hasLength(2));

    now = now.add(const Duration(hours: 7));
    await service().syncIfAuthorized(user);
    expect(syncs(), hasLength(3));
  });

  test('should_back_off_briefly_after_failure', () async {
    server
      ..addKey('a')
      ..intercept = (request) => request.path == '/v1/me/sync'
          ? FakeUserKeyServer.fail(request, 503, 'upstream_unavailable')
          : null;
    await service().syncIfAuthorized(user);
    await service().syncIfAuthorized(user);
    expect(syncs(), hasLength(1));

    server.intercept = null;
    now = now.add(const Duration(minutes: 6));
    await service().syncIfAuthorized(user);
    expect(syncs(), hasLength(2));
  });

  test('should_wait_an_hour_when_only_some_data_was_updated', () async {
    server
      ..addKey('a', scopes: ['courses:read', 'scores:read'])
      ..failing.add('scores:read');
    await service().syncIfAuthorized(user);
    now = now.add(const Duration(minutes: 59));
    await service().syncIfAuthorized(user);
    expect(syncs(), hasLength(1));

    now = now.add(const Duration(minutes: 2));
    await service().syncIfAuthorized(user);
    expect(syncs(), hasLength(2));
  });

  test('should_not_wait_forever_when_the_clock_moves_back', () async {
    server.addKey('a');
    await service().syncIfAuthorized(user);
    now = now.subtract(const Duration(days: 30));
    await service().syncIfAuthorized(user);
    expect(syncs(), hasLength(2));
  });

  test('should_ignore_the_throttle_after_an_interactive_login', () async {
    server.addKey('a');
    await service().syncIfAuthorized(user);
    await service().syncIfAuthorized(user, force: true);
    expect(syncs(), hasLength(2));
  });

  test('should_share_one_run_when_triggered_repeatedly', () async {
    server.addKey('a');
    final sync = service();
    await Future.wait([
      sync.syncIfAuthorized(user, force: true),
      sync.syncIfAuthorized(user, force: true),
    ]);
    expect(syncs(), hasLength(1));
  });

  group('after a refresh', () {
    const both = {'courses:read', 'calendar:read'};

    test('should_update_only_refreshed_data_that_is_authorized', () async {
      server.addKey('a', scopes: ['courses:read', 'scores:read']);
      final sync = service();
      await sync.syncIfAuthorized(user);
      final listed = server.calls('GET', '/v1/me/keys').length;
      await sync.syncRefreshed(user, both);
      expect(syncs(), hasLength(2));
      expect(server.calls('POST', '/v1/me/sync').last.data['only'], [
        'courses:read',
      ]);
      // 不需要再查一次密钥列表，也不推迟下一次定期同步。
      expect(server.calls('GET', '/v1/me/keys'), hasLength(listed));
      now = now.add(const Duration(hours: 7));
      await sync.syncIfAuthorized(user);
      expect(syncs(), hasLength(3));
    });

    test('should_send_nothing_when_refreshed_data_is_not_authorized', () async {
      await service().syncRefreshed(user, both);
      expect(server.requests, isEmpty);

      server.addKey('a', scopes: ['scores:read']);
      final sync = service();
      await sync.syncIfAuthorized(user);
      final sent = server.requests.length;
      await sync.syncRefreshed(user, both);
      await sync.syncRefreshed(UserData(studentId: '999', cookie: 'x'), {
        'scores:read',
      });
      expect(server.requests, hasLength(sent));
    });

    test('should_limit_repeated_refreshes_of_the_same_data', () async {
      server.addKey('a', scopes: ['courses:read', 'scores:read']);
      final sync = service();
      await sync.syncIfAuthorized(user);
      await sync.syncRefreshed(user, both);
      await sync.syncRefreshed(user, both);
      expect(syncs(), hasLength(2));
      await sync.syncRefreshed(user, {'scores:read'});
      expect(syncs(), hasLength(3));
      now = now.add(const Duration(minutes: 11));
      await sync.syncRefreshed(user, both);
      expect(syncs(), hasLength(4));
    });

    test('should_follow_the_latest_key_list', () async {
      final sync = service();
      server.addKey('a', scopes: ['courses:read']);
      await sync.rememberKeys(user, server.keys);
      await sync.syncRefreshed(user, both);
      expect(syncs(), hasLength(1));
      // 只记住权限不算同步过，定期同步照常进行。
      await sync.syncIfAuthorized(user);
      expect(syncs(), hasLength(2));

      server.keys.single['revokedAt'] = '2026-12-26T00:00:00Z';
      await sync.rememberKeys(user, server.keys);
      now = now.add(const Duration(minutes: 11));
      await sync.syncRefreshed(user, both);
      expect(syncs(), hasLength(2));
    });

    test('should_ignore_failures', () async {
      server.addKey('a');
      final sync = service();
      await sync.syncIfAuthorized(user);
      server.intercept = (request) => request.path == '/v1/me/sync'
          ? FakeUserKeyServer.fail(request, 503, 'upstream_unavailable')
          : null;
      await sync.syncRefreshed(user, both);
      expect(syncs(), hasLength(2));
    });
  });

  for (final path in ['/v1/me/keys/session', '/v1/me/keys']) {
    test('should_stop_when_the_account_changes_during_$path', () async {
      server
        ..supportsOverview = false
        ..addKey('a')
        ..intercept = (request) {
          if (request.path == path) AuthSessionGuard.notifyIdentityChanged();
          return null;
        };
      await service().syncIfAuthorized(user);
      expect(syncs(), isEmpty);
      expect(transport.values, isEmpty);
      expect(
        PrefsService.instance.getString(UserKeySyncService.throttleKey),
        isNull,
      );
    });
  }

  test('should_list_keys_and_open_the_session_in_one_request', () async {
    server.addKey('a');
    await service().syncIfAuthorized(user);
    expect(server.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /v1/me/keys/session',
      'POST /v1/me/sync',
    ]);
  });

  group('shared management session', () {
    late UserKeySessions sessions;
    late UserKeySession session;

    setUp(() {
      sessions = UserKeySessions();
      session = sessions.open(dioFactory: server.client);
    });
    tearDown(() => sessions.dispose());

    test(
      'should_share_refresh_with_auto_sync_and_cache_only_metadata',
      () async {
        server.addKey('a');
        final extra = {
          'token': 'test',
          'digest': 'test',
          'protectedSecret': 'test',
          'payload': 'test',
        };
        server.keys.single.addAll(extra);
        final sync = UserKeySyncService(
          sessions: sessions,
          reminders: KeyExpiryReminderService(transport),
        ).syncIfAuthorized(user);
        await session.refresh();
        await sync;
        expect(server.requests.map((r) => r.path), [
          '/v1/me/keys/session',
          '/v1/me/sync',
        ]);
        expect(
          session.keys!.single.keys.toSet().intersection(extra.keys.toSet()),
          isEmpty,
        );
        session.patchKey('a', {...extra, 'name': 'updated'});
        expect(session.keys!.single['name'], 'updated');
        expect(
          session.keys!.single.keys.toSet().intersection(extra.keys.toSet()),
          isEmpty,
        );
        await sessions.open().refresh();
        expect(server.requests.last.queryParameters['overview'], true);
        expect(server.calls('POST', '/v1/me/keys/session'), hasLength(1));
        expect(server.calls('GET', '/v1/me/sync'), isEmpty);
      },
    );

    test('should_refresh_visible_status_after_background_sync', () async {
      server.addKey('a');
      final updated = Completer<void>();
      sessions.addListener(() {
        if (session.syncStatus?.single.syncedAt != null &&
            !updated.isCompleted) {
          updated.complete();
        }
      });
      await UserKeySyncService(
        sessions: sessions,
        reminders: KeyExpiryReminderService(transport),
      ).syncIfAuthorized(user);
      await updated.future.timeout(const Duration(seconds: 2));
      expect(server.calls('GET', '/v1/me/sync'), hasLength(1));
      expect(session.syncStatus!.single.usableAt(now), isTrue);
    });

    test(
      'should_reuse_the_catalog_if_creation_starts_during_first_load',
      () async {
        final initial = session.refresh();
        final catalog = await session.client.scopes();
        await initial;
        expect(server.requests.single.path, '/v1/me/keys/session');
        expect(catalog, same(session.scopes));
      },
    );

    test(
      'should_load_legacy_status_when_page_joins_background_refresh',
      () async {
        server
          ..supportsOverview = false
          ..addKey('a');
        final background = session.refresh(includeStatus: false);
        final page = session.refresh();
        await Future.wait([background, page]);
        await Future<void>.delayed(Duration.zero);
        expect(server.calls('GET', '/v1/me/keys'), hasLength(1));
        expect(server.calls('GET', '/v1/me/sync'), hasLength(1));
        expect(session.syncStatus!.single.scope, 'courses:read');
      },
    );

    test('should_drop_delayed_results_when_switching_accounts', () async {
      server.addKey('before');
      await session.refresh();
      final sent = Completer<void>();
      final release = Completer<void>();
      server.hold = (request) {
        sent.complete();
        return release.future;
      };
      final old = session.refresh();
      await sent.future;
      AuthSessionGuard.notifyIdentityChanged();
      expect(sessions.current, isNull);
      expect(session.client.isCurrent, isFalse);
      server.hold = null;
      server.keys.clear();
      server.addKey('after');
      await sessions.open(dioFactory: server.client).refresh();
      release.complete();
      await expectLater(old, throwsA(isA<UserKeyAccountChanged>()));
      expect(sessions.current!.keys!.single['id'], 'after');
      expect(server.calls('POST', '/v1/me/keys/session'), hasLength(2));
    });
  });

  test('should_renew_a_stale_session_before_the_first_request', () async {
    await signInForTest(
      cookie: 'old',
      renewedCookie: 'fresh-cookie',
      age: const Duration(hours: 1),
    );
    server.addKey('a');
    await service().syncIfAuthorized(user);
    expect(loginAttempts, 1);
    expect(
      server.calls('POST', '/v1/me/keys/session').single.data['cookie'],
      'fresh-cookie',
    );
    expect(syncs(), hasLength(1));
  });

  test('should_try_the_stored_session_once_when_renewal_fails', () async {
    await signInForTest(age: const Duration(hours: 1));
    server.addKey('a');
    await service().syncIfAuthorized(user);
    expect(loginAttempts, 1);
    expect(syncs(), hasLength(1));
  });

  group('user store', () {
    late _RecordingSync sync;
    late ProviderContainer container;

    setUp(() async {
      sync = _RecordingSync();
      container = ProviderContainer(
        overrides: [userKeySyncServiceProvider.overrideWithValue(sync)],
      );
      addTearDown(container.dispose);
    });

    Future<void> loadUser() async {
      container.read(userStoreProvider);
      await pumpEventQueue();
      expect(container.read(userStoreProvider).isLogin, isTrue);
    }

    test('should_refresh_memory_without_identity_change_on_renewal', () async {
      await signInForTest(cookie: 'old', renewedCookie: 'fresh-cookie');
      await loadUser();
      final revision = AuthSessionGuard.revision.value;
      final epoch = AuthSessionGuard.epoch;

      expect(await AuthService.login(), isTrue);
      final state = container.read(userStoreProvider);
      expect(state.isLogin, isTrue);
      expect(state.userData?.cookie, 'fresh-cookie');
      expect(AuthSessionGuard.revision.value, revision);
      expect(AuthSessionGuard.epoch, epoch);
    });

    test('should_treat_reordered_student_ids_as_the_same_student', () async {
      await signInForTest(
        studentId: '1,2',
        renewedStudentId: '2,1',
        renewedCookie: 'fresh-cookie',
      );
      await loadUser();
      final revision = AuthSessionGuard.revision.value;
      await AuthService.login();
      expect(AuthSessionGuard.revision.value, revision);
    });

    test('should_notify_pages_when_renewal_changes_student_ids', () async {
      await signInForTest(
        renewedStudentId: '123,456',
        renewedCookie: 'fresh-cookie',
      );
      await loadUser();
      final revision = AuthSessionGuard.revision.value;
      await AuthService.login();
      expect(AuthSessionGuard.revision.value, revision + 1);
      expect(container.read(userStoreProvider).userData?.studentId, '123,456');
    });

    test('should_stay_signed_out_when_a_renewal_finishes_late', () async {
      await signInForTest(renewedCookie: 'fresh-cookie');
      await loadUser();
      await container.read(userStoreProvider.notifier).logout();
      AuthSessionGuard.notifySessionRenewed();
      expect(container.read(userStoreProvider).isLogin, isFalse);
    });

    test('should_force_a_sync_after_interactive_login', () async {
      await loadUser();
      await container.read(userStoreProvider.notifier).setUserData(user);
      await pumpEventQueue();
      expect(sync.calls, [('123', true)]);
    });
  });

  group('auto sync', () {
    testWidgets('should_merge_refreshes_into_one_update', (tester) async {
      final sync = _RecordingSync();
      final container = ProviderContainer(
        overrides: [userKeySyncServiceProvider.overrideWithValue(sync)],
      );
      container.read(userStoreProvider);
      await tester.pump();
      container.read(userKeyAutoSyncProvider).start();

      SharedDataRefresh.courses();
      await tester.pump(const Duration(seconds: 2));
      SharedDataRefresh.exams();
      expect(sync.refreshed, isEmpty);
      await tester.pump(UserKeyAutoSync.mergeDelay);
      expect(sync.refreshed, [
        {'courses:read', 'calendar:read', 'exams:read'},
      ]);

      SharedDataRefresh.scores();
      container.dispose();
      await tester.pump(UserKeyAutoSync.mergeDelay);
      expect(sync.refreshed, hasLength(1));
    });

    test(
      'should_run_on_start_renewal_and_resume_but_not_when_signed_out',
      () async {
        await signInForTest(renewedCookie: 'fresh-cookie');
        final sync = _RecordingSync();
        final container = ProviderContainer(
          overrides: [userKeySyncServiceProvider.overrideWithValue(sync)],
        );
        addTearDown(container.dispose);
        container.read(userStoreProvider);
        await pumpEventQueue();

        container.read(userKeyAutoSyncProvider)
          ..start()
          ..start();
        expect(sync.calls, [('123', false)]);

        await AuthService.login();
        expect(sync.calls, hasLength(2));

        final binding = WidgetsBinding.instance;
        binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        expect(sync.calls, hasLength(3));

        await container.read(userStoreProvider.notifier).logout();
        binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        expect(sync.calls, hasLength(3));
      },
    );
  });
}
