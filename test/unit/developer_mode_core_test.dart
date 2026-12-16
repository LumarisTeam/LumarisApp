import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ios_club_app/core/models/tile_configuration.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/core/utils/error_logger.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_app_info.dart';
import 'package:ios_club_app/features/developer/services/developer_collector.dart';
import 'package:ios_club_app/features/developer/services/developer_credentials.dart';
import 'package:ios_club_app/features/developer/services/developer_diagnostics_controller.dart';
import 'package:ios_club_app/features/developer/services/developer_export_service.dart';
import 'package:ios_club_app/features/developer/services/developer_redactor.dart';
import 'package:ios_club_app/features/developer/services/developer_reveal_vault.dart';
import 'package:ios_club_app/features/developer/services/developer_search_service.dart';
import 'package:ios_club_app/features/developer/services/developer_serializer.dart';
import 'package:ios_club_app/features/developer/services/developer_state_observer.dart';
import 'package:ios_club_app/features/education/models/login_mode.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/features/education/services/login_mode_service.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/developer_mode_store.dart';
import 'package:ios_club_app/state/map_state.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:ios_club_app/state/schedule_color_themes.dart';
import 'package:ios_club_app/state/settings_store.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _appInfo = DeveloperAppInfo(
  appName: '光序',
  version: '1.2.3',
  buildNumber: '45',
  platform: 'test',
);

DeveloperSourceDescriptor _descriptor(
  String id, {
  DeveloperSection section = DeveloperSection.business,
  String titleKey = 'developerSourceTest',
  DeveloperSensitivity sensitivity = DeveloperSensitivity.public,
}) {
  return DeveloperSourceDescriptor(
    id: id,
    section: section,
    titleKey: titleKey,
    location: 'synthetic/$id',
    readApi: 'synthetic',
    sensitivity: sensitivity,
  );
}

class _StaticSource extends DeveloperDataSource {
  _StaticSource(this.descriptor, this.handler);

  @override
  final DeveloperSourceDescriptor descriptor;
  final Future<DeveloperRawSourceResult> Function(
    DeveloperCollectionContext context,
  )
  handler;

  @override
  Future<DeveloperRawSourceResult> collect(DeveloperCollectionContext context) {
    return handler(context);
  }
}

class _SyntheticCredentialReader extends DeveloperCredentialReader {
  const _SyntheticCredentialReader(this.value, {this.throwError = false});

  final String? value;
  final bool throwError;

  @override
  Future<String?> readValue(String credentialId) async {
    if (throwError) throw StateError('synthetic credential failure');
    return value;
  }
}

class _ThrowingRedactor extends DeveloperRedactor {
  @override
  DeveloperRedactionResult redactEntry({
    required Object? rawValue,
    DeveloperSensitivity sensitivity = DeveloperSensitivity.public,
    String? rootKey,
    bool allowUnknownFields = false,
    String? credentialKey,
  }) {
    if (rootKey == 'boom') throw StateError('synthetic redactor failure');
    return super.redactEntry(
      rawValue: rawValue,
      sensitivity: sensitivity,
      rootKey: rootKey,
      allowUnknownFields: allowUnknownFields,
      credentialKey: credentialKey,
    );
  }
}

Future<void> _resetPrefs() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  await PrefsService.init();
  await PrefsService.instance.clear();
  EduHttpClientManager.resetForTest();
  DeveloperProviderObservation.instance.clear();
}

