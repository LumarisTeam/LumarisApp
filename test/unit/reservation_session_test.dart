import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/school_actions.dart';
import 'package:ios_club_app/features/education/models/link_model.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/education_write_guard.dart';
import 'package:ios_club_app/features/education/services/reservation_session.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> login(String studentId) async {
    await PrefsService.instance.setString(
      PrefsKeys.USER_DATA,
      jsonEncode({'studentId': studentId}),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PrefsService.init();
    await PrefsService.instance.clear();
    await login('A');
  });

  test('should_clear_only_on_first_use_and_when_account_changes', () async {
    int clears = 0;
    Future<void> prepare() =>
        ReservationSession.prepare(EducationWriteGuard.capture(), () async {
          clears++;
        });
    await prepare();
    await prepare();
    expect(clears, 1);
    await login('B');
    await prepare();
    expect(clears, 2);
  });

  test('should_retry_cleanup_when_storage_clear_fails', () async {
    final session = EducationWriteGuard.capture();
    await expectLater(
      ReservationSession.prepare(
        session,
        () async => throw StateError('failed'),
      ),
      throwsStateError,
    );
    expect(
      PrefsService.instance.containsKey(PrefsKeys.reservationOwner),
      isFalse,
    );
    bool cleared = false;
    await ReservationSession.prepare(session, () async {
      cleared = true;
    });
    expect(cleared, isTrue);
  });

  test('should_reject_session_when_logout_occurs_during_cleanup', () async {
    await expectLater(
      ReservationSession.prepare(EducationWriteGuard.capture(), () async {
        AuthSessionGuard.invalidate();
      }),
      throwsStateError,
    );
    expect(
      PrefsService.instance.containsKey(PrefsKeys.reservationOwner),
      isFalse,
    );
  });

  const links = [CategoryModel(key: 'tools', name: '工具', icon: '', index: 1)];
  test('should_return_fresh_links_when_cache_write_throws', () async {
    final result = await refreshSchoolLinks(
      'school',
      () async => links,
      (_) async => throw StateError('disk full'),
    );
    expect(result, same(links));
  });

  test('should_return_cached_links_when_fetch_throws', () async {
    await PrefsService.instance.setString(
      PrefsKeys.actionTools('school'),
      jsonEncode(links),
    );
    final result = await refreshSchoolLinks(
      'school',
      () async => throw StateError('offline'),
      (_) async => fail('Unexpected cache write'),
    );
    expect(result.single.key, 'tools');
  });
}
