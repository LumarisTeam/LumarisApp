import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/features/user_keys/key_expiry_reminders.dart';

class RecordingExpiryTransport extends KeyExpiryTransport {
  final values = <int, String>{};
  final times = <int, DateTime>{};
  int scheduled = 0;
  @override
  Future<Map<int, String>> pending() async => Map.of(values);
  @override
  Future<void> schedule(int id, DateTime at, String payload) async {
    scheduled++;
    values[id] = payload;
    times[id] = at;
  }

  @override
  Future<void> cancel(int id) async {
    values.remove(id);
    times.remove(id);
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 26);
  test(
    'should_schedule_seven_days_before_expiry_and_deduplicate_refresh',
    () async {
      final t = RecordingExpiryTransport();
      final service = KeyExpiryReminderService(t, now: () => now);
      final keys = [
        KeyExpiryNotice('key-a', now.add(const Duration(days: 10))),
      ];
      await service.reconcile('issuer', 'a', keys);
      expect(t.times.values.single, now.add(const Duration(days: 3)));
      await service.reconcile('issuer', 'a', keys);
      expect(t.scheduled, 1);
      expect(t.values.values.single, isNot(contains('secret')));
    },
  );
  test('should_cancel_notices_of_revoked_keys', () async {
    final t = RecordingExpiryTransport();
    final s = KeyExpiryReminderService(t, now: () => now);
    await s.reconcile('issuer', 'a', [
      KeyExpiryNotice('kept', now.add(const Duration(days: 9))),
      KeyExpiryNotice('revoked', now.add(const Duration(days: 9))),
    ]);
    expect(t.values.length, 2);
    await s.reconcile('issuer', 'a', [
      KeyExpiryNotice('kept', now.add(const Duration(days: 9))),
    ]);
    expect(t.values.values.single, contains(':kept:'));
  });
  test('should_cancel_notices_of_any_other_account_when_reconciling', () async {
    final t = RecordingExpiryTransport();
    final s = KeyExpiryReminderService(t, now: () => now);
    final keys = [KeyExpiryNotice('same-id', now.add(const Duration(days: 9)))];
    await s.reconcile('issuer', 'a', keys);
    await s.reconcile('issuer', 'b', keys);
    expect(t.values.values.single, contains(keyAccountTag('issuer', 'b')));
    await s.reconcile('issuer', 'b', []);
    expect(t.values, isEmpty);
  });
  test('should_cancel_all_notices_on_logout', () async {
    final t = RecordingExpiryTransport();
    final s = KeyExpiryReminderService(t, now: () => now);
    await s.reconcile('issuer', 'a', [
      KeyExpiryNotice('1', now.add(const Duration(days: 9))),
      KeyExpiryNotice('2', now.add(const Duration(days: 9))),
    ]);
    await s.cancelAll();
    expect(t.values, isEmpty);
  });
  test('should_keep_ids_and_payload_within_the_reserved_range', () async {
    final t = RecordingExpiryTransport();
    await KeyExpiryReminderService(t, now: () => now).reconcile('issuer', 'a', [
      for (var i = 0; i < 50; i++)
        KeyExpiryNotice('key-$i', now.add(const Duration(days: 9))),
    ]);
    expect(
      t.values.keys,
      everyElement(inInclusiveRange(0x60000000, 0x6FFFFFFF)),
    );
    expect(t.values.values, everyElement(startsWith('user-key-expiry:')));
  });
  test(
    'should_show_due_soon_in_app_without_rescheduling_past_notifications',
    () async {
      final t = RecordingExpiryTransport();
      final s = KeyExpiryReminderService(t, now: () => now);
      await s.reconcile('issuer', 'a', [
        KeyExpiryNotice('soon', now.add(const Duration(days: 2))),
        KeyExpiryNotice('expired', now.subtract(const Duration(days: 1))),
      ]);
      expect(t.scheduled, 0);
      expect(
        KeyExpiryReminderService.dueSoon(now.add(const Duration(days: 7)), now),
        isTrue,
      );
      expect(KeyExpiryReminderService.dueSoon(now, now), isFalse);
      expect(
        KeyExpiryReminderService.dueSoon(now.add(const Duration(days: 8)), now),
        isFalse,
      );
    },
  );
  test(
    'should_cancel_schedule_when_account_changes_during_transport',
    () async {
      final t = RecordingExpiryTransport();
      bool current() => t.scheduled == 0;
      await KeyExpiryReminderService(t, now: () => now).reconcile(
        'issuer',
        'a',
        [KeyExpiryNotice('key', now.add(const Duration(days: 10)))],
        isCurrent: current,
      );
      expect(t.values, isEmpty);
    },
  );
}
