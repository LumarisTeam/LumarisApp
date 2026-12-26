import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:ios_club_app/core/services/hive_manager.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/platform/ios/background_service.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
// ignore: depend_on_referenced_packages
import 'package:workmanager_apple/workmanager_apple.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('task_executor_queue_');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tempDir.path,
    );
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(CourseModelAdapter());
    }
    await HiveManager.instance.openBox(HiveManager.courseBoxName);
  });

  setUp(() async {
    TaskExecutor.resetForTest();
    AuthSessionGuard.invalidate();
    SharedPreferences.setMockInitialValues(<String, Object>{
      PrefsKeys.IS_REMIND: true,
    });
    await PrefsService.init();
  });

  tearDown(() {
    TaskExecutor.resetForTest();
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('TaskExecutor serialized queue & version coalescing (B2)', () {
    test(
      'should_execute_both_reminder_and_widget_serially_when_triggered_concurrently',
      () async {
        final order = <String>[];
        final gate = Completer<void>();
        var first = true;

        TaskExecutor.debugReminderExecutorOverride = () async {
          order.add('reminder_start');
          if (first) {
            first = false;
            await gate.future;
          }
          order.add('reminder_end');
        };
        TaskExecutor.debugWidgetExecutorOverride = () async {
          order.add('widget_start');
          order.add('widget_end');
          return true;
        };

        final reminderFuture = TaskExecutor.checkAndSendCourseReminder();
        final widgetFuture = TaskExecutor.updateWidget();

        // Allow reminder to start and block on gate.
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(order, ['reminder_start']);

        gate.complete();
        await Future.wait([reminderFuture, widgetFuture]);

        expect(order, [
          'reminder_start',
          'reminder_end',
          'widget_start',
          'widget_end',
        ]);
      },
    );

    test(
      'should_coalesce_widget_update_only_after_success_and_retry_after_failure',
      () async {
        var widgetRuns = 0;
        var shouldSucceed = false;

        TaskExecutor.debugWidgetExecutorOverride = () async {
          widgetRuns++;
          return shouldSucceed;
        };

        // First call fails -> must NOT mark version as synced.
        await TaskExecutor.updateWidget();
        expect(widgetRuns, 1);

        // Second call with same version must retry because first failed.
        shouldSucceed = true;
        await TaskExecutor.updateWidget();
        expect(widgetRuns, 2);

        // Third call with same version after success must coalesce (skip).
        await TaskExecutor.updateWidget();
        expect(widgetRuns, 2);

        // After data version changes, next call must run again.
        TaskExecutor.invalidateCache();
        await TaskExecutor.updateWidget();
        expect(widgetRuns, 3);
      },
    );

    test(
      'should_recover_and_drain_remaining_tasks_when_first_task_throws',
      () async {
        var widgetRan = false;
        TaskExecutor.debugReminderExecutorOverride = () async {
          throw StateError('simulated reminder failure');
        };
        TaskExecutor.debugWidgetExecutorOverride = () async {
          widgetRan = true;
          return true;
        };

        await Future.wait([
          TaskExecutor.checkAndSendCourseReminder(),
          TaskExecutor.updateWidget(),
        ]);

        expect(widgetRan, isTrue);

        // Queue lock must be released for subsequent calls.
        TaskExecutor.invalidateCache();
        widgetRan = false;
        await TaskExecutor.updateWidget();
        expect(widgetRan, isTrue);
      },
    );

    test(
      'should_not_lose_force_flag_when_queued_while_another_task_is_running',
      () async {
        final gate = Completer<void>();
        var reminderRuns = 0;

        TaskExecutor.debugWidgetExecutorOverride = () async {
          await gate.future;
          return true;
        };
        TaskExecutor.debugReminderExecutorOverride = () async {
          reminderRuns++;
        };

        // Start a widget update that holds the serial queue.
        final widgetFuture = TaskExecutor.updateWidget();
        await Future<void>.delayed(const Duration(milliseconds: 10));

        // Enqueue force=true followed by force=false while busy.
        final f1 = TaskExecutor.checkAndSendCourseReminder(force: true);
        final f2 = TaskExecutor.checkAndSendCourseReminder(force: false);

        gate.complete();
        await Future.wait([widgetFuture, f1, f2]);

        expect(reminderRuns, 1);
      },
    );
  });

  group('IOSBackgroundService startup split (B1)', () {
    test(
      'should_register_periodic_tasks_without_blocking_on_widget_update',
      () async {
        // 插件默认按宿主系统选择实现，在 Linux CI 上不会经过下面的模拟通道。
        final platform = WorkmanagerPlatform.instance;
        WorkmanagerPlatform.instance = WorkmanagerApple();
        addTearDown(() => WorkmanagerPlatform.instance = platform);

        var workmanagerCallCount = 0;
        var widgetUpdateCalled = false;

        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const channelName =
            'dev.flutter.pigeon.workmanager_platform_interface.WorkmanagerHostApi.registerPeriodicTask';
        messenger.setMockMessageHandler(channelName, (ByteData? message) async {
          workmanagerCallCount++;
          return const StandardMessageCodec().encodeMessage(<Object?>[null]);
        });
        addTearDown(() => messenger.setMockMessageHandler(channelName, null));

        TaskExecutor.debugWidgetExecutorOverride = () async {
          widgetUpdateCalled = true;
          return true;
        };

        await IOSBackgroundService.registerBackgroundTasks();

        expect(workmanagerCallCount, 2);
        expect(widgetUpdateCalled, isFalse);
      },
    );
  });
}