void main() {
  setUp(() async {
    await _resetPrefs();
  });

  tearDown(() async {
    await PrefsService.instance.clear();
    EduHttpClientManager.resetForTest();
    DeveloperProviderObservation.instance.clear();
  });

  group('DeveloperSerializer', () {
    test('should_serialize_known_types_explicitly', () {
      final serializer = DeveloperSerializer();
      final result = serializer.serialize(<String, Object?>{
        'date': DateTime.utc(2025, 2, 3, 4, 5, 6),
        'duration': const Duration(milliseconds: 1500),
        'color': const Color(0xFF112233),
        'section': DeveloperSection.logs,
        'binary': Uint8List.fromList(<int>[1, 2, 3]),
        'uri': Uri.parse('https://example.com/a'),
        'unsupported': Object(),
        'nonFinite': double.nan,
      });

      expect(result.truncated, isFalse);
      final value = result.value! as Map<String, Object?>;
      expect(value['date'], '2025-02-03T04:05:06.000Z');
      expect(value['duration'], 'Duration(1500ms)');
      expect(value['color'], '#FF112233');
      expect(value['section'], 'logs');
      expect(value['binary'], <String, Object?>{
        'type': 'binary',
        'byteLength': 3,
      });
      expect(value['uri'], 'https://example.com/a');
      expect(value['unsupported'], DeveloperSerializer.unsupportedMarker);
      expect(value['nonFinite'], 'NaN');
    });

    test('should_use_keyed_entries_for_non_string_map_keys', () {
      final serializer = DeveloperSerializer();
      final result = serializer.serialize(<Object?, Object?>{
        2: 'two',
        'a': 'letter',
        true: 'yes',
      });
      expect(result.value, isA<List<Object?>>());
      final entries = result.value! as List<Object?>;
      expect(entries.length, 3);
      expect(entries[0], <String, Object?>{
        'keyType': 'bool',
        'key': true,
        'value': 'yes',
      });
      expect(entries[1], <String, Object?>{
        'keyType': 'int',
        'key': 2,
        'value': 'two',
      });
      expect(entries[2], <String, Object?>{
        'keyType': 'string',
        'key': 'a',
        'value': 'letter',
      });
    });

    test('should_truncate_large_collections_and_maps_with_original_count', () {
      final serializer = DeveloperSerializer(
        maxCollectionItems: 2,
        maxMapEntries: 1,
      );
      final list = serializer.serialize(<int>[1, 2, 3, 4]);
      expect(list.value, <Object?>[1, 2]);
      expect(list.truncated, isTrue);
      expect(list.originalCount, 4);

      final map = serializer.serialize(<String, Object?>{'a': 1, 'b': 2});
      expect(map.value, <String, Object?>{'a': 1});
      expect(map.truncated, isTrue);
      expect(map.originalCount, 2);
    });

    test('should_replace_values_beyond_max_depth', () {
      Object? nested = 'leaf';
      for (var i = 0; i < 6; i++) {
        nested = <String, Object?>{'child': nested};
      }
      final serializer = DeveloperSerializer(maxDepth: 3);
      final result = serializer.serialize(nested);
      expect(result.truncated, isTrue);
      expect(
        jsonEncode(result.value),
        contains(DeveloperSerializer.maxDepthMarker),
      );
    });
  });

  group('DeveloperRedactor', () {
    final redactor = DeveloperRedactor();

    test(
      'should_mask_personal_and_credential_fields_and_expose_reveal_paths',
      () {
        final result = redactor.redactEntry(
          rawValue: <String, Object?>{
            'studentId': 'S-2025-001',
            'password': 'synthetic-password',
            'room': 'A101',
            'teacher': '合成教师',
          },
          allowUnknownFields: true,
        );
        final value = result.value! as Map<String, Object?>;
        expect(value['studentId'], DeveloperRedactor.personalMask);
        expect(value['password'], DeveloperRedactor.credentialMask);
        expect(value['room'], 'A101');
        expect(value['teacher'], DeveloperRedactor.personalMask);
        expect(
          result.revealablePaths,
          containsAll(<String>['/studentId', '/teacher']),
        );
        expect(result.revealValues['/studentId'], 'S-2025-001');
        expect(result.revealValues['/teacher'], '合成教师');
        expect(jsonEncode(value), isNot(contains('S-2025-001')));
        expect(jsonEncode(value), isNot(contains('synthetic-password')));
      },
    );

    test('should_hide_unknown_fields_unless_allowed', () {
      final hidden = redactor.redactEntry(
        rawValue: <String, Object?>{'mysteryField': 'synthetic-secret-value'},
      );
      final hiddenValue = hidden.value! as Map<String, Object?>;
      expect(hiddenValue['mysteryField'], DeveloperRedactor.hiddenMask);
      expect(
        jsonEncode(hiddenValue),
        isNot(contains('synthetic-secret-value')),
      );

      final allowed = redactor.redactEntry(
        rawValue: <String, Object?>{'mysteryField': 'visible-value'},
        allowUnknownFields: true,
      );
      expect(
        (allowed.value! as Map<String, Object?>)['mysteryField'],
        'visible-value',
      );
    });

    test('should_redact_json_inside_strings_and_url_credentials', () {
      final result = redactor.redactEntry(
        rawValue: <String, Object?>{
          'payload':
              '{"studentId":"S-JSON-1","password":"json-password","room":"B202"}',
          'url':
              'https://user:pass@example.com/api?token=query-token&page=2#frag-token',
        },
        allowUnknownFields: true,
      );
      final value = result.value! as Map<String, Object?>;
      final payload = value['payload']! as String;
      expect(payload, contains(DeveloperRedactor.personalMask));
      expect(payload, contains(DeveloperRedactor.credentialMask));
      expect(payload, isNot(contains('S-JSON-1')));
      expect(payload, isNot(contains('json-password')));
      expect(payload, contains('B202'));

      final url = value['url']! as String;
      expect(url, contains('example.com/api'));
      expect(url, isNot(contains('pass@')));
      expect(url, isNot(contains('query-token')));
      expect(url, isNot(contains('frag-token')));
      expect(url, contains('token=[credential]'));
      expect(url, contains('page=••••'));
    });

    test('should_redact_log_text_headers_emails_and_user_paths', () {
      final redacted = redactor.redactText(
        'Authorization: Bearer syntheticBearerToken123\n'
        'password=syntheticPass\n'
        'user synthetic.user@example.com\n'
        '/Users/syntheticuser/Library/app.log\n'
        'token abcdefghijklmnopqrstuvwxyz1234567890',
      );
      expect(redacted, isNot(contains('syntheticBearerToken123')));
      expect(redacted, isNot(contains('syntheticPass')));
      expect(redacted, isNot(contains('synthetic.user@example.com')));
      expect(redacted, isNot(contains('/Users/syntheticuser/')));
      expect(redacted, contains('/Users/<user>/'));
      expect(redacted, isNot(contains('abcdefghijklmnopqrstuvwxyz1234567890')));
    });

    test('should_permanently_mask_credential_entries_without_key', () {
      final result = redactor.redactEntry(
        rawValue: <String, Object?>{'configured': true, 'studentId': 'S1'},
        sensitivity: DeveloperSensitivity.credential,
      );
      expect(result.value, DeveloperRedactor.credentialMask);
      expect(result.revealValues, isEmpty);
    });

    test('should_preserve_credential_status_metadata_when_allowed', () {
      final result = redactor.redactEntry(
        rawValue: <String, Object?>{
          'credentialId': 'password',
          'configured': true,
          'sources': <String>['keychain'],
        },
        sensitivity: DeveloperSensitivity.credential,
        credentialKey: 'password',
        allowUnknownFields: true,
      );
      final value = result.value! as Map<String, Object?>;
      expect(value['configured'], isTrue);
      expect(value['credentialId'], 'password');
      expect(
        jsonEncode(value),
        isNot(contains(DeveloperRedactor.credentialMask)),
      );
    });

    test('should_mask_scalar_personal_entry_and_register_root_reveal', () {
      final result = redactor.redactEntry(
        rawValue: 'S-ROOT-1',
        sensitivity: DeveloperSensitivity.personal,
        rootKey: 'studentId',
      );
      expect(result.value, DeveloperRedactor.personalMask);
      expect(result.revealablePaths, <String>['']);
      expect(result.revealValues[''], 'S-ROOT-1');

      final nullResult = redactor.redactEntry(
        rawValue: null,
        sensitivity: DeveloperSensitivity.personal,
      );
      expect(nullResult.value, isNull);
      expect(nullResult.revealablePaths, isEmpty);
    });

    test('should_escape_pointer_keys_and_truncate_long_text', () {
      final longText = 'a' * 17000;
      final result = redactor.redactEntry(
        rawValue: <String, Object?>{
          'config': <String, Object?>{'a/b~c': longText},
        },
        allowUnknownFields: true,
      );
      final value = result.value! as Map<String, Object?>;
      final config = value['config']! as Map<String, Object?>;
      final text = config['a/b~c']! as String;
      expect(
        text.length,
        greaterThan(DeveloperCollectionLimits.maxStringLength),
      );
      expect(text, contains('[truncated: 16384 of 17000 chars]'));
      expect(result.truncated, isTrue);
      expect(result.originalSize, greaterThanOrEqualTo(17000));
    });

    test('should_redact_errors_and_truncate_long_errors', () {
      final error = redactor.redactError(
        StateError(
          'password=syntheticPass '
          'https://user:pass@example.com/a?token=syntheticToken '
          '${'x' * 600}',
        ),
      );
      expect(error, isNot(contains('syntheticPass')));
      expect(error, isNot(contains('syntheticToken')));
      expect(error, isNot(contains('pass@')));
      expect(
        error.length,
        lessThanOrEqualTo(DeveloperRedactor.maxErrorLength + 1),
      );
    });
  });

  group('DeveloperRevealVault', () {
    test('should_store_and_clear_entry_values_without_leaking', () {
      final vault = DeveloperRevealVault();
      vault.replaceEntry('s', 'e', <String, Object?>{
        '/studentId': 'S-1',
        '': <String, Object?>{'name': '合成'},
      });
      expect(vault.isEmpty, isFalse);
      expect(vault.hasReveal('s', 'e', '/studentId'), isTrue);
      expect(vault.revealText('s', 'e', '/studentId'), 'S-1');
      expect(vault.pointersFor('s', 'e'), <String>{'/studentId', ''});
      expect(vault.revealText('s', 'e', ''), contains('合成'));

      vault.clearEntry('s', 'e');
      expect(vault.hasReveal('s', 'e', '/studentId'), isFalse);
      expect(vault.revealText('s', 'e', '/studentId'), isNull);

      vault.replaceEntry('s', 'e', <String, Object?>{'/a': '1'});
      vault.replaceEntry('s', 'e', null);
      expect(vault.isEmpty, isTrue);

      vault.replaceEntry('s', 'e', <String, Object?>{'/a': '1'});
      vault.clear();
      expect(vault.isEmpty, isTrue);
    });
  });

  group('DeveloperModeStore and collection context', () {
    test('should_default_disabled_and_persist_enable_disable', () async {
      expect(readDeveloperModeEnabled(), isFalse);
      expect(
        PrefsService.instance.containsKey(PrefsKeys.DEVELOPER_MODE),
        isFalse,
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(developerModeStoreProvider).enabled, isFalse);

      await container.read(developerModeStoreProvider.notifier).enable();
      expect(container.read(developerModeStoreProvider).enabled, isTrue);
      expect(readDeveloperModeEnabled(), isTrue);
      expect(PrefsService.instance.getBool(PrefsKeys.DEVELOPER_MODE), isTrue);

      await container.read(developerModeStoreProvider.notifier).disable();
      expect(container.read(developerModeStoreProvider).enabled, isFalse);
      expect(readDeveloperModeEnabled(), isFalse);
      expect(
        const DeveloperModeState(enabled: true),
        const DeveloperModeState(enabled: true),
      );
      expect(
        const DeveloperModeState(enabled: true).hashCode,
        const DeveloperModeState(enabled: true).hashCode,
      );
      expect(
        const DeveloperModeState(enabled: true),
        isNot(const DeveloperModeState(enabled: false)),
      );
    });

    test('should_capture_context_components_and_detect_changes', () async {
      EduHttpClientManager.initialize(school: School.fallbackList.first);
      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{'studentId': 'S-CONTEXT'}),
      );
      await LoginModeService.save(LoginMode.graduate);
      final epoch = AuthSessionGuard.epoch;
      final context = DeveloperCollectionContext.capture();

      expect(context.epoch, epoch);
      expect(context.studentId, 'S-CONTEXT');
      expect(context.schoolKey, 'XAUAT@https://xauatapi.xauat.site/v1');
      expect(context.loginMode, LoginMode.graduate.name);
      expect(context.contextKey, isNot(contains('S-CONTEXT')));
      expect(context.contextKey, contains('|'));
      expect(context.isCurrent, isTrue);

      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{'studentId': 'S-CHANGED'}),
      );
      expect(context.isCurrent, isFalse);
      final changed = DeveloperCollectionContext.capture();
      expect(changed.contextKey, isNot(context.contextKey));
    });

    test('should_treat_corrupt_user_data_as_empty_student_id', () async {
      await PrefsService.instance.setString(PrefsKeys.USER_DATA, 'not-json');
      final context = DeveloperCollectionContext.capture();
      expect(context.studentId, isEmpty);
      expect(context.persistedStudentId, isEmpty);
    });
  });

  group('DeveloperCollector', () {
    test(
      'should_isolate_source_and_entry_failures_and_redact_messages',
      () async {
        final messages = <String>[];
        final collector = DeveloperCollector(
          sources: <DeveloperDataSource>[
            _StaticSource(_descriptor('good'), (_) async {
              messages.add('visited-good');
              return const DeveloperRawSourceResult(
                status: DeveloperReadStatus.success,
                entries: <DeveloperRawEntry>[
                  DeveloperRawEntry(
                    id: 'ok',
                    name: 'ok',
                    key: 'profile',
                    rawValue: <String, Object?>{
                      'studentId': 'S-SNAPSHOT',
                      'password': 'synthetic-password',
                    },
                    allowUnknownFields: true,
                  ),
                  DeveloperRawEntry(
                    id: 'bad',
                    name: 'bad',
                    key: 'boom',
                    rawValue: 'value',
                  ),
                ],
              );
            }),
            _StaticSource(_descriptor('throws'), (_) async {
              throw StateError(
                'password=synthetic-throw https://u:p@example.com/a?token=abc',
              );
            }),
          ],
          redactor: _ThrowingRedactor(),
        );

        final outcome = await collector.collect();
        expect(outcome.discarded, isFalse);
        final snapshot = outcome.snapshot!;
        expect(snapshot.schemaVersion, DeveloperSnapshot.currentSchemaVersion);
        expect(snapshot.sources.length, 2);

        final good = snapshot.sourceById('good')!;
        expect(good.status, DeveloperReadStatus.success);
        expect(good.entries.length, 2);
        final okEntry = good.entries.firstWhere((entry) => entry.id == 'ok');
        final okValue = okEntry.value! as Map<String, Object?>;
        expect(okValue['studentId'], DeveloperRedactor.personalMask);
        expect(okValue['password'], DeveloperRedactor.credentialMask);
        expect(okEntry.revealablePaths, contains('/studentId'));
        expect(
          jsonEncode(snapshot.allEntries.map((e) => e.value).toList()),
          isNot(contains('S-SNAPSHOT')),
        );
        expect(
          jsonEncode(snapshot.allEntries.map((e) => e.value).toList()),
          isNot(contains('synthetic-password')),
        );

        final badEntry = good.entries.firstWhere((entry) => entry.id == 'bad');
        expect(badEntry.status, DeveloperReadStatus.failed);
        expect(badEntry.errorMessage, contains('synthetic redactor failure'));

        final failing = snapshot.sourceById('throws')!;
        expect(failing.status, DeveloperReadStatus.failed);
        expect(failing.hasFailure, isTrue);
        expect(failing.message, isNot(contains('synthetic-throw')));
        expect(failing.message, isNot(contains('token=abc')));
      },
    );

    test('should_limit_entries_and_mark_source_truncated', () async {
      final entries = List<DeveloperRawEntry>.generate(
        DeveloperCollectionLimits.maxEntriesPerSource + 7,
        (index) => DeveloperRawEntry(
          id: 'entry-$index',
          name: 'Entry $index',
          rawValue: index,
        ),
      );
      final collector = DeveloperCollector(
        sources: <DeveloperDataSource>[
          _StaticSource(
            _descriptor('many'),
            (_) async => DeveloperRawSourceResult(
              status: DeveloperReadStatus.success,
              entries: entries,
            ),
          ),
        ],
      );
      final outcome = await collector.collect();
      final source = outcome.snapshot!.sourceById('many')!;
      expect(
        source.entries.length,
        DeveloperCollectionLimits.maxEntriesPerSource,
      );
      expect(source.truncated, isTrue);
      expect(source.originalCount, entries.length);
    });

    test('should_redact_and_truncate_source_message', () async {
      final collector = DeveloperCollector(
        sources: <DeveloperDataSource>[
          _StaticSource(
            _descriptor('message'),
            (_) async => DeveloperRawSourceResult(
              status: DeveloperReadStatus.success,
              message: 'token=synthetic-message ${'m' * 700}',
            ),
          ),
        ],
      );
      final source = (await collector.collect()).snapshot!.sources.single;
      expect(source.message, isNot(contains('synthetic-message')));
      expect(source.message!.length, lessThanOrEqualTo(501));
    });

    test('should_populate_vault_and_clear_previous_reveals', () async {
      final vault = DeveloperRevealVault();
      var reveal = 'S-FIRST';
      final collector = DeveloperCollector(
        sources: <DeveloperDataSource>[
          _StaticSource(
            _descriptor('profile', sensitivity: DeveloperSensitivity.personal),
            (_) async => DeveloperRawSourceResult(
              status: DeveloperReadStatus.success,
              entries: <DeveloperRawEntry>[
                DeveloperRawEntry(
                  id: 'profile',
                  name: 'Profile',
                  rawValue: <String, Object?>{'studentId': reveal},
                  allowUnknownFields: true,
                ),
              ],
            ),
          ),
        ],
        revealVault: vault,
      );

      await collector.collect();
      expect(vault.revealText('profile', 'profile', '/studentId'), 'S-FIRST');

      reveal = 'S-SECOND';
      await collector.collect();
      expect(vault.revealText('profile', 'profile', '/studentId'), 'S-SECOND');
      expect(vault.pointersFor('profile', 'profile'), <String>{'/studentId'});
    });

    test('should_discard_in_flight_collection_when_invalidated', () async {
      final gate = Completer<void>();
      final vault = DeveloperRevealVault();
      final collector = DeveloperCollector(
        sources: <DeveloperDataSource>[
          _StaticSource(_descriptor('slow'), (_) async {
            await gate.future;
            return const DeveloperRawSourceResult(
              status: DeveloperReadStatus.success,
              entries: <DeveloperRawEntry>[
                DeveloperRawEntry(
                  id: 'secret',
                  name: 'Secret',
                  rawValue: <String, Object?>{'studentId': 'S-SLOW'},
                  allowUnknownFields: true,
                ),
              ],
            );
          }),
        ],
        revealVault: vault,
      );

      final future = collector.collect();
      collector.invalidateInFlight();
      gate.complete();
      final outcome = await future;
      expect(outcome.discarded, isTrue);
      expect(outcome.snapshot, isNull);
      expect(vault.isEmpty, isTrue);
    });

    test('should_discard_when_context_changes_during_collect', () async {
      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{'studentId': 'S-OLD'}),
      );
      final gate = Completer<void>();
      final collector = DeveloperCollector(
        sources: <DeveloperDataSource>[
          _StaticSource(_descriptor('slow'), (_) async {
            await gate.future;
            return const DeveloperRawSourceResult(
              status: DeveloperReadStatus.success,
            );
          }),
        ],
      );

      final future = collector.collect();
      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{'studentId': 'S-NEW'}),
      );
      gate.complete();
      final outcome = await future;
      expect(outcome.discarded, isTrue);
    });

    test('should_discard_when_disabled_before_completion', () async {
      var enabled = true;
      final collector = DeveloperCollector(
        sources: <DeveloperDataSource>[
          _StaticSource(_descriptor('simple'), (_) async {
            enabled = false;
            return const DeveloperRawSourceResult(
              status: DeveloperReadStatus.success,
            );
          }),
        ],
        isEnabled: () => enabled,
      );
      final outcome = await collector.collect();
      expect(outcome.discarded, isTrue);
    });

    test('should_redact_meta_fields_and_preserve_scope', () async {
      final collector = DeveloperCollector(
        sources: <DeveloperDataSource>[
          _StaticSource(_descriptor('meta'), (_) async {
            return const DeveloperRawSourceResult(
              status: DeveloperReadStatus.success,
              entries: <DeveloperRawEntry>[
                DeveloperRawEntry(
                  id: 'm',
                  name: 'M',
                  rawValue: 'ok',
                  meta: <String, Object?>{
                    'valueHidden': true,
                    'password': 'synthetic-meta-secret',
                  },
                ),
              ],
            );
          }),
        ],
      );
      final entry =
          (await collector.collect()).snapshot!.sources.single.entries.single;
      expect(entry.meta['valueHidden'], isTrue);
      expect(entry.meta['password'], DeveloperRedactor.credentialMask);
      expect(jsonEncode(entry.meta), isNot(contains('synthetic-meta-secret')));
      expect(entry.itemCount, isNull);
    });
  });

  group('DeveloperSearchService', () {
    const search = DeveloperSearchService();

    test('should_search_name_key_and_redacted_value_with_filters', () async {
      final collector = DeveloperCollector(
        sources: <DeveloperDataSource>[
          _StaticSource(
            _descriptor('business.course', section: DeveloperSection.business),
            (_) async => const DeveloperRawSourceResult(
              status: DeveloperReadStatus.success,
              entries: <DeveloperRawEntry>[
                DeveloperRawEntry(
                  id: 'course',
                  name: '合成课程列表',
                  key: 'course_data',
                  rawValue: <String, Object?>{
                    'studentId': 'S-SEARCH-SECRET',
                    'courses': <Object?>[
                      <String, Object?>{'courseName': '高等数学', 'room': 'A101'},
                    ],
                  },
                  allowUnknownFields: true,
                ),
                DeveloperRawEntry(
                  id: 'cred',
                  name: 'Credential status',
                  key: 'credential_status',
                  rawValue: <String, Object?>{'configured': true},
                  sensitivity: DeveloperSensitivity.credential,
                  credentialKey: 'password',
                  allowUnknownFields: true,
                ),
              ],
            ),
          ),
          _StaticSource(
            _descriptor('system.custom', section: DeveloperSection.system),
            (_) async => const DeveloperRawSourceResult(
              status: DeveloperReadStatus.success,
              entries: <DeveloperRawEntry>[
                DeveloperRawEntry(
                  id: 'uniq',
                  name: 'Unique system entry',
                  rawValue: 1,
                ),
              ],
            ),
          ),
        ],
      );
      final snapshot = (await collector.collect()).snapshot!;

      expect(search.search(null, query: 'course'), isEmpty);
      final byName = search.search(snapshot, query: '合成课程');
      expect(byName.single.entry.id, 'course');
      expect(byName.single.matchedField, 'name');

      final byKey = search.search(snapshot, query: 'credential_status');
      expect(byKey.single.entry.id, 'cred');
      expect(byKey.single.matchedField, 'key');

      final byValue = search.search(snapshot, query: '高等数学');
      expect(byValue.single.entry.id, 'course');
      expect(byValue.single.matchedField, 'value');

      expect(search.search(snapshot, query: 'S-SEARCH-SECRET'), isEmpty);
      expect(
        search.search(snapshot, query: 'synthetic-raw-credential'),
        isEmpty,
      );

      final systemOnly = search.search(
        snapshot,
        section: DeveloperSection.system,
        query: '',
      );
      expect(systemOnly.single.entry.id, 'uniq');
      expect(systemOnly.single.matchedField, 'all');

      final sourceFiltered = search.search(snapshot, sourceId: 'system.custom');
      expect(sourceFiltered.length, 1);
      expect(sourceFiltered.single.source.descriptor.id, 'system.custom');
    });
  });

  group('DeveloperExportService', () {
    late Directory tempRoot;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('dev_export_test_');
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    DeveloperExportService buildService() {
      return DeveloperExportService(
        tempDirectoryResolver: () async => tempRoot,
        appInfoLoader: () async => _appInfo,
        now: () => DateTime.utc(2025, 3, 4, 5, 6, 7),
      );
    }

    Future<DeveloperSnapshot> buildSnapshot() async {
      final collector = DeveloperCollector(
        sources: <DeveloperDataSource>[
          _StaticSource(
            _descriptor('storage.prefs', section: DeveloperSection.storage),
            (_) async => const DeveloperRawSourceResult(
              status: DeveloperReadStatus.success,
              entries: <DeveloperRawEntry>[
                DeveloperRawEntry(
                  id: PrefsKeys.DEVELOPER_MODE,
                  name: 'developer_mode',
                  key: PrefsKeys.DEVELOPER_MODE,
                  rawValue: true,
                ),
                DeveloperRawEntry(
                  id: 'user_data',
                  name: 'user_data',
                  key: PrefsKeys.USER_DATA,
                  rawValue: <String, Object?>{
                    'studentId': 'S-EXPORT',
                    'password': 'synthetic-export-secret',
                  },
                  sensitivity: DeveloperSensitivity.personal,
                  allowUnknownFields: true,
                ),
              ],
            ),
          ),
        ],
      );
      return (await collector.collect()).snapshot!;
    }

    test('should_build_export_excluding_mode_key_and_raw_secrets', () async {
      final snapshot = await buildSnapshot();
      final service = buildService();
      final payload = service.buildExport(
        snapshot: snapshot,
        appInfo: _appInfo,
        exportedAt: DateTime.utc(2025, 3, 4),
      );
      expect(
        payload['schemaVersion'],
        DeveloperExportService.exportSchemaVersion,
      );
      expect(payload['exportedAt'], '2025-03-04T00:00:00.000Z');
      final sources = payload['sources']! as List<Object?>;
      final source = sources.single! as Map<String, Object?>;
      final entries = source['entries']! as List<Object?>;
      expect(
        entries.map((item) => (item! as Map<String, Object?>)['key']).toList(),
        <Object?>[PrefsKeys.USER_DATA],
      );
      final json = jsonEncode(payload);
      expect(json, isNot(contains(PrefsKeys.DEVELOPER_MODE)));
      expect(json, isNot(contains('S-EXPORT')));
      expect(json, isNot(contains('synthetic-export-secret')));
      expect((payload['app']! as Map<String, Object?>)['version'], '1.2.3');
    });

    test(
      'should_report_truncation_when_snapshot_has_truncated_entries',
      () async {
        final snapshot = DeveloperSnapshot(
          schemaVersion: DeveloperSnapshot.currentSchemaVersion,
          contextKey: DeveloperCollectionContext.capture().contextKey,
          collectedAt: DateTime.utc(2025, 1, 1),
          sessionEpoch: AuthSessionGuard.epoch,
          schoolKey: '',
          loginMode: LoginModeService.current.name,
          sources: <DeveloperSourceResult>[
            DeveloperSourceResult(
              descriptor: _descriptor('truncated'),
              status: DeveloperReadStatus.success,
              collectedAt: DateTime.utc(2025, 1, 1),
              truncated: true,
              entries: <DeveloperDataEntry>[
                DeveloperDataEntry(
                  id: 'e',
                  sourceId: 'truncated',
                  name: 'E',
                  value: 'v',
                  collectedAt: DateTime.utc(2025, 1, 1),
                  truncated: true,
                ),
              ],
            ),
          ],
        );
        final payload = buildService().buildExport(
          snapshot: snapshot,
          appInfo: _appInfo,
        );
        expect(
          (payload['truncation']! as Map<String, Object?>)['truncated'],
          isTrue,
        );
      },
    );

    test(
      'should_write_export_file_and_cleanup_only_managed_directory',
      () async {
        final snapshot = await buildSnapshot();
        final service = buildService();
        final result = await service.exportToFile(
          snapshot: snapshot,
          isEnabled: () => true,
        );
        expect(
          result.filePath,
          contains(DeveloperExportService.managedDirectoryName),
        );
        expect(await File(result.filePath).exists(), isTrue);
        expect(result.jsonString, isNot(contains('S-EXPORT')));

        final managedDir = await service.managedDirectory();
        final keepOutside = File('${tempRoot.path}/keep-me.txt');
        await keepOutside.writeAsString('unrelated');
        final nestedDir = Directory('${managedDir.path}/nested')..createSync();
        await File('${nestedDir.path}/inner.txt').writeAsString('nested');

        await service.cleanupManagedFiles();
        expect(await File(result.filePath).exists(), isFalse);
        expect(await keepOutside.exists(), isTrue);
        expect(await nestedDir.exists(), isTrue);
      },
    );

    test('should_reject_export_when_disabled_or_context_changed', () async {
      final snapshot = await buildSnapshot();
      final service = buildService();

      await expectLater(
        service.exportToFile(snapshot: snapshot, isEnabled: () => false),
        throwsA(isA<StateError>()),
      );

      await expectLater(
        service.exportToFile(snapshot: snapshot, isEnabled: () => true).then((
          _,
        ) async {
          await PrefsService.instance.setString(
            PrefsKeys.USER_DATA,
            jsonEncode(<String, Object?>{'studentId': 'S-OTHER'}),
          );
          return service.exportToFile(
            snapshot: snapshot,
            isEnabled: () => true,
          );
        }),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'context_changed',
          ),
        ),
      );
    });

    test('should_skip_cleanup_when_directory_missing', () async {
      final service = buildService();
      await expectLater(service.cleanupManagedFiles(), completes);
    });
  });

  group('DeveloperDiagnosticsController', () {
    late Directory tempRoot;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('dev_controller_test_');
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    ProviderContainer buildContainer({
      DeveloperCredentialReader? credentialReader,
    }) {
      return ProviderContainer(
        overrides: <Override>[
          developerDataSourceRegistryProvider.overrideWithValue(
            <DeveloperDataSource>[
              _StaticSource(
                _descriptor('business.profile'),
                (_) async => const DeveloperRawSourceResult(
                  status: DeveloperReadStatus.success,
                  entries: <DeveloperRawEntry>[
                    DeveloperRawEntry(
                      id: 'profile',
                      name: 'Profile',
                      key: 'user_profile',
                      rawValue: <String, Object?>{
                        'studentId': 'S-CONTROLLER-REVEAL',
                        'password': 'synthetic-controller-secret',
                        'room': 'A101',
                      },
                      allowUnknownFields: true,
                    ),
                    DeveloperRawEntry(
                      id: 'password',
                      name: 'Password credential',
                      key: 'credential_status',
                      rawValue: <String, Object?>{'configured': true},
                      sensitivity: DeveloperSensitivity.credential,
                      credentialKey: 'password',
                      allowUnknownFields: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          developerExportServiceProvider.overrideWithValue(
            DeveloperExportService(
              tempDirectoryResolver: () async => tempRoot,
              appInfoLoader: () async => _appInfo,
            ),
          ),
          if (credentialReader != null)
            developerCredentialReaderProvider.overrideWithValue(
              credentialReader,
            ),
        ],
      );
    }

    test('should_collect_reveal_export_and_clear_on_disable', () async {
      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{'studentId': 'S-CONTROLLER'}),
      );
      await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, true);
      final container = buildContainer();
      addTearDown(container.dispose);
      final states = <DeveloperDiagnosticsState>[];
      container.listen(
        developerDiagnosticsControllerProvider,
        (_, next) => states.add(next),
        fireImmediately: true,
      );
      final notifier = container.read(
        developerDiagnosticsControllerProvider.notifier,
      );

      await notifier.refresh();
      final snapshot = container
          .read(developerDiagnosticsControllerProvider)
          .snapshot;
      expect(snapshot, isNotNull);
      expect(snapshot!.sourceById('business.profile')!.entries.length, 2);
      expect(
        jsonEncode(snapshot.allEntries.map((e) => e.value).toList()),
        isNot(contains('S-CONTROLLER-REVEAL')),
      );
      expect(
        jsonEncode(snapshot.allEntries.map((e) => e.value).toList()),
        isNot(contains('synthetic-controller-secret')),
      );

      expect(
        notifier.revealPersonal('business.profile', 'profile', '/studentId'),
        'S-CONTROLLER-REVEAL',
      );
      expect(
        notifier.revealPersonal('business.profile', 'profile', '/room'),
        isNull,
      );
      expect(
        notifier.revealPersonal('missing', 'profile', '/studentId'),
        isNull,
      );

      final export = await notifier.exportSnapshot();
      expect(await File(export.filePath).exists(), isTrue);
      expect(export.jsonString, isNot(contains('S-CONTROLLER-REVEAL')));
      expect(export.jsonString, isNot(contains('synthetic-controller-secret')));
      expect(
        container.read(developerDiagnosticsControllerProvider).lastExportPath,
        export.filePath,
      );

      final epochBefore = container
          .read(developerDiagnosticsControllerProvider)
          .revealEpoch;
      await notifier.closeDeveloperMode();
      final afterClose = container.read(developerDiagnosticsControllerProvider);
      expect(afterClose.snapshot, isNull);
      expect(afterClose.revealEpoch, greaterThan(epochBefore));
      expect(readDeveloperModeEnabled(), isFalse);
      expect(await File(export.filePath).exists(), isFalse);
      expect(
        notifier.revealPersonal('business.profile', 'profile', '/studentId'),
        isNull,
      );
    });

    test(
      'should_clear_snapshot_and_managed_exports_on_session_revision',
      () async {
        await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, true);
        final container = buildContainer();
        addTearDown(container.dispose);
        container.listen(
          developerDiagnosticsControllerProvider,
          (_, _) {},
          fireImmediately: true,
        );
        final notifier = container.read(
          developerDiagnosticsControllerProvider.notifier,
        );
        await notifier.refresh();
        final export = await notifier.exportSnapshot();
        expect(await File(export.filePath).exists(), isTrue);

        AuthSessionGuard.notifyIdentityChanged();
        final after = container.read(developerDiagnosticsControllerProvider);
        expect(after.snapshot, isNull);
        expect(
          notifier.revealPersonal('business.profile', 'profile', '/studentId'),
          isNull,
        );

        var deleted = false;
        for (var i = 0; i < 50; i++) {
          if (!await File(export.filePath).exists()) {
            deleted = true;
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(deleted, isTrue);
      },
    );

    test('should_clear_reveals_when_revoked', () async {
      await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, true);
      final container = buildContainer();
      addTearDown(container.dispose);
      container.listen(
        developerDiagnosticsControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final notifier = container.read(
        developerDiagnosticsControllerProvider.notifier,
      );
      await notifier.refresh();
      expect(
        notifier.revealPersonal('business.profile', 'profile', '/studentId'),
        'S-CONTROLLER-REVEAL',
      );
      notifier.revokeReveals();
      expect(
        notifier.revealPersonal('business.profile', 'profile', '/studentId'),
        isNull,
      );
    });

    test('should_reveal_credential_on_demand_without_caching', () async {
      await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, true);
      final container = buildContainer(
        credentialReader: const _SyntheticCredentialReader(
          'synthetic-on-demand',
        ),
      );
      addTearDown(container.dispose);
      container.listen(
        developerDiagnosticsControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final notifier = container.read(
        developerDiagnosticsControllerProvider.notifier,
      );
      await notifier.refresh();

      final revealed = await notifier.revealCredential(
        sourceId: 'business.profile',
        entryId: 'password',
      );
      expect(revealed, 'synthetic-on-demand');
      expect(
        await notifier.revealCredential(
          sourceId: 'business.profile',
          entryId: 'profile',
        ),
        isNull,
      );
      expect(
        await notifier.revealCredential(
          sourceId: 'missing',
          entryId: 'password',
        ),
        isNull,
      );
      final exported = await notifier.exportSnapshot();
      expect(exported.jsonString, isNot(contains('synthetic-on-demand')));
    });

    test('should_return_null_when_credential_reader_fails_or_empty', () async {
      await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, true);
      final container = buildContainer(
        credentialReader: const _SyntheticCredentialReader(
          null,
          throwError: true,
        ),
      );
      addTearDown(container.dispose);
      container.listen(
        developerDiagnosticsControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final notifier = container.read(
        developerDiagnosticsControllerProvider.notifier,
      );
      await notifier.refresh();
      expect(
        await notifier.revealCredential(
          sourceId: 'business.profile',
          entryId: 'password',
        ),
        isNull,
      );
    });

    test('should_reject_export_when_disabled_or_context_changed', () async {
      await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, true);
      final container = buildContainer();
      addTearDown(container.dispose);
      container.listen(
        developerDiagnosticsControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final notifier = container.read(
        developerDiagnosticsControllerProvider.notifier,
      );
      await notifier.refresh();
      expect(await notifier.exportSnapshot(), isA<DeveloperExportResult>());

      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{'studentId': 'S-EXPORT-OTHER'}),
      );
      await expectLater(
        notifier.exportSnapshot(),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'context_changed',
          ),
        ),
      );

      await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, false);
      await expectLater(
        notifier.exportSnapshot(),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'developer_mode_disabled',
          ),
        ),
      );
    });

    test('should_recollect_after_session_context_change', () async {
      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{'studentId': 'S-A'}),
      );
      await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, true);
      final container = buildContainer();
      addTearDown(container.dispose);
      container.listen(
        developerDiagnosticsControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final notifier = container.read(
        developerDiagnosticsControllerProvider.notifier,
      );
      await notifier.ensureCollected();
      expect(
        container.read(developerDiagnosticsControllerProvider).snapshot,
        isNotNull,
      );
      await PrefsService.instance.setString(
        PrefsKeys.USER_DATA,
        jsonEncode(<String, Object?>{'studentId': 'S-B'}),
      );
      AuthSessionGuard.invalidate();
      expect(
        container.read(developerDiagnosticsControllerProvider).snapshot,
        isNull,
      );
      await notifier.ensureCollected();
      final snapshot = container
          .read(developerDiagnosticsControllerProvider)
          .snapshot!;
      expect(snapshot.contextKey, isNot(contains('S-B')));
      expect(snapshot.contextKey, isNot(contains('S-A')));
      expect(
        container.read(developerDiagnosticsControllerProvider).isCollecting,
        isFalse,
      );
    });

    test('should_not_collect_when_disabled', () async {
      final container = buildContainer();
      addTearDown(container.dispose);
      container.listen(
        developerDiagnosticsControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final notifier = container.read(
        developerDiagnosticsControllerProvider.notifier,
      );
      await notifier.ensureCollected();
      expect(
        container.read(developerDiagnosticsControllerProvider).snapshot,
        isNull,
      );
    });
  });

  group('DeveloperAppInfo and credentials read-only', () {
    test('should_return_error_type_when_package_info_fails', () async {
      const channel = MethodChannel('dev.fluttercommunity.plus/package_info');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'synthetic_failure');
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final info = await loadDeveloperAppInfo();
      expect(info.error, 'PlatformException');
      expect(info.version, isNull);
      expect(info.platform, isNotEmpty);
    });

    test('should_load_package_info_and_expose_explicit_json', () async {
      PackageInfo.setMockInitialValues(
        appName: '光序测试',
        packageName: 'ios_club_app',
        version: '9.8.7',
        buildNumber: '66',
        buildSignature: '',
      );
      final info = await loadDeveloperAppInfo();
      expect(info.appName, '光序测试');
      expect(info.version, '9.8.7');
      expect(info.buildNumber, '66');
      expect(info.error, isNull);
      expect(info.toJson()['platform'], info.platform);
    });

    test('should_inspect_keychain_fallback_and_prefs_without_writes', () async {
      const channel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final calls = <MethodCall>[];
      final secureStore = <String, String>{'password': 'synthetic-keychain-pw'};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            final key = call.arguments['key'] as String;
            if (call.method == 'containsKey') {
              return secureStore.containsKey(key);
            }
            if (call.method == 'read') {
              return secureStore[key];
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      await PrefsService.instance.setString(
        PrefsKeys.USERNAME,
        'synthetic-legacy-user',
      );
      await PrefsService.instance.setString(
        SecureStorageService.fallbackPrefKey('luminous_mcp_token'),
        'synthetic-fallback-token',
      );

      const reader = DeveloperCredentialReader();
      final specs = <String, DeveloperCredentialSpec>{
        for (final spec in DeveloperCredentialRegistry.specs) spec.id: spec,
      };

      final inspectStart = calls.length;
      final password = await reader.inspect(specs['password']!);
      expect(password.configured, isFalse);
      expect(password.exists, isTrue);
      expect(password.hasPresence, isTrue);
      expect(password.contentStatus, 'unknown');
      expect(password.readFailed, isFalse);
      expect(password.sources, <String>['keychain']);
      expect(password.toMetadata()['configured'], isFalse);
      expect(password.toMetadata()['exists'], isTrue);
      expect(password.toMetadata()['contentStatus'], 'unknown');
      expect(
        calls
            .skip(inspectStart)
            .every((call) => call.method == 'containsKey'),
        isTrue,
      );
      expect(await reader.readValue('password'), 'synthetic-keychain-pw');

      final username = await reader.inspect(specs['username']!);
      expect(username.configured, isFalse);
      expect(username.exists, isTrue);
      expect(username.contentStatus, 'unknown');
      expect(username.sources, <String>['shared_preferences']);
      expect(await reader.readValue('username'), 'synthetic-legacy-user');

      final mcpToken = await reader.inspect(specs['mcp_token']!);
      expect(mcpToken.configured, isFalse);
      expect(mcpToken.exists, isTrue);
      expect(mcpToken.contentStatus, 'unknown');
      expect(mcpToken.sources, <String>['macos_fallback']);
      expect(await reader.readValue('mcp_token'), 'synthetic-fallback-token');

      expect(calls, isNotEmpty);
      expect(
        calls.every(
          (call) => call.method == 'containsKey' || call.method == 'read',
        ),
        isTrue,
      );
      expect(
        calls.where((call) => call.method == 'read').map((call) => call.arguments),
        isNotEmpty,
      );
    });

    test('should_report_credential_read_failure_without_raw_error', () async {
      const channel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'synthetic_secure_failure');
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      const reader = DeveloperCredentialReader();
      final spec = DeveloperCredentialRegistry.specs.firstWhere(
        (item) => item.id == 'payment_password',
      );
      final status = await reader.inspect(spec);
      expect(status.configured, isFalse);
      expect(status.readFailed, isTrue);
      expect(status.sources, isEmpty);
      expect(await reader.readValue('payment_password'), isNull);
    });
  });

  group('DeveloperStateObserver', () {
    test('should_not_activate_providers_and_only_record_read_stores', () async {
      final observation = DeveloperProviderObservation.instance;
      final container = ProviderContainer(
        observers: <ProviderObserver>[DeveloperStateObserver(observation)],
      );
      addTearDown(container.dispose);

      expect(observation.hasAnyObservedState(), isFalse);
      expect(observation.snapshotObservedStores(), isEmpty);

      final settings = container.read(settingsStoreProvider);
      expect(observation.hasAnyObservedState(), isTrue);
      final observed = observation.snapshotObservedStores();
      expect(observed.map((item) => item.key), contains('settings'));
      final settingsSnapshot = observed
          .firstWhere((item) => item.key == 'settings')
          .toJson();
      expect(settingsSnapshot['title'], 'settingsStore');
      final state = settingsSnapshot['state']! as Map<String, Object?>;
      expect(state['isRemind'], settings.isRemind);
      expect(state['themeMode'], settings.themeMode.name);
      expect(DeveloperProviderObservation.trackedStoreOrder, contains('user'));

      observation.onProviderFailed(settingsStoreProvider, StateError('x'));
      final failed = observation.snapshotObservedStores().firstWhere(
        (item) => item.key == 'settings',
      );
      expect((failed.value! as Map<String, Object?>)['failed'], isTrue);

      observation.onProviderDisposed(settingsStoreProvider);
      expect(observation.snapshotObservedStores(), isEmpty);
      observation.clear();
      expect(observation.hasAnyObservedState(), isFalse);
    });

    test('should_serialize_every_registered_store_state_explicitly', () {
      final observedAt = DateTime.utc(2026, 12, 16, 8);
      DeveloperObservedStore observed(String key, Object? value) {
        return DeveloperObservedStore(
          key: key,
          title: key,
          value: value,
          observedAt: observedAt,
        );
      }

      Map<String, Object?> stateOf(String key, Object? value) {
        return observed(key, value).toJson()['state']! as Map<String, Object?>;
      }

      final schedule = stateOf(
        'schedule',
        const ScheduleState(
          currentWeek: 9,
          maxWeek: 16,
          isLoading: false,
          height: 60,
          showTomorrow: true,
          weekNow: 3,
        ),
      );
      expect(schedule['courseBuckets'], 0);
      expect(schedule['currentCourses'], isEmpty);
      expect(schedule['height'], 60);

      final course = stateOf('course', const CourseState(ignoreCourses: ['A']));
      expect(course['ignoreCourses'], <String>['A']);

      final user = stateOf(
        'user',
        UserState(
          isLogin: true,
          userData: UserData(studentId: 'S-STORE', cookie: 'synthetic-cookie'),
        ),
      );
      expect(user['isLogin'], isTrue);
      final userData = user['userData']! as Map<String, Object?>;
      expect(userData['studentId'], DeveloperRedactor.personalMask);
      expect(userData['cookie'], DeveloperRedactor.credentialMask);

      final settings = stateOf(
        'settings',
        const SettingsState(
          isRemind: true,
          remindTime: 30,
          pageIndex: 3,
          showCourseGrid: true,
          schoolId: 'XAUAT',
        ),
      );
      expect(settings['isRemind'], isTrue);
      expect(settings['remindTime'], 30);
      expect(settings['pageIndex'], 3);
      expect(settings['showCourseGrid'], isTrue);
      expect(settings['themeMode'], 'system');
      expect(settings['themeColor'], 'blue');
      expect(settings['schoolId'], 'XAUAT');

      final school = stateOf(
        'school',
        SchoolStoreState(
          errorMessage: 'synthetic school error',
          school: School.fallbackList.first,
        ),
      );
      expect(school['errorMessage'], 'synthetic school error');
      expect((school['school']! as Map<String, Object?>)['code'], 'XAUAT');

      final electricity = stateOf(
        'electricity',
        const ElectricityState(
          hasData: true,
          electricity: 12.5,
          tiles: <String>['electricity'],
        ),
      );
      expect(electricity['electricity'], 12.5);
      expect(electricity['tiles'], <String>['electricity']);

      final payment = stateOf(
        'payment',
        const PaymentState(
          errorMessage: 'synthetic payment error',
          password: 'synthetic-payment-secret',
          totalRecharge: 100,
          isShowTile: true,
        ),
      );
      expect(payment['password'], DeveloperRedactor.credentialMask);
      expect(payment['errorMessage'], 'synthetic payment error');
      expect(payment['totalRecharge'], 100);

      final busTile = stateOf(
        'busTile',
        const BusTileState(isLoading: false, busCount: 3),
      );
      expect(busTile['busCount'], 3);

      final tileEdit = stateOf(
        'tileEdit',
        TileEditState(
          isEditMode: true,
          config: TileConfigurationList(
            configurations: const <TileConfiguration>[],
            lastModified: observedAt,
          ),
        ),
      );
      expect(tileEdit['isEditMode'], isTrue);
      expect(
        (tileEdit['config']! as Map<String, Object?>)['configurations'],
        [],
      );

      final busPage = stateOf(
        'busPage',
        const BusPageState(
          selectedDate: '2026-12-16',
          selectedCampus: 'XAUAT',
          campusOptions: <String>['XAUAT'],
          errorMessage: 'synthetic bus error',
          tiles: <String>['bus'],
        ),
      );
      expect(busPage['selectedCampus'], 'XAUAT');
      expect(busPage['errorMessage'], 'synthetic bus error');

      final program = stateOf(
        'program',
        const ProgramState(
          isError: true,
          errorMessage: 'synthetic program error',
        ),
      );
      expect(program['isError'], isTrue);
      expect(program['errorMessage'], 'synthetic program error');

      final map = stateOf(
        'map',
        MapState(
          currentLocation: const LatLng(34.2, 108.9),
          campusPOIs: const <CampusPOI>[
            CampusPOI(
              name: 'Synthetic POI',
              description: 'synthetic',
              position: LatLng(34.3, 108.8),
            ),
          ],
          searchQuery: 'poi',
        ),
      );
      expect(
        (map['currentLocation']! as Map<String, Object?>)['latitude'],
        34.2,
      );
      expect(map['poiCount'], 1);

      final style = stateOf(
        'scheduleStyle',
        ScheduleStyleState(
          borderStyle: ScheduleBorderStyle.dashed,
          customColorPoolThemes: <String, ScheduleColorTheme>{
            'synthetic': ScheduleColorTheme(
              name: 'Synthetic Theme',
              colors: const [Color(0xFF112233)],
            ),
          },
          courseColorOverrides: const <String, Color>{'A': Color(0xFF445566)},
        ),
      );
      expect(style['borderStyle'], 'dashed');
      expect(
        (style['customColorPoolThemes']! as Map<String, Object?>).keys,
        contains('synthetic'),
      );

      final auth = stateOf(
        'authState',
        const AuthStateView(
          authState: AuthState.relogging,
          relogMessage: 'synthetic relog',
        ),
      );
      expect(auth['authState'], 'relogging');
      expect(auth['relogMessage'], 'synthetic relog');

      expect(stateOf('unknownStore', 1), <String, Object?>{
        'store': 'unknownStore',
      });
    });

    test('should_forward_provider_lifecycle_callbacks_to_observation', () {
      final observation = DeveloperProviderObservation.instance;
      final observer = DeveloperStateObserver(observation);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      const settings = SettingsState(isShowTomorrow: true);

      observer.didAddProvider(settingsStoreProvider, settings, container);
      expect(observation.hasAnyObservedState(), isTrue);
      observer.didUpdateProvider(
        settingsStoreProvider,
        null,
        settings,
        container,
      );
      expect(
        observation.snapshotObservedStores().map((item) => item.key),
        contains('settings'),
      );

      observer.providerDidFail(
        settingsStoreProvider,
        StateError('synthetic observer failure'),
        StackTrace.current,
        container,
      );
      final failed = observation.snapshotObservedStores().firstWhere(
        (item) => item.key == 'settings',
      );
      expect((failed.value! as Map<String, Object?>)['failed'], isTrue);

      observer.didDisposeProvider(settingsStoreProvider, container);
      expect(observation.snapshotObservedStores(), isEmpty);
    });

    test('should_render_known_store_snapshots_for_observer', () async {
      final observation = DeveloperProviderObservation.instance;
      observation.onProvider(
        userStoreProvider,
        UserState(
          isLogin: true,
          userData: UserData(studentId: 'S-STORE', cookie: 'synthetic-cookie'),
        ),
      );
      final userItem = observation
          .snapshotObservedStores()
          .firstWhere((item) => item.key == 'user')
          .toJson();
      final state = userItem['state']! as Map<String, Object?>;
      final userData = state['userData']! as Map<String, Object?>;
      expect(userData['studentId'], DeveloperRedactor.personalMask);
      expect(userData['cookie'], DeveloperRedactor.credentialMask);
      final redacted = DeveloperRedactor().redactEntry(
        rawValue: state,
        allowUnknownFields: true,
      );
      expect(jsonEncode(redacted.value), isNot(contains('synthetic-cookie')));
      expect(jsonEncode(redacted.value), isNot(contains('S-STORE')));
    });
  });

  group('ErrorLogger.previewLogs', () {
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');

    Future<Directory> prepareDirectory() async {
      final directory = await Directory.systemTemp.createTemp(
        'developer_logger_test_',
      );
      addTearDown(() async {
        if (await directory.exists()) {
          await directory.delete(recursive: true);
        }
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, (call) async {
            expect(call.method, 'getApplicationDocumentsDirectory');
            return directory.path;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathChannel, null),
      );
      return directory;
    }

    test('should_report_missing_log_without_creating_file', () async {
      final directory = await prepareDirectory();
      final preview = await ErrorLogger.previewLogs(maxBytes: 16);
      expect(preview.exists, isFalse);
      expect(preview.sizeBytes, 0);
      expect(preview.readBytes, 0);
      expect(preview.truncated, isFalse);
      expect(preview.content, isNull);
      expect(preview.path, '${directory.path}/app_errors.log');
      expect(await File(preview.path).exists(), isFalse);
    });

    test('should_read_only_tail_and_leave_synthetic_log_unchanged', () async {
      final directory = await prepareDirectory();
      final file = File('${directory.path}/app_errors.log');
      final original = 'older synthetic line\nnewer synthetic-tail\n';
      await file.writeAsString(original);
      final maxBytes = 12;
      final expectedTail = utf8
          .encode(original)
          .sublist(utf8.encode(original).length - maxBytes);

      final preview = await ErrorLogger.previewLogs(maxBytes: maxBytes);
      expect(preview.exists, isTrue);
      expect(preview.sizeBytes, utf8.encode(original).length);
      expect(preview.readBytes, maxBytes);
      expect(preview.truncated, isTrue);
      expect(preview.content, utf8.decode(expectedTail));
      expect(await file.readAsString(), original);
    });

    test('should_decode_malformed_utf8_tail_without_throwing', () async {
      final directory = await prepareDirectory();
      final file = File('${directory.path}/app_errors.log');
      await file.writeAsBytes(<int>[
        ...utf8.encode('head\n'),
        0xFF,
        0xFE,
        ...utf8.encode('tail'),
      ]);

      final preview = await ErrorLogger.previewLogs(maxBytes: 1024);
      expect(preview.exists, isTrue);
      expect(preview.truncated, isFalse);
      expect(preview.readBytes, preview.sizeBytes);
      expect(preview.content, contains('\uFFFD'));
      expect(await file.length(), preview.sizeBytes);
    });
  });
}
