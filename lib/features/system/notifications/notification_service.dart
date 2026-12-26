import 'dart:convert';

import '../../user_keys/key_expiry_reminders.dart';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/core/services/app_locale_service.dart';
import 'package:ios_club_app/core/services/permission_service.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/core/utils/app_logger.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/features/education/models/course_model.dart';
import 'package:ios_club_app/features/system/notifications/course_reminder_helper.dart';
import 'package:ios_club_app/features/system/notifications/task_executor.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/prefs_keys.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

typedef AndroidReminderBroadcastSender =
    Future<void> Function({
      required String action,
      Map<String, Object?>? arguments,
    });

class NotificationService {
  static final NotificationService _instance = NotificationService._();

  /// 排期规则版本：
  /// - v2: 锚定校区时区；
  /// - v3: Android 切换至带过期拦截的原生 CourseReminderReceiver，并启用全量对齐排期，
  ///       升级时一次性清空旧版 flutter_local_notifications 残留闹钟；
  /// - v4: 通知 id 改为固定算法，清掉按旧 id 排下的提醒。
  static const int reminderSchemaVersion = 4;

  /// 课程提醒的排期上限。
  ///
  /// iOS / macOS 每个应用最多保留 64 条待发通知，要给密钥到期提醒留出余量；
  /// 其他平台低于 Android 500 个闹钟的硬限制。
  static int get maxScheduledReminders =>
      PlatformUtils.isIOS || PlatformUtils.isMacOS ? 50 : 450;

  static const String _courseChannelId = 'ios_club_app_course_reminders';
  static const String _courseChannelNameZh = '课程通知';
  static const String _courseChannelDescriptionZh = '进行每日课表的课程通知';

  static const String _defaultAndroidPackage = 'com.example.ios_club_app';
  static const String _androidReceiverClass =
      'com.example.ios_club_app.CourseReminderReceiver';
  static const String androidActionSync =
      'com.example.ios_club_app.course_reminder.SYNC';
  static const String androidActionCancelAll =
      'com.example.ios_club_app.course_reminder.CANCEL_ALL';

  /// 系统在 Doze 下可能把闹钟延后十几分钟才送达，超过这个时间才算“过期脏数据”。
  static const Duration _staleGrace = kReminderStaleGrace;

  static NotificationService get instance => _instance;
  bool isInit = false;

  Future<void>? _initialization;
  String? _cachedAndroidPackageName;

  /// 测试钩子：用于在非 Android 宿主单测中验证 Android 原生广播同步行为。
  @visibleForTesting
  static bool? debugForceAndroidMode;

  @visibleForTesting
  static AndroidReminderBroadcastSender? debugAndroidBroadcastSender;

  @visibleForTesting
  static tz.TZDateTime Function()? get debugCampusNowProvider =>
      CourseReminderHelper.campusNowOverride;

  @visibleForTesting
  static set debugCampusNowProvider(tz.TZDateTime Function()? provider) {
    CourseReminderHelper.campusNowOverride = provider;
  }

  final FlutterLocalNotificationsPlugin notifications =
      FlutterLocalNotificationsPlugin();

  NotificationService._();

  AppLocalizations get _l10n => AppLocaleService.currentL10n();

  static bool get _useAndroidNativeAlarm =>
      debugForceAndroidMode ?? PlatformUtils.isAndroid;

  static tz.TZDateTime _nowInCampus() => CourseReminderHelper.nowInCampus();

  @visibleForTesting
  static void resetForTest() {
    debugForceAndroidMode = null;
    debugAndroidBroadcastSender = null;
    CourseReminderHelper.campusNowOverride = null;
    instance.isInit = false;
    instance._initialization = null;
    instance._cachedAndroidPackageName = null;
  }

  static bool _isGranted(PermissionStatus status) {
    return status == PermissionStatus.granted ||
        status == PermissionStatus.limited ||
        status == PermissionStatus.provisional;
  }

  /// 确保通知服务只初始化一次（前台和后台 isolate 都可能调用）。
  Future<void> ensureInitialized({bool requestPermissions = true}) async {
    if (isInit) {
      return;
    }

    final pending = _initialization;
    if (pending != null) {
      await pending;
      return;
    }

    final future = initialize(requestPermissions: requestPermissions);
    _initialization = future;
    try {
      await future;
    } finally {
      _initialization = null;
    }
  }

