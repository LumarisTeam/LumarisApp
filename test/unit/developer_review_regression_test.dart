import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/secure_storage_service.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/features/developer/models/developer_models.dart';
import 'package:ios_club_app/features/developer/services/developer_app_info.dart';
import 'package:ios_club_app/features/developer/services/developer_collector.dart';
import 'package:ios_club_app/features/developer/services/developer_credentials.dart';
import 'package:ios_club_app/features/developer/services/developer_diagnostics_controller.dart';
import 'package:ios_club_app/features/developer/services/developer_export_service.dart';
import 'package:ios_club_app/features/developer/services/developer_redactor.dart';
import 'package:ios_club_app/features/developer/services/developer_search_service.dart';
import 'package:ios_club_app/features/developer/services/developer_serializer.dart';
import 'package:ios_club_app/features/developer/services/developer_state_observer.dart';
import 'package:ios_club_app/features/education/models/user_data.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/education/services/edu_http_client_manager.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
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
  DeveloperSensitivity sensitivity = DeveloperSensitivity.public,
}) {
  return DeveloperSourceDescriptor(
    id: id,
    section: DeveloperSection.business,
    titleKey: 'developerSourceTest',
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

class _CountingJsonValue {
  int encodeCount = 0;

  Object? toJson() {
    encodeCount++;
    return <String, Object?>{'note': 'searchable synthetic value'};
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
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await _resetPrefs();
  });

  tearDown(() async {
    await PrefsService.instance.clear();
    EduHttpClientManager.resetForTest();
    DeveloperProviderObservation.instance.clear();
  });

  group('MF-1 collector label, key and meta redaction', () {
    test(
      'should_redact_entry_name_key_error_message_and_meta_before_snapshot',
      () async {
        final collector = DeveloperCollector(
          sources: <DeveloperDataSource>[
            _StaticSource(_descriptor('mf1'), (_) async {
              return const DeveloperRawSourceResult(
                status: DeveloperReadStatus.success,
                entries: <DeveloperRawEntry>[
                  DeveloperRawEntry(
                    id: 'name_entry',
                    name:
                        'GET https://user:pass@example.com/course?token=synthetic-name-token',
                    key: 'visible_label',
                    rawValue: <String, Object?>{'text': 'safe'},
                  ),
                  DeveloperRawEntry(
                    id: 'key_entry',
                    name: 'Contact entry',
                    key: 'contact synthetic.key@example.com',
                    rawValue: <String, Object?>{'text': 'safe'},
                  ),
                  DeveloperRawEntry(
                    id: 'error_entry',
                    name: 'Error entry',
                    key: 'error_label',
                    rawValue: null,
                    status: DeveloperReadStatus.failed,
                    errorMessage:
                        'Authorization: Bearer synthetic-entry-error-token',
                  ),
                  DeveloperRawEntry(
                    id: 'meta_entry',
                    name: 'Meta entry',
                    key: 'meta_label',
                    rawValue: <String, Object?>{'text': 'safe'},
                    meta: <String, Object?>{
                      'password': 'synthetic-meta-password',
                      'path':
                          'https://user:pass@example.com/meta?token=synthetic-meta-url-token',
                      'note': 'token=synthetic-meta-note-token',
                    },
                  ),
                ],
              );
            }),
          ],
        );

        final snapshot = (await collector.collect()).snapshot!;
        final entries = <String, DeveloperDataEntry>{
          for (final entry in snapshot.sources.single.entries) entry.id: entry,
        };

        final nameEntry = entries['name_entry']!;
        expect(nameEntry.name, isNot(contains('synthetic-name-token')));
        expect(nameEntry.name, isNot(contains('pass@')));
        expect(nameEntry.name, contains('example.com/course'));
        expect(nameEntry.key, 'visible_label');

        final keyEntry = entries['key_entry']!;
        expect(keyEntry.key, isNot(contains('synthetic.key@example.com')));
        expect(keyEntry.key, contains(DeveloperRedactor.personalMask));

        final errorEntry = entries['error_entry']!;
        expect(
          errorEntry.errorMessage,
          isNot(contains('synthetic-entry-error-token')),
        );
        expect(
          errorEntry.errorMessage,
          contains(DeveloperRedactor.credentialMask),
        );

        final metaEntry = entries['meta_entry']!;
        expect(metaEntry.meta['password'], DeveloperRedactor.credentialMask);
        final metaJson = jsonEncode(metaEntry.meta);
        expect(metaJson, isNot(contains('synthetic-meta-password')));
        expect(metaJson, isNot(contains('synthetic-meta-url-token')));
        expect(metaJson, isNot(contains('synthetic-meta-note-token')));
        expect(metaJson, isNot(contains('pass@')));

        final snapshotJson = jsonEncode(
          snapshot.allEntries.map((entry) => entry.value).toList(),
        );
        expect(snapshotJson, isNot(contains('synthetic-name-token')));
        expect(snapshotJson, isNot(contains('synthetic-entry-error-token')));
      },
    );

    test(
      'should_redact_catch_branch_labels_and_meta_when_redactor_throws',
      () async {
        final collector = DeveloperCollector(
          sources: <DeveloperDataSource>[
            _StaticSource(_descriptor('mf1_catch'), (_) async {
              return const DeveloperRawSourceResult(
                status: DeveloperReadStatus.success,
                entries: <DeveloperRawEntry>[
                  DeveloperRawEntry(
                    id: 'bad',
                    name: 'name token=synthetic-catch-name-token',
                    key: 'boom',
                    rawValue: <String, Object?>{
                      'password': 'synthetic-catch-raw-password',
                    },
                    meta: <String, Object?>{
                      'password': 'synthetic-catch-meta-password',
                      'note': 'token=synthetic-catch-meta-token',
                    },
                  ),
                ],
              );
            }),
          ],
          redactor: _ThrowingRedactor(),
        );

        final snapshot = (await collector.collect()).snapshot!;
        final entry = snapshot.sources.single.entries.single;
        expect(entry.status, DeveloperReadStatus.failed);
        expect(entry.value, isNull);
        expect(entry.name, isNot(contains('synthetic-catch-name-token')));
        expect(entry.key, 'boom');
        expect(entry.errorMessage, contains('synthetic redactor failure'));
        expect(entry.meta['password'], DeveloperRedactor.credentialMask);
        final metaJson = jsonEncode(entry.meta);
        expect(metaJson, isNot(contains('synthetic-catch-meta-password')));
        expect(metaJson, isNot(contains('synthetic-catch-meta-token')));
        expect(metaJson, isNot(contains('synthetic-catch-raw-password')));
      },
    );
  });

  group('MF-3 state observer hardening', () {
    test(
      'should_serialize_failed_maps_for_every_tracked_store_without_casting',
      () {
        final observedAt = DateTime.utc(2026, 12, 16, 9);
        for (final key in DeveloperProviderObservation.trackedStoreOrder) {
          final failed = DeveloperObservedStore(
            key: key,
            title: key,
            value: const <String, Object?>{
              'failed': true,
              'errorType': 'StateError',
            },
            observedAt: observedAt,
          );
          expect(failed.toJson()['state'], const <String, Object?>{
            'failed': true,
            'errorType': 'StateError',
          }, reason: key);

          final corrupt = DeveloperObservedStore(
            key: key,
            title: key,
            value: 'not-a-real-state',
            observedAt: observedAt,
          );
          expect(corrupt.toJson()['state'], <String, Object?>{
            'store': key,
          }, reason: key);
        }

        final observation = DeveloperProviderObservation.instance;
        observation.onProvider(settingsStoreProvider, const <String, Object?>{
          'failed': true,
          'errorType': 'StateError',
        });
        final observed = observation.snapshotObservedStores().single;
        expect(observed.value, isA<Map<String, Object?>>());
        expect(observed.toJson()['state'], const <String, Object?>{
          'failed': true,
          'errorType': 'StateError',
        });
      },
    );

    test(
      'should_store_only_serialized_maps_and_clear_on_session_revision',
      () async {
        final observation = DeveloperProviderObservation.instance;
        observation.onProvider(
          userStoreProvider,
          UserState(
            isLogin: true,
            userData: UserData(
              studentId: 'S-OBSERVER-RAW',
              cookie: 'synthetic-observer-cookie',
            ),
          ),
        );

        final snapshot = observation.snapshotObservedStores();
        expect(snapshot, hasLength(1));
        final store = snapshot.single;
        expect(store.serializedState, isA<Map<String, Object?>>());
        expect(store.value, isA<Map<String, Object?>>());
        final encoded = jsonEncode(store.toJson());
        expect(encoded, isNot(contains('S-OBSERVER-RAW')));
        expect(encoded, isNot(contains('synthetic-observer-cookie')));

        AuthSessionGuard.notifyIdentityChanged();
        expect(observation.hasAnyObservedState(), isFalse);
        expect(observation.snapshotObservedStores(), isEmpty);

        observation.onProvider(settingsStoreProvider, const <String, Object?>{
          'failed': true,
          'errorType': 'StateError',
        });
        expect(
          observation.snapshotObservedStores().single.toJson()['state'],
          const <String, Object?>{'failed': true, 'errorType': 'StateError'},
        );

        AuthSessionGuard.invalidate();
        expect(observation.hasAnyObservedState(), isFalse);
        expect(observation.snapshotObservedStores(), isEmpty);
      },
    );
  });

  group('MF-4 redactor bypass regressions', () {
    final redactor = DeveloperRedactor();

    test('should_keep_every_known_field_normalized_lowercase', () {
      expect(
        DeveloperRedactor.knownFields.every(
          (field) => DeveloperRedactor.normalizeKey(field) == field,
        ),
        isTrue,
      );
    });

    test(
      'should_redact_url_path_userinfo_plain_query_and_fragment_credentials',
      () {
        final result = redactor.redactEntry(
          rawValue: <String, Object?>{
            'url':
                'https://user:pass@example.com/Users/syntheticuser/file?flag&token=synthetic-query-token&page=2#synthetic-fragment-token',
            'avatarUrl':
                'https://example.com/users/synthetic.user@example.com/photo',
          },
          allowUnknownFields: true,
        );
        final value = result.value! as Map<String, Object?>;
        final url = value['url']! as String;
        expect(url, contains('example.com/Users/<user>/file'));
        expect(url, isNot(contains('pass@')));
        expect(url, isNot(contains('syntheticuser')));
        expect(url, isNot(contains('synthetic-query-token')));
        expect(url, isNot(contains('synthetic-fragment-token')));
        expect(url, isNot(contains('flag')));
        expect(url, contains('?${DeveloperRedactor.credentialMask}&'));
        expect(url, contains('token=${DeveloperRedactor.credentialMask}'));
        expect(url, contains('page=${DeveloperRedactor.queryValueMask}'));
        expect(url, endsWith('#${DeveloperRedactor.credentialMask}'));

        final avatar = value['avatarUrl']! as String;
        expect(avatar, isNot(contains('synthetic.user@example.com')));
        expect(avatar, contains(DeveloperRedactor.personalMask));

        final noScheme = redactor.redactUrlString(
          'synthetic/path?plain-query-secret#fragment-secret',
        );
        expect(noScheme, isNot(contains('plain-query-secret')));
        expect(noScheme, isNot(contains('fragment-secret')));
        expect(noScheme, contains(DeveloperRedactor.credentialMask));
      },
    );

    test('should_hide_oversized_json_and_stop_at_max_depth_in_nested_json', () {
      final oversized = '{"password":"${'x' * 270000}"}';
      expect(
        oversized.length,
        greaterThan(DeveloperCollectionLimits.maxJsonParseLength),
      );
      final oversizedResult = redactor.redactEntry(
        rawValue: <String, Object?>{'payload': oversized},
        allowUnknownFields: true,
      );
      final oversizedValue = oversizedResult.value! as Map<String, Object?>;
      expect(oversizedValue['payload'], DeveloperRedactor.hiddenMask);
      expect(oversizedResult.truncated, isTrue);
      expect(oversizedResult.originalSize, greaterThan(oversized.length - 1));

      Object nested = <String, Object?>{
        'password': 'synthetic-deep-json-password',
      };
      for (var i = 0; i < DeveloperCollectionLimits.maxDepth + 3; i++) {
        nested = <String, Object?>{'data': nested};
      }
      final nestedResult = redactor.redactEntry(
        rawValue: jsonEncode(nested),
        allowUnknownFields: true,
      );
      final nestedText = nestedResult.value! as String;
      expect(nestedText, isNot(contains('synthetic-deep-json-password')));
      expect(nestedText, contains(DeveloperSerializer.maxDepthMarker));
      expect(nestedResult.truncated, isTrue);

      final shallowResult = redactor.redactEntry(
        rawValue: '{"data":{"data":{"password":"synthetic-shallow-password"}}}',
        allowUnknownFields: true,
      );
      expect(
        shallowResult.value! as String,
        isNot(contains('synthetic-shallow-password')),
      );
      expect(
        shallowResult.value! as String,
        contains(DeveloperRedactor.credentialMask),
      );
    });

    test('should_mask_quoted_spaced_and_suffixed_key_value_pairs_in_text', () {
      final redacted = redactor.redactText(
        '"password": "my synthetic secret pass"\n'
        'luminous_mcp_token = "suffix synthetic token value"\n'
        'refresh_password=synthetic-refresh-secret\n'
        "client_secret: 'quoted synthetic client secret'",
      );
      expect(redacted, isNot(contains('my synthetic secret pass')));
      expect(redacted, isNot(contains('suffix synthetic token value')));
      expect(redacted, isNot(contains('synthetic-refresh-secret')));
      expect(redacted, isNot(contains('quoted synthetic client secret')));
      expect(
        DeveloperRedactor.credentialMask.allMatches(redacted).length,
        greaterThanOrEqualTo(4),
      );

      final malformed = redactor.redactText(
        '{"password":"synthetic-malformed-secret" bad}',
      );
      expect(malformed, isNot(contains('synthetic-malformed-secret')));
      expect(malformed, contains(DeveloperRedactor.credentialMask));
    });

    test('should_mask_credential_root_before_personal_scalar_reveal', () {
      final scalar = redactor.redactEntry(
        rawValue: 'synthetic-root-secret',
        sensitivity: DeveloperSensitivity.personal,
        rootKey: 'password',
      );
      expect(scalar.value, DeveloperRedactor.credentialMask);
      expect(scalar.revealablePaths, isEmpty);
      expect(scalar.revealValues, isEmpty);

      final suffixed = redactor.redactEntry(
        rawValue: <String, Object?>{
          'studentId': 'S-ROOT-CREDENTIAL',
          'note': 'safe',
        },
        sensitivity: DeveloperSensitivity.personal,
        rootKey: 'luminous_mcp_token',
      );
      expect(suffixed.value, DeveloperRedactor.credentialMask);
      expect(suffixed.revealablePaths, isEmpty);
      expect(suffixed.revealValues, isEmpty);
    });
  });

  group('MF-6 school context and export cleanup', () {
    test('should_notify_identity_revision_only_when_school_config_changes', () {
      final original = School.fallbackList.first;
      final manager = EduHttpClientManager.initialize(school: original);
      addTearDown(EduHttpClientManager.resetForTest);
      var notifications = 0;
      void listener() => notifications++;
      AuthSessionGuard.revision.addListener(listener);
      addTearDown(() => AuthSessionGuard.revision.removeListener(listener));

      manager.updateSchoolConfig(
        School(
          code: original.code,
          name: 'Synthetic Rename',
          website: original.website,
          features: original.features,
          createdAt: original.createdAt,
          updatedAt: original.updatedAt,
        ),
      );
      expect(notifications, 0);
      expect(EduHttpClientManager.instance.baseUrl, original.website);

      final other = School(
        code: 'SYNTH-OTHER',
        name: 'Synthetic Other',
        website: 'https://other.synthetic.example/v1',
        features: original.features,
        createdAt: original.createdAt,
        updatedAt: original.updatedAt,
      );
      manager.updateSchoolConfig(other);
      expect(notifications, 1);
      expect(EduHttpClientManager.instance.baseUrl, other.website);
    });

    test(
      'should_fallback_to_school_id_and_digest_student_id_in_context',
      () async {
        await PrefsService.instance.setString(
          PrefsKeys.SCHOOL_ID,
          'SYNTH-SCHOOL-ID',
        );
        await PrefsService.instance.setString(
          PrefsKeys.USER_DATA,
          jsonEncode(<String, Object?>{'studentId': 'S-CONTEXT-PLAINTEXT'}),
        );

        final first = DeveloperCollectionContext.capture();
        expect(first.schoolKey, 'school_id:SYNTH-SCHOOL-ID');
        expect(first.contextKey, isNot(contains('S-CONTEXT-PLAINTEXT')));
        final digest = first.contextKey.split('|')[1];
        expect(digest, hasLength(16));
        expect(RegExp(r'^[0-9a-f]{16}$').hasMatch(digest), isTrue);

        final same = DeveloperCollectionContext.capture();
        expect(same.contextKey, first.contextKey);

        await PrefsService.instance.setString(
          PrefsKeys.USER_DATA,
          jsonEncode(<String, Object?>{'studentId': 'S-CONTEXT-OTHER'}),
        );
        final second = DeveloperCollectionContext.capture();
        expect(second.contextKey, isNot(first.contextKey));
        expect(second.contextKey, isNot(contains('S-CONTEXT-OTHER')));
        expect(first.isCurrent, isFalse);
      },
    );

    test(
      'should_clear_export_path_vault_and_ignore_reentrant_refresh_when_discarded',
      () async {
        await PrefsService.instance.setString(
          PrefsKeys.USER_DATA,
          jsonEncode(<String, Object?>{'studentId': 'S-DISCARD-A'}),
        );
        await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, true);
        final tempRoot = await Directory.systemTemp.createTemp(
          'developer_mf6_controller_',
        );
        addTearDown(() async {
          if (await tempRoot.exists()) await tempRoot.delete(recursive: true);
        });

        var calls = 0;
        final gate = Completer<void>();
        final container = ProviderContainer(
          overrides: <Override>[
            developerDataSourceRegistryProvider.overrideWithValue(
              <DeveloperDataSource>[
                _StaticSource(_descriptor('business.profile'), (context) async {
                  calls++;
                  if (calls > 1) await gate.future;
                  return DeveloperRawSourceResult(
                    status: DeveloperReadStatus.success,
                    entries: <DeveloperRawEntry>[
                      DeveloperRawEntry(
                        id: 'profile',
                        name: 'Profile',
                        key: 'profile',
                        rawValue: <String, Object?>{
                          'studentId': context.studentId,
                        },
                        allowUnknownFields: true,
                      ),
                    ],
                  );
                }),
              ],
            ),
            developerExportServiceProvider.overrideWithValue(
              DeveloperExportService(
                tempDirectoryResolver: () async => tempRoot,
                appInfoLoader: () async => _appInfo,
              ),
            ),
          ],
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
          notifier.revealPersonal('business.profile', 'profile', '/studentId'),
          'S-DISCARD-A',
        );
        final export = await notifier.exportSnapshot();
        expect(
          container.read(developerDiagnosticsControllerProvider).lastExportPath,
          export.filePath,
        );

        final inFlight = notifier.refresh();
        expect(
          container.read(developerDiagnosticsControllerProvider).isCollecting,
          isTrue,
        );
        await notifier.refresh();
        expect(calls, 2);
        expect(
          container.read(developerDiagnosticsControllerProvider).isCollecting,
          isTrue,
        );

        await PrefsService.instance.setString(
          PrefsKeys.USER_DATA,
          jsonEncode(<String, Object?>{'studentId': 'S-DISCARD-B'}),
        );
        gate.complete();
        await inFlight;

        final state = container.read(developerDiagnosticsControllerProvider);
        expect(state.snapshot, isNull);
        expect(state.isCollecting, isFalse);
        expect(state.lastExportPath, isNull);
        expect(container.read(developerRevealVaultProvider).isEmpty, isTrue);
        expect(
          notifier.revealPersonal('business.profile', 'profile', '/studentId'),
          isNull,
        );
      },
    );

    test(
      'should_clear_export_path_and_cleanup_files_when_school_config_changes',
      () async {
        final original = School.fallbackList.first;
        EduHttpClientManager.initialize(school: original);
        await PrefsService.instance.setBool(PrefsKeys.DEVELOPER_MODE, true);
        final tempRoot = await Directory.systemTemp.createTemp(
          'developer_mf6_school_',
        );
        addTearDown(() async {
          if (await tempRoot.exists()) await tempRoot.delete(recursive: true);
        });
        final container = ProviderContainer(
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
                        rawValue: <String, Object?>{'studentId': 'S-SCHOOL'},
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
          ],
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
        final export = await notifier.exportSnapshot();
        expect(await File(export.filePath).exists(), isTrue);

        EduHttpClientManager.current.updateSchoolConfig(
          School(
            code: 'SYNTH-SWITCH',
            name: 'Synthetic Switch',
            website: 'https://switch.synthetic.example/v1',
            features: original.features,
            createdAt: original.createdAt,
            updatedAt: original.updatedAt,
          ),
        );
        final state = container.read(developerDiagnosticsControllerProvider);
        expect(state.snapshot, isNull);
        expect(state.lastExportPath, isNull);
        expect(container.read(developerRevealVaultProvider).isEmpty, isTrue);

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
  });

  group('MF-8 credential presence semantics', () {
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );

    Future<void> installSecureMock(
      List<MethodCall> calls,
      Map<String, String> store, {
      Set<String>? failingContains,
    }) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            final key = call.arguments['key'] as String;
            if (call.method == 'containsKey') {
              if (failingContains?.contains(key) == true) {
                throw PlatformException(code: 'synthetic_failure');
              }
              return store.containsKey(key);
            }
            if (call.method == 'read') {
              return store[key];
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
    }

    test(
      'should_report_unknown_content_for_present_empty_values_without_reading',
      () async {
        final calls = <MethodCall>[];
        await installSecureMock(calls, <String, String>{
          'password': '',
          PrefsKeys.PAYMENT_PASSWORD: 'synthetic-payment-value',
        });
        await PrefsService.instance.setString(
          SecureStorageService.fallbackPrefKey('username'),
          '',
        );

        const reader = DeveloperCredentialReader();
        final specs = <String, DeveloperCredentialSpec>{
          for (final spec in DeveloperCredentialRegistry.specs) spec.id: spec,
        };

        final password = await reader.inspect(specs['password']!);
        expect(password.configured, isFalse);
        expect(password.exists, isTrue);
        expect(password.hasPresence, isTrue);
        expect(password.contentStatus, 'unknown');
        expect(password.sources, <String>['keychain']);

        final username = await reader.inspect(specs['username']!);
        expect(username.configured, isFalse);
        expect(username.exists, isTrue);
        expect(username.contentStatus, 'unknown');
        expect(username.sources, <String>['macos_fallback']);

        final inspectCallCount = calls.length;
        expect(
          calls
              .sublist(0, inspectCallCount)
              .every((call) => call.method == 'containsKey'),
          isTrue,
        );

        expect(await reader.readValue('password'), isNull);
        expect(await reader.readValue('username'), isNull);
        expect(
          await reader.readValue('payment_password'),
          'synthetic-payment-value',
        );

        expect(
          calls.any(
            (call) => call.method != 'containsKey' && call.method != 'read',
          ),
          isFalse,
        );
        expect(
          PrefsService.instance.getString(
            SecureStorageService.fallbackPrefKey('username'),
          ),
          '',
        );
      },
    );

    test(
      'should_report_session_cookie_absent_empty_and_valid_accurately',
      () async {
        const reader = DeveloperCredentialReader();
        final spec = DeveloperCredentialRegistry.specs.firstWhere(
          (item) => item.id == 'session_cookie',
        );

        final absent = await reader.inspect(spec);
        expect(absent.configured, isFalse);
        expect(absent.exists, isFalse);
        expect(absent.contentStatus, 'absent');
        expect(absent.sources, isEmpty);
        expect(await reader.readValue('session_cookie'), isNull);

        await PrefsService.instance.setString(
          PrefsKeys.USER_DATA,
          jsonEncode(<String, Object?>{'studentId': 'S-COOKIE', 'cookie': ''}),
        );
        final empty = await reader.inspect(spec);
        expect(empty.configured, isFalse);
        expect(empty.exists, isTrue);
        expect(empty.contentStatus, 'empty');
        expect(empty.sources, <String>['user_data_prefs']);
        expect(await reader.readValue('session_cookie'), isNull);

        await PrefsService.instance.setString(
          PrefsKeys.USER_DATA,
          jsonEncode(<String, Object?>{
            'studentId': 'S-COOKIE',
            'cookie': 'synthetic-session-cookie',
          }),
        );
        final valid = await reader.inspect(spec);
        expect(valid.configured, isTrue);
        expect(valid.exists, isTrue);
        expect(valid.contentStatus, 'valid');
        expect(
          await reader.readValue('session_cookie'),
          'synthetic-session-cookie',
        );
      },
    );

    test('should_capture_partial_keychain_failure_without_migration', () async {
      final calls = <MethodCall>[];
      await installSecureMock(
        calls,
        <String, String>{},
        failingContains: <String>{'password'},
      );
      await PrefsService.instance.setString(
        SecureStorageService.fallbackPrefKey('password'),
        'synthetic-fallback-password',
      );

      const reader = DeveloperCredentialReader();
      final spec = DeveloperCredentialRegistry.specs.firstWhere(
        (item) => item.id == 'password',
      );
      final status = await reader.inspect(spec);
      expect(status.readFailed, isTrue);
      expect(status.configured, isFalse);
      expect(status.exists, isTrue);
      expect(status.contentStatus, 'unknown');
      expect(status.sources, <String>['macos_fallback']);
      expect(await reader.readValue('password'), 'synthetic-fallback-password');
      expect(
        calls.every(
          (call) => call.method == 'containsKey' || call.method == 'read',
        ),
        isTrue,
      );
      expect(
        PrefsService.instance.getString(
          SecureStorageService.fallbackPrefKey('password'),
        ),
        'synthetic-fallback-password',
      );
    });
  });

  group('OPT-1 search caching behavior', () {
    test(
      'should_return_stable_hits_for_repeated_searches_on_same_snapshot',
      () {
        final collectedAt = DateTime.utc(2026, 12, 16);
        final entry = DeveloperDataEntry(
          id: 'needle',
          sourceId: 'storage.prefs',
          name: 'Needle Entry',
          key: 'synthetic_key',
          value: <String, Object?>{'note': 'searchable synthetic value'},
          collectedAt: collectedAt,
        );
        final snapshot = DeveloperSnapshot(
          schemaVersion: DeveloperSnapshot.currentSchemaVersion,
          contextKey: 'ctx',
          collectedAt: collectedAt,
          sessionEpoch: 0,
          schoolKey: 'school',
          loginMode: 'password',
          sources: <DeveloperSourceResult>[
            DeveloperSourceResult(
              descriptor: _descriptor('storage.prefs'),
              status: DeveloperReadStatus.success,
              entries: <DeveloperDataEntry>[entry],
              collectedAt: collectedAt,
            ),
          ],
        );
        const service = DeveloperSearchService();
        for (var i = 0; i < 5; i++) {
          final hits = service.search(snapshot, query: 'searchable');
          expect(hits, hasLength(1));
          expect(hits.single.entry, same(entry));
          expect(hits.single.matchedField, 'value');
        }
        expect(service.search(snapshot, query: 'missing'), isEmpty);
        expect(service.search(null, query: 'anything'), isEmpty);
      },
    );

    test('should_cache_per_entry_searchable_json_per_snapshot', () {
      final collectedAt = DateTime.utc(2026, 12, 16);
      final value = _CountingJsonValue();
      final entry = DeveloperDataEntry(
        id: 'needle',
        sourceId: 'storage.prefs',
        name: 'Needle Entry',
        key: 'synthetic_key',
        value: value,
        collectedAt: collectedAt,
      );
      DeveloperSnapshot snapshotFor(String contextKey) {
        return DeveloperSnapshot(
          schemaVersion: DeveloperSnapshot.currentSchemaVersion,
          contextKey: contextKey,
          collectedAt: collectedAt,
          sessionEpoch: 0,
          schoolKey: 'school',
          loginMode: 'password',
          sources: <DeveloperSourceResult>[
            DeveloperSourceResult(
              descriptor: _descriptor('storage.prefs'),
              status: DeveloperReadStatus.success,
              entries: <DeveloperDataEntry>[entry],
              collectedAt: collectedAt,
            ),
          ],
        );
      }

      const service = DeveloperSearchService();
      final first = snapshotFor('ctx-1');
      expect(service.search(first, query: 'searchable'), hasLength(1));
      expect(value.encodeCount, 1);
      for (var i = 0; i < 4; i++) {
        expect(service.search(first, query: 'synthetic'), hasLength(1));
        expect(service.search(first, query: 'needle'), hasLength(1));
      }
      expect(value.encodeCount, 1);

      final second = snapshotFor('ctx-2');
      expect(service.search(second, query: 'searchable'), hasLength(1));
      expect(value.encodeCount, 2);
    });
  });
}
