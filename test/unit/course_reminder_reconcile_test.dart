import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:ios_club_app/core/repositories/course_repository.dart';
import 'package:ios_club_app/core/services/hive_manager.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/services/time_service.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/education/models/time_info.dart';
import 'package:ios_club_app/features/education/services/auth_session_guard.dart';
import 'package:ios_club_app/features/system/notifications/course_reminder_helper.dart';
import 'package:ios_club_app/features/system/notifications/notification_service.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

class _RecordingNotificationsPlatform
    extends FlutterLocalNotificationsPlatform {
  final Map<int, PendingNotificationRequest> pendingById =
      <int, PendingNotificationRequest>{};
  final Map<int, DateTime> scheduledAtById = <int, DateTime>{};
  final List<int> cancelledIds = <int>[];
  int cancelAllCalls = 0;
  List<ActiveNotification> active = const [];
  Future<void> Function()? onSchedule;

  void seedPending(int id, {String? title, String? body}) {
    pendingById[id] = PendingNotificationRequest(id, title, body, null);
  }

  Future<void> recordSchedule({
    required int id,
    String? title,
    String? body,
    required tz.TZDateTime scheduledDate,
  }) async {
    await onSchedule?.call();
    pendingById[id] = PendingNotificationRequest(id, title, body, null);
    scheduledAtById[id] = scheduledDate;
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async {
    return pendingById.values.toList();
  }

  @override
  Future<void> cancel({required int id, String? tag}) async {
    cancelledIds.add(id);
    pendingById.remove(id);
    scheduledAtById.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    pendingById.clear();
    scheduledAtById.clear();
  }
}

class _FakeMacOSNotificationsPlugin
    extends MacOSFlutterLocalNotificationsPlugin {
  _FakeMacOSNotificationsPlugin(this._recorder);

  final _RecordingNotificationsPlatform _recorder;

  @override
  Future<bool?> initialize({
    required DarwinInitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async {
    return true;
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    String? title,
    String? body,
    required tz.TZDateTime scheduledDate,
    DarwinNotificationDetails? notificationDetails,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    await _recorder.recordSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
    );
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() {
    return _recorder.pendingNotificationRequests();
  }

  @override
  Future<void> cancel({required int id, String? tag}) {
    return _recorder.cancel(id: id, tag: tag);
  }

  @override
  Future<List<ActiveNotification>> getActiveNotifications() async =>
      _recorder.active;

  @override
  Future<void> cancelAll() {
    return _recorder.cancelAll();
  }
}

CourseModel _course({
  required String name,
  required String lessonId,
  required int weekday,
  required int startUnit,
  required int endUnit,
  List<int> weeks = const <int>[1],
  String room = '教室101',
}) {
  return CourseModel(
    courseName: name,
    courseCode: 'CODE-$lessonId',
    lessonId: lessonId,
    room: room,
    campus: '雁塔校区',
    weekday: weekday,
    startUnit: startUnit,
    endUnit: endUnit,
    weekIndexes: weeks,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _FakeMacOSNotificationsPlugin fakePlatform;
  late _RecordingNotificationsPlatform recorder;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'course_reminder_reconcile_',
    );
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
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    TimeService.useBuiltInTables();
    TaskExecutor.resetForTest();
    NotificationService.resetForTest();
    AuthSessionGuard.invalidate();

    recorder = _RecordingNotificationsPlatform();
    fakePlatform = _FakeMacOSNotificationsPlugin(recorder);
    FlutterLocalNotificationsPlatform.instance = fakePlatform;

    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PrefsService.init();
    await PrefsService.instance.clear();
    await PrefsService.instance.setBool(PrefsKeys.IS_REMIND, true);
    await PrefsService.instance.setInt(PrefsKeys.NOTIFICATION_TIME, 15);
    await PrefsService.instance.setInt(
      PrefsKeys.COURSE_REMINDER_SCHEMA,
      NotificationService.reminderSchemaVersion,
    );
    await PrefsService.instance.setString(
      PrefsKeys.USER_DATA,
      '{"studentId":"20260001"}',
    );
    await PrefsService.instance.setString(
      PrefsKeys.TIME_DATA,
      jsonEncode(
        TimeInfo(startTime: '2026-04-20', endTime: '2026-08-30').toJson(),
      ),
    );
    await CourseRepository().clear();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TaskExecutor.resetForTest();
    NotificationService.resetForTest();
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('NotificationService full reconciliation', () {
    test(
      'should_preserve_key_expiry_notifications_when_reconciling_courses',
      () async {
        const id = 0x60000001;
        recorder.pendingById[id] = const PendingNotificationRequest(
          id,
          'Key expiry',
          'Expires soon',
          'user-key-expiry:account:key:timestamp',
        );
        await NotificationService.reconcileReminders([]);
        expect(recorder.pendingById.containsKey(id), isTrue);
        expect(recorder.cancelledIds, isNot(contains(id)));
        recorder.seedPending(100, title: 'course');
        await NotificationService.instance.cancelAllNotifications();
        expect(recorder.pendingById.containsKey(id), isTrue);
        expect(recorder.pendingById.containsKey(100), isFalse);
      },
    );

    test(
      'should_cancel_removed_and_orphan_notifications_when_course_list_changes',
      () async {
        final math = _course(
          name: '高等数学',
          lessonId: 'L1',
          weekday: DateTime.monday,
          startUnit: 1, // 08:00
          endUnit: 2,
        );
        final english = _course(
          name: '大学英语',
          lessonId: 'L2',
          weekday: DateTime.monday,
          startUnit: 3, // 10:10
          endUnit: 4,
        );

        NotificationService.debugCampusNowProvider = () => tz.TZDateTime(
          CourseReminderHelper.campusLocation,
          2026,
          4,
          20,
          7,
          0,
        );

        // 系统里事先残留了一条未登记在 plan 中的孤儿闹钟 99999
        recorder.seedPending(99999, title: '旧遗留', body: '孤儿提醒');

        await NotificationService.remindList([
          math,
          english,
        ], targetDate: DateTime(2026, 4, 20));

        expect(recorder.pendingById.containsKey(99999), isFalse);
        expect(recorder.pendingById, hasLength(2));

        // 用户忽略了「大学英语」：重新对齐后，英语的未来闹钟必须立即撤销
        final englishId = CourseReminderHelper.buildTarget(
          course: english,
          courseDate: DateTime(2026, 4, 20),
        )!.notificationId;
        final mathId = CourseReminderHelper.buildTarget(
          course: math,
          courseDate: DateTime(2026, 4, 20),
        )!.notificationId;

        await NotificationService.remindList([
          math,
        ], targetDate: DateTime(2026, 4, 20));

        expect(recorder.pendingById.keys, {mathId});
        expect(recorder.cancelledIds, contains(englishId));
      },
    );

    test(
      'should_reschedule_existing_notification_when_advance_minutes_changes',
      () async {
        final math = _course(
          name: '高等数学',
          lessonId: 'L1',
          weekday: DateTime.monday,
          startUnit: 1, // 08:00
          endUnit: 2,
        );
        final mathId = CourseReminderHelper.buildTarget(
          course: math,
          courseDate: DateTime(2026, 4, 20),
        )!.notificationId;

        NotificationService.debugCampusNowProvider = () => tz.TZDateTime(
          CourseReminderHelper.campusLocation,
          2026,
          4,
          20,
          6,
          30,
        );

        await NotificationService.remindList([
          math,
        ], targetDate: DateTime(2026, 4, 20));
        expect(
          recorder.scheduledAtById[mathId],
          tz.TZDateTime(
            CourseReminderHelper.campusLocation,
            2026,
            4,
            20,
            7,
            45,
          ),
        );

        // 用户将提前量改为 30 分钟 -> 应先撤销 07:45 再重排为 07:30
        await PrefsService.instance.setInt(PrefsKeys.NOTIFICATION_TIME, 30);
        await NotificationService.remindList([
          math,
        ], targetDate: DateTime(2026, 4, 20));

        expect(recorder.cancelledIds, contains(mathId));
        expect(
          recorder.scheduledAtById[mathId],
          tz.TZDateTime(
            CourseReminderHelper.campusLocation,
            2026,
            4,
            20,
            7,
            30,
          ),
        );
      },
    );

    test(
      'should_broadcast_native_sync_and_expose_pending_ids_when_in_android_mode',
      () async {
        final broadcasts = <({String action, Map<String, Object?>? args})>[];
        NotificationService.debugForceAndroidMode = true;
        NotificationService.debugAndroidBroadcastSender =
            ({required String action, Map<String, Object?>? arguments}) async {
              broadcasts.add((action: action, args: arguments));
            };
        NotificationService.debugCampusNowProvider = () => tz.TZDateTime(
          CourseReminderHelper.campusLocation,
          2026,
          4,
          20,
          7,
          0,
        );

        // 模拟从旧 schema v2 升级到 v3：应自动触发一次原生 CANCEL_ALL 清理历史遗留
        await PrefsService.instance.setInt(PrefsKeys.COURSE_REMINDER_SCHEMA, 2);

        final math = _course(
          name: '高等数学',
          lessonId: 'L1',
          weekday: DateTime.monday,
          startUnit: 1,
          endUnit: 2,
        );
        await NotificationService.remindList([
          math,
        ], targetDate: DateTime(2026, 4, 20));

        expect(broadcasts.map((b) => b.action), [
          NotificationService.androidActionCancelAll,
          NotificationService.androidActionSync,
        ]);

        final syncPayload =
            jsonDecode(broadcasts.last.args!['alarmsJson']! as String)
                as List<dynamic>;
        expect(syncPayload, hasLength(1));
        final firstAlarm = syncPayload.single as Map<String, dynamic>;
        expect(firstAlarm['body'], contains('高等数学'));
        expect(
          firstAlarm['scheduledAtMs'],
          tz.TZDateTime(
            CourseReminderHelper.campusLocation,
            2026,
            4,
            20,
            7,
            45,
          ).millisecondsSinceEpoch,
        );

        final pending = await NotificationService.instance
            .getPendingNotificationRequests();
        expect(pending.map((item) => item.id), [firstAlarm['id']]);
      },
    );
  });

  test(
    'should_keep_displayed_key_notice_when_platform_reports_channel_only',
    () async {
      recorder.active = const [
        ActiveNotification(id: 0x60000001, channelId: 'user_key_expiry'),
        ActiveNotification(id: 7, channelId: 'ios_club_app_course_reminders'),
      ];
      await NotificationService.instance.cancelAllNotifications();
      expect(recorder.cancelledIds, [7]);
    },
  );

  test('should_send_grace_entry_when_native_alarm_may_be_delayed', () async {
    final payloads = <Object?>[];
    NotificationService.debugForceAndroidMode = true;
    NotificationService.debugAndroidBroadcastSender =
        ({required String action, Map<String, Object?>? arguments}) async =>
            payloads.add(arguments?['alarmsJson']);
    final math = _course(
      name: '高等数学',
      lessonId: 'L1',
      weekday: DateTime.monday,
      startUnit: 1,
      endUnit: 2,
    );
    for (final minute in [0, 50]) {
      NotificationService.debugCampusNowProvider = () => tz.TZDateTime(
        CourseReminderHelper.campusLocation,
        2026,
        4,
        20,
        7,
        minute,
      );
      await NotificationService.remindList([
        math,
      ], targetDate: DateTime(2026, 4, 20));
    }
    final first = (jsonDecode(payloads.first! as String) as List).single as Map;
    final second = (jsonDecode(payloads.last! as String) as List).single as Map;
    expect(second['id'], first['id']);
    expect(second['scheduledAtMs'], first['scheduledAtMs']);
    expect(second['title'], isEmpty);
  });

  group('TaskExecutor cross-day reminder progression', () {
    test('should_leave_nothing_scheduled_when_disabled_mid_run', () async {
      await CourseRepository().saveCourses([
        _course(
          name: '高等数学',
          lessonId: 'MON1',
          weekday: DateTime.monday,
          startUnit: 1,
          endUnit: 2,
        ),
      ]);
      NotificationService.debugCampusNowProvider = () =>
          tz.TZDateTime(CourseReminderHelper.campusLocation, 2026, 4, 20, 7);
      var scheduled = false;
      recorder.onSchedule = () async {
        scheduled = true;
        await PrefsService.instance.setBool(PrefsKeys.IS_REMIND, false);
        await NotificationService.instance.cancelAllNotifications();
      };
      await TaskExecutor.checkAndSendCourseReminder(force: true);
      expect(scheduled, isTrue);
      expect(recorder.pendingById, isEmpty);
    });

    test(
      'should_pre_schedule_tomorrow_once_today_reminders_pass_without_waiting_for_midnight',
      () async {
        final mondayMorning = _course(
          name: '高等数学',
          lessonId: 'MON1',
          weekday: DateTime.monday,
          startUnit: 1, // 08:00 (提醒 07:45)
          endUnit: 2,
        );
        final tuesdayMorning = _course(
          name: '数据结构',
          lessonId: 'TUE1',
          weekday: DateTime.tuesday,
          startUnit: 1, // 08:00 (提醒 07:45)
          endUnit: 2,
        );
        await CourseRepository().saveCourses([mondayMorning, tuesdayMorning]);

        final monId = CourseReminderHelper.buildTarget(
          course: mondayMorning,
          courseDate: DateTime(2026, 4, 20),
        )!.notificationId;
        final tueId = CourseReminderHelper.buildTarget(
          course: tuesdayMorning,
          courseDate: DateTime(2026, 4, 21),
        )!.notificationId;

        // 1. 周一 07:00：周一和周二的早八都提前排好
        NotificationService.debugCampusNowProvider = () => tz.TZDateTime(
          CourseReminderHelper.campusLocation,
          2026,
          4,
          20,
          7,
          0,
        );
        await TaskExecutor.checkAndSendCourseReminder();
        expect(recorder.pendingById.keys, {monId, tueId});

        // 2. 周一 10:00（周一所有课提醒时间已过且超过 15 分钟宽限期）：
        // 非 force 的常规检查不应再被 LAST_REMIND_DATE 锁死，应立即撤销过期周一提醒并保留周二早八
        NotificationService.debugCampusNowProvider = () => tz.TZDateTime(
          CourseReminderHelper.campusLocation,
          2026,
          4,
          20,
          10,
          0,
        );
        await TaskExecutor.checkAndSendCourseReminder();
        expect(recorder.pendingById.keys, {tueId});
      },
    );
  });
}