  Future<void> initialize({bool requestPermissions = true}) async {
    if (isInit) {
      return;
    }

    tzdata.initializeTimeZones();

    // 课程时间是校区墙上时间，统一按校区时区换算。
    tz.setLocalLocation(tz.getLocation(kCampusTimeZoneName));

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    final iosSettings = DarwinInitializationSettings(
      requestAlertPermission: requestPermissions,
      requestBadgePermission: requestPermissions,
      requestSoundPermission: requestPermissions,
    );

    const initializationSettingsDarwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    final initializationSettingsWindows = WindowsInitializationSettings(
      appName: _l10n.appName,
      appUserModelId: 'DA45F98E-38F0-F574-4192-36EB8C8DA0CA',
      guid: 'DA45F98E-38F0-F574-4192-36EB8C8DA0CA',
    );

    final initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
      windows: initializationSettingsWindows,
      macOS: initializationSettingsDarwin,
    );

    await notifications.initialize(settings: initSettings);

    await notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            _courseChannelId,
            _courseChannelNameZh,
            description: _courseChannelDescriptionZh,
            importance: Importance.max,
          ),
        );

    await _migrateLegacySchedule();

    isInit = true;
  }

  /// 清理旧版本留下的排期。
  Future<void> _migrateLegacySchedule() async {
    try {
      final prefs = await PrefsService.getInstanceAsync();
      final version = prefs.getInt(PrefsKeys.COURSE_REMINDER_SCHEMA) ?? 0;
      if (version >= reminderSchemaVersion) {
        return;
      }

      await _cancelCoursePluginNotifications();
      if (_useAndroidNativeAlarm) {
        await _sendAndroidBroadcast(action: androidActionCancelAll);
      }
      await prefs.remove(PrefsKeys.COURSE_REMINDER_PLAN);
      // 排期已经作废，同步清掉“今天已排过”的标记，让下一轮检查立刻重排
      await prefs.remove(PrefsKeys.LAST_REMIND_DATE);
      await prefs.setInt(
        PrefsKeys.COURSE_REMINDER_SCHEMA,
        reminderSchemaVersion,
      );
      AppLogger.debug('已清理旧版本的课程通知排期，稍后按新规则重排');
    } catch (e, stackTrace) {
      AppLogger.error('清理旧版本课程通知排期失败', error: e, stackTrace: stackTrace);
    }
  }

  Future<String> _resolveAndroidPackageName() async {
    final cached = _cachedAndroidPackageName;
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.packageName.isNotEmpty) {
        _cachedAndroidPackageName = info.packageName;
        return info.packageName;
      }
    } catch (_) {
      // 后台或测试环境下可能未初始化 package_info，回退默认包名
    }
    return _defaultAndroidPackage;
  }

  Future<void> _sendAndroidBroadcast({
    required String action,
    Map<String, Object?>? arguments,
  }) async {
    final overrideSender = debugAndroidBroadcastSender;
    if (overrideSender != null) {
      await overrideSender(action: action, arguments: arguments);
      return;
    }
    final packageName = await _resolveAndroidPackageName();
    final intent = AndroidIntent(
      action: action,
      package: packageName,
      componentName: _androidReceiverClass,
      arguments: arguments,
    );
    await intent.sendBroadcast();
  }

  /// 查询当前待触发的系统通知列表（供开发者诊断只读展示）。
  ///
  /// 非 Android 平台直接返回插件队列；Android 平台合并原生闹钟排期记录，不触发初始化或重排。
  Future<List<PendingNotificationRequest>>
  getPendingNotificationRequests() async {
    final pluginPending = await notifications.pendingNotificationRequests();
    if (!_useAndroidNativeAlarm) {
      return pluginPending;
    }

    final existingIds = pluginPending.map((item) => item.id).toSet();
    final plan = await _readPlan();
    final staleBeforeMs =
        _nowInCampus().millisecondsSinceEpoch - _staleGrace.inMilliseconds;
    final combined = List<PendingNotificationRequest>.of(pluginPending);
    for (final entry in plan.entries) {
      if (entry.value > staleBeforeMs && existingIds.add(entry.key)) {
        combined.add(PendingNotificationRequest(entry.key, null, null, null));
      }
    }
    return combined;
  }

  /// 判断本地排期记录中是否仍有尚未到点的未来提醒。
  static Future<bool> hasFutureScheduledReminders({int? nowMs}) async {
    final plan = await instance._readPlan();
    if (plan.isEmpty) {
      return false;
    }
    final effectiveNowMs = nowMs ?? _nowInCampus().millisecondsSinceEpoch;
    return plan.values.any((scheduledMs) => scheduledMs > effectiveNowMs);
  }

  /// 取消插件中的课程通知，保留密钥到期提醒。
  Future<void> _cancelCoursePluginNotifications() async {
    for (final item in await notifications.pendingNotificationRequests()) {
      if (!(item.payload?.startsWith(keyExpiryPayloadPrefix) ?? false)) {
        await notifications.cancel(id: item.id);
      }
    }
    // Preserve key notices while also removing delivered course notifications.
    try {
      for (final item in await notifications.getActiveNotifications()) {
        // Android 不返回已展示通知的 payload，只能按渠道识别。
        if (item.id != null &&
            item.channelId != keyExpiryChannelId &&
            !(item.payload?.startsWith(keyExpiryPayloadPrefix) ?? false)) {
          await notifications.cancel(id: item.id!);
        }
      }
    } catch (_) {
      /* Some platforms do not enumerate delivered notifications. */
    }
  }

  /// 取消所有课程通知并清理排期元数据，不影响密钥到期提醒。
  Future<void> cancelAllNotifications() async {
    try {
      await _cancelCoursePluginNotifications();
    } catch (e) {
      AppLogger.debug('插件取消通知异常: $e');
    }
    if (_useAndroidNativeAlarm) {
      try {
        await _sendAndroidBroadcast(action: androidActionCancelAll);
      } catch (e) {
        AppLogger.debug('Android 原生取消通知广播异常: $e');
      }
    }
    await _writePlan(<int, int>{});
    try {
      final prefs = await PrefsService.getInstanceAsync();
      await prefs.remove(PrefsKeys.LAST_REMIND_DATE);
    } catch (_) {
      // 忽略清理异常
    }
    AppLogger.debug('所有课程通知已取消');
  }

  Future<bool> _canScheduleExactOnAndroid() async {
    final android = notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) {
      return true;
    }
    final canScheduleExact = await android.canScheduleExactNotifications();
    if (canScheduleExact != null && !canScheduleExact) {
      AppLogger.debug('Exact alarm scheduling not allowed');
      return false;
    }
    return true;
  }

  /// 排一条课程提醒（iOS / macOS / Windows 走插件调度）。
  Future<bool> scheduleCourseReminder({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime reminderTime,
    required int advanceMinutes,
  }) async {
    if (!await _canScheduleExactOnAndroid()) {
      return false;
    }

    final l10n = _l10n;

    try {
      final pendingCount =
          (await notifications.pendingNotificationRequests()).length;
      if (pendingCount >= 450) {
        AppLogger.debug(
          'Warning: Approaching 500 alarm limit ($pendingCount). Skipping schedule.',
        );
        return false;
      }

      await notifications.zonedSchedule(
        id: id,
        title: title,
        body: '$body ${l10n.courseReminderStartsIn(advanceMinutes)}',
        scheduledDate: reminderTime,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _courseChannelId,
            _courseChannelNameZh,
            channelDescription: _courseChannelDescriptionZh,
            importance: Importance.max,
            priority: Priority.high,
            playSound: true,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            threadIdentifier: _courseChannelId,
          ),
          macOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            threadIdentifier: _courseChannelId,
          ),
          windows: WindowsNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );

      AppLogger.debug('Scheduling notification at $reminderTime with id=$id');
      return true;
    } on ArgumentError catch (e) {
      // 刚好排到过去：宁可少一条通知，也不要在任意时刻弹出来
      AppLogger.debug('跳过已过期的课程提醒 id=$id: $e');
      return false;
    } catch (e) {
      AppLogger.debug('Error scheduling notification: $e');
      return false;
    }
  }

  /// 读取本地排期记录：通知 id -> 计划触发的绝对时刻（epoch ms）。
  Future<Map<int, int>> _readPlan() async {
    try {
      final prefs = await PrefsService.getInstanceAsync();
      final raw = prefs.getString(PrefsKeys.COURSE_REMINDER_PLAN);
      if (raw == null || raw.isEmpty) {
        return <int, int>{};
      }

      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return <int, int>{};
      }

      final plan = <int, int>{};
      decoded.forEach((key, value) {
        final id = int.tryParse('$key');
        if (id != null && value is int) {
          plan[id] = value;
        }
      });
      return plan;
    } catch (e) {
      AppLogger.debug('读取课程通知排期失败: $e');
      return <int, int>{};
    }
  }

  Future<void> _writePlan(Map<int, int> plan) async {
    try {
      final prefs = await PrefsService.getInstanceAsync();
      if (plan.isEmpty) {
        await prefs.remove(PrefsKeys.COURSE_REMINDER_PLAN);
        return;
      }

      await prefs.setString(
        PrefsKeys.COURSE_REMINDER_PLAN,
        jsonEncode(<String, int>{
          for (final entry in plan.entries) '${entry.key}': entry.value,
        }),
      );
    } catch (e) {
      AppLogger.debug('保存课程通知排期失败: $e');
    }
  }

  /// 校验并申请课程提醒所需的系统权限。
  static Future<bool> ensureReminderPermission(BuildContext context) async {
    final l10n = context.l10n;

    // Android 13+ 通知需要运行时授权；否则即使闹钟排好了也不会显示。
    final notificationStatus = await PermissionService.request(
      Permission.notification,
      context: context,
      dialogTitle: l10n.permissionNotificationTitle,
      dialogContent: l10n.permissionNotificationDesc,
      settingsText: l10n.goToSettings,
    );

    if (!_isGranted(notificationStatus)) {
      return false;
    }

    // 精确闹钟与忽略电池优化只存在于 Android；iOS 由系统统一调度本地通知。
    if (PlatformUtils.isAndroid) {
      if (!context.mounted) {
        return false;
      }

      final status = await PermissionService.request(
        Permission.scheduleExactAlarm,
        context: context,
        dialogTitle: l10n.allowScheduleAlarm,
        dialogContent: l10n.allowScheduleAlarmContent,
        settingsText: l10n.goToSettings,
      );

      if (!_isGranted(status)) {
        return false;
      }

      if (!context.mounted) {
        return false;
      }

      await PermissionService.request(
        Permission.ignoreBatteryOptimizations,
        context: context,
        dialogTitle: l10n.allowBackgroundRun,
        dialogContent: l10n.allowBackgroundRunContent,
        settingsText: l10n.goToSettings,
      );
    }

    return true;
  }

  static Future<bool> set(BuildContext context) async {
    return ensureReminderPermission(context);
  }

  /// 立即按最新课表强制同步一次课程提醒排期。
  static Future<void> remind() async {
    await TaskExecutor.checkAndSendCourseReminder(force: true);
  }

  /// 撤销已经过期、却还挂在系统里的课程提醒。
  static Future<void> purgeStaleReminders() async {
    final service = NotificationService.instance;
    await service.ensureInitialized();

    final nowMs = _nowInCampus().millisecondsSinceEpoch;
    final staleBeforeMs = nowMs - _staleGrace.inMilliseconds;

    if (_useAndroidNativeAlarm) {
      final plan = await service._readPlan();
      final hadEntries = plan.isNotEmpty;
      plan.removeWhere((_, scheduledMs) => scheduledMs <= staleBeforeMs);
      if (hadEntries) {
        await service._writePlan(plan);
      }
      return;
    }

    final state = await _loadCleanPlan(nowMs: nowMs);
    await service._writePlan(state.plan);
  }

  /// 读取本地排期并清理：过期闹钟撤销、和系统状态对不上的记录删除。
  static Future<({Map<int, int> plan, Set<int> pending})> _loadCleanPlan({
    int? nowMs,
  }) async {
    final service = NotificationService.instance;
    await service.ensureInitialized();

    final plan = await service._readPlan();
    final pending = (await service.notifications.pendingNotificationRequests())
        .where(
          (item) =>
              !(item.payload?.startsWith(keyExpiryPayloadPrefix) ?? false),
        )
        .map((request) => request.id)
        .toSet();

    // 系统里的闹钟太多时先全清，避免撞上 Android 的 500 个闹钟上限
    if (pending.length >= 450) {
      AppLogger.debug('检测到闹钟接近上限 (${pending.length})，清空后重排');
      await service._cancelCoursePluginNotifications();
      plan.clear();
      pending.clear();
    }

    final effectiveNowMs = nowMs ?? _nowInCampus().millisecondsSinceEpoch;
    final staleBeforeMs = effectiveNowMs - _staleGrace.inMilliseconds;
    for (final id in plan.keys.toList()) {
      final scheduledMs = plan[id];
      if (scheduledMs == null) {
        plan.remove(id);
        continue;
      }

      if (scheduledMs <= staleBeforeMs) {
        if (pending.contains(id)) {
          await service.notifications.cancel(id: id);
          pending.remove(id);
          AppLogger.debug('撤销已过期的课程通知 id=$id');
        }
        plan.remove(id);
      } else if (!pending.contains(id)) {
        // 已经触发、被系统清掉或用户手动取消
        plan.remove(id);
      }
    }

    return (plan: plan, pending: pending);
  }

  /// 按已筛好的未来提醒列表做**全量对齐**：
  /// - 不在 [reminders]（且不属于 [inGraceSchedule] 投递宽限窗口）中的所有旧闹钟与孤儿闹钟全部撤销；
  /// - 时间变更的闹钟先撤再重排；
  /// - 时间一致且仍在系统队列中的闹钟保持不动。
  static Future<void> reconcileReminders(
    List<ScheduledCourseReminder> reminders, {
    int? advanceMinutes,
    Map<int, int> inGraceSchedule = const <int, int>{},
  }) async {
    final service = NotificationService.instance;
    await service.ensureInitialized();

    final prefs = await PrefsService.getInstanceAsync();
    final advance = CourseReminderHelper.normalizeAdvanceMinutes(
      advanceMinutes ?? prefs.getInt(PrefsKeys.NOTIFICATION_TIME),
    );
    final now = _nowInCampus();
    final nowMs = now.millisecondsSinceEpoch;

    // 仅保留仍在未来的提醒并按 id 去重
    final desiredById = <int, ScheduledCourseReminder>{};
    for (final item in reminders) {
      if (item.reminderTime.millisecondsSinceEpoch > nowMs) {
        desiredById[item.target.notificationId] = item;
      }
    }

    if (_useAndroidNativeAlarm) {
      await _reconcileAndroidNative(
        service: service,
        desiredById: desiredById,
        advance: advance,
        inGraceSchedule: inGraceSchedule,
      );
      return;
    }

    final state = await _loadCleanPlan(nowMs: nowMs);
    final plan = state.plan;
    final pending = state.pending;

    // 仅当系统里原有排期时刻与今日宽限窗口一致时才予以保留，避免忽略/改期后的脏数据借宽限期残留
    final graceProtectedIds = <int>{
      for (final entry in inGraceSchedule.entries)
        if (plan[entry.key] == entry.value) entry.key,
    };

    // 撤销所有不在目标列表中的系统待触发通知（包括 plan 中没有记录的孤儿通知）
    for (final existingId in pending.toList()) {
      if (!desiredById.containsKey(existingId) &&
          !graceProtectedIds.contains(existingId)) {
        await service.notifications.cancel(id: existingId);
        pending.remove(existingId);
        plan.remove(existingId);
        AppLogger.debug('撤销已失效或已移除的课程通知 id=$existingId');
      }
    }

    for (final planId in plan.keys.toList()) {
      if (!desiredById.containsKey(planId) &&
          !graceProtectedIds.contains(planId)) {
        plan.remove(planId);
      }
    }

    final l10n = service._l10n;
    for (final item in desiredById.values) {
      final id = item.target.notificationId;
      final scheduledMs = item.reminderTime.millisecondsSinceEpoch;
      if (plan[id] == scheduledMs && pending.contains(id)) {
        continue;
      }

      if (pending.contains(id)) {
        await service.notifications.cancel(id: id);
        pending.remove(id);
        plan.remove(id);
      }

      final scheduled = await service.scheduleCourseReminder(
        id: id,
        title: l10n.courseReminderTitle,
        body: item.course.courseName,
        reminderTime: item.reminderTime,
        advanceMinutes: advance,
      );

      if (scheduled) {
        plan[id] = scheduledMs;
        pending.add(id);
      }
    }

    await service._writePlan(plan);
  }

  static Future<void> _reconcileAndroidNative({
    required NotificationService service,
    required Map<int, ScheduledCourseReminder> desiredById,
    required int advance,
    required Map<int, int> inGraceSchedule,
  }) async {
    if (!await service._canScheduleExactOnAndroid()) {
      await service._sendAndroidBroadcast(action: androidActionCancelAll);
      await service._writePlan(<int, int>{});
      return;
    }

    final previousPlan = await service._readPlan();
    final l10n = service._l10n;
    final specsPayload = <Map<String, Object>>[];
    final nextPlan = <int, int>{};

    // 已到点但系统可能还没送达的提醒也要告诉原生侧，否则会被当作已移除而撤销。
    // 标题留空表示只保留原生侧已有的记录，不重新注册。
    for (final entry in inGraceSchedule.entries) {
      if (previousPlan[entry.key] == entry.value) {
        nextPlan[entry.key] = entry.value;
        specsPayload.add(<String, Object>{
          'id': entry.key,
          'title': '',
          'body': '',
          'scheduledAtMs': entry.value,
        });
      }
    }

    for (final item in desiredById.values) {
      final id = item.target.notificationId;
      final scheduledMs = item.reminderTime.millisecondsSinceEpoch;
      final courseStartMs = item.courseStart.millisecondsSinceEpoch;
      specsPayload.add(<String, Object>{
        'id': id,
        'title': l10n.courseReminderTitle,
        'body':
            '${item.course.courseName} ${l10n.courseReminderStartsIn(advance)}',
        'scheduledAtMs': scheduledMs,
        'courseStartMs': courseStartMs,
      });
      nextPlan[id] = scheduledMs;
    }

    await service._sendAndroidBroadcast(
      action: androidActionSync,
      arguments: <String, Object?>{'alarmsJson': jsonEncode(specsPayload)},
    );
    await service._writePlan(nextPlan);
  }

  /// 校准 [targetDate] 当天的课程提醒排期（兼容直接传入当日课程列表的调用方）。
  static Future<void> remindList(
    List<CourseModel> courses, {
    DateTime? targetDate,
  }) async {
    final service = NotificationService.instance;
    await service.ensureInitialized();

    final prefs = await PrefsService.getInstanceAsync();
    final advance = CourseReminderHelper.normalizeAdvanceMinutes(
      prefs.getInt(PrefsKeys.NOTIFICATION_TIME),
    );
    final now = _nowInCampus();
    final nowMs = now.millisecondsSinceEpoch;
    final staleBeforeMs = nowMs - _staleGrace.inMilliseconds;
    final effectiveDate =
        targetDate ?? CourseReminderHelper.campusWallClockNow(now);

    final upcoming = <ScheduledCourseReminder>[];
    final inGrace = <int, int>{};
    final seenIds = <int>{};

    for (final course in courses) {
      final target = CourseReminderHelper.buildTarget(
        course: course,
        courseDate: effectiveDate,
      );
      if (target == null) {
        continue;
      }

      final courseStart = CourseReminderHelper.toCampusTime(target.courseTime);
      final reminderTime = CourseReminderHelper.resolveReminderTime(
        target: target,
        advanceMinutes: advance,
        now: now,
      );

      if (reminderTime != null) {
        if (seenIds.add(target.notificationId)) {
          upcoming.add(
            ScheduledCourseReminder(
              course: course,
              target: target,
              reminderTime: reminderTime,
              courseStart: courseStart,
            ),
          );
        }
      } else {
        final rawReminder = courseStart.subtract(Duration(minutes: advance));
        final courseDay = tz.TZDateTime(
          CourseReminderHelper.campusLocation,
          effectiveDate.year,
          effectiveDate.month,
          effectiveDate.day,
        );
        final rawMs = rawReminder.millisecondsSinceEpoch;
        if (!rawReminder.isBefore(courseDay) &&
            rawMs <= nowMs &&
            rawMs > staleBeforeMs) {
          inGrace[target.notificationId] = rawMs;
        }
      }
    }

    await reconcileReminders(
      upcoming,
      advanceMinutes: advance,
      inGraceSchedule: inGrace,
    );
  }
}
