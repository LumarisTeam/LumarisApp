import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/features/user_keys/user_key_copy_store.dart';

/// 走真实的插件通道，检查传给原生端的选项。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final options = <Map<dynamic, dynamic>>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    options.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      options.add((call.arguments as Map)['options'] as Map);
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  // Android 插件按命名空间缓存实例，共用默认空间时先访问的一方决定键前缀。
  test('should_store_android_copies_outside_the_credential_space', () async {
    await UserKeyCopyStore.save('issuer', 'a', '1', 'secret');
    expect(options, isNotEmpty);
    for (final option in options) {
      expect(option['storageNamespace'], 'user_key_copies');
      expect(option['preferencesKeyPrefix'], isEmpty);
    }

    options.clear();
    await SecureStorageService.instance.read(key: 'username');
    expect(options.single['storageNamespace'], isEmpty);
    expect(options.single['preferencesKeyPrefix'], isEmpty);
  });
}
