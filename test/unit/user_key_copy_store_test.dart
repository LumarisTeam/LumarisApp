import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/features/user_keys/user_key_copy_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'should_remove_only_selected_account_copies_without_server_access',
    () async {
      await UserKeyCopyStore.save('issuer', 'a', '1', 'secret-a');
      await UserKeyCopyStore.save('issuer', 'a', '2', 'secret-a2');
      await UserKeyCopyStore.save('issuer', 'b', '1', 'secret-b');
      await UserKeyCopyStore.save('other-issuer', 'a', '1', 'secret-other');
      await UserKeyCopyStore.removeAccount('issuer', 'a');
      final remaining = await const FlutterSecureStorage().readAll();
      expect(remaining.values, isNot(contains('secret-a')));
      expect(remaining.values, isNot(contains('secret-a2')));
      expect(remaining.values, containsAll(['secret-b', 'secret-other']));
    },
  );
  test(
    'should_serialize_save_and_clear_when_logout_overlaps_storage_write',
    () async {
      final save = UserKeyCopyStore.save('issuer', 'a', '1', 'secret');
      final clear = UserKeyCopyStore.removeAccount('issuer', 'a');
      await Future.wait([save, clear]);
      expect(
        (await const FlutterSecureStorage().readAll()).values,
        isNot(contains('secret')),
      );
      await UserKeyCopyStore.removeAccount('issuer', 'a');
    },
  );

  test(
    'should_clear_legacy_unindexed_copy_for_only_the_matching_account',
    () async {
      String legacy(String subject) =>
          'user_key_copy_${sha256.convert(utf8.encode('issuer|$subject|abc'))}';
      FlutterSecureStorage.setMockInitialValues({
        legacy('a'): 'lum_mcp_abc.secret-a',
        legacy('b'): 'lum_mcp_abc.secret-b',
      });
      await UserKeyCopyStore.removeAccount('issuer', 'a');
      final remaining = await const FlutterSecureStorage().readAll();
      expect(remaining.containsKey(legacy('a')), isFalse);
      expect(remaining[legacy('b')], 'lum_mcp_abc.secret-b');
    },
  );

  test('should_find_and_remove_copy_when_student_id_set_changes', () async {
    const old = 'xauat:undergraduate:111';
    const current = 'xauat:undergraduate:111,222';
    await UserKeyCopyStore.save('issuer', old, 'k1', 'secret-1');
    await UserKeyCopyStore.save('issuer', old, 'k2', 'secret-2');
    await UserKeyCopyStore.save(
      'issuer',
      'xauat:undergraduate:1112',
      'k3',
      'secret-other',
    );
    expect(await UserKeyCopyStore.hasCopy('issuer', current, 'k1'), isTrue);
    expect(await UserKeyCopyStore.hasCopy('issuer', current, 'k3'), isFalse);
    await UserKeyCopyStore.remove('issuer', current, 'k1');
    expect(await UserKeyCopyStore.hasCopy('issuer', old, 'k1'), isFalse);
    await UserKeyCopyStore.removeAccount('issuer', current);
    final values = (await const FlutterSecureStorage().readAll()).values;
    expect(values, isNot(contains('secret-2')));
    expect(values, contains('secret-other'));
  });

  test('should_remove_test_account_copy_when_logging_out', () async {
    await UserKeyCopyStore.save('issuer', 'xauat:test:9', 'k', 'secret-test');
    await UserKeyCopyStore.removeAccount('issuer', 'xauat:undergraduate:9');
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });
}
