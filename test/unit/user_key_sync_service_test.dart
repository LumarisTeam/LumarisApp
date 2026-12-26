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
import 'package:ios_club_app/features/user_keys/user_key_auto_sync.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/user_store.dart';

import '../helpers/fake_user_key_server.dart';

class _RecordingSync extends UserKeySyncService {
  final List<(String, bool)> calls = [];

  @override
  Future<void> syncIfAuthorized(UserData user, {bool force = false}) async {
    calls.add((user.studentId, force));
  }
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

  test('should_stop_without_recording_when_the_account_changes', () async {
    server
      ..addKey('a')
      ..intercept = (request) {
        if (request.path == '/v1/me/keys') {
          AuthSessionGuard.notifyIdentityChanged();
        }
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
