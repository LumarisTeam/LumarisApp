package com.example.ios_club_app

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.Log
import androidx.core.app.AlarmManagerCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver
import com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver

/**
 * Android 原生课程提醒闹钟调度与广播接收器。
 *
 * 接管课程提醒在 Android 上的 AlarmManager 注册、开机/应用更新重排与到点展示：
 * - 同步（[ACTION_SYNC]）时做全量对齐，撤销已移除/改期的旧闹钟并清理旧版插件遗留的课程排期；
 * - 开机 / 应用覆盖更新 / 时间变更时只重排仍在未来的提醒，彻底杜绝过期闹钟被集中触发；
 * - 闹钟到点（[ACTION_FIRE]）时通过 [CourseReminderPolicy.shouldDeliverNow] 校验有效期，
 *   超过 15 分钟宽限期的冻结/Doze 积压广播直接静默丢弃，不会在 0:00 突然补弹。
 *
 * 密钥到期提醒由 flutter_local_notifications 管理，这里不撤销，并在开机 / 更新后交回插件重新注册。
 */
class CourseReminderReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "CourseReminderReceiver"

        const val ACTION_SYNC = "com.example.ios_club_app.course_reminder.SYNC"
        const val ACTION_CANCEL_ALL = "com.example.ios_club_app.course_reminder.CANCEL_ALL"
        const val ACTION_FIRE = "com.example.ios_club_app.course_reminder.FIRE"

        const val EXTRA_ALARMS_JSON = "alarmsJson"
        const val EXTRA_ALARM_ID = "alarmId"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_SCHEDULED_AT_MS = "scheduledAtMs"
        const val EXTRA_COURSE_START_MS = "courseStartMs"

        private const val PREFS_NAME = "course_reminder_native_alarms"
        private const val KEY_ALARMS_JSON = "alarms_json"

        private const val LEGACY_PLUGIN_PREFS = "scheduled_notifications"
        private const val LEGACY_PLUGIN_KEY = "scheduled_notifications"

        private const val FLUTTER_PREFS = "FlutterSharedPreferences"
        private const val FLUTTER_IS_REMIND_KEY = "flutter.is_remind"

        private const val CHANNEL_ID = "ios_club_app_course_reminders"
        private const val CHANNEL_NAME = "课程通知"
        private const val CHANNEL_DESC = "进行每日课表的课程通知"

        /** 通知发出后 45 分钟自动从状态栏消失，避免过期提醒长期堆积。 */
        private const val NOTIFICATION_TIMEOUT_MS = 45 * 60 * 1000L

        private val RESCHEDULE_ACTIONS = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            "android.intent.action.QUICKBOOT_POWERON",
            "com.htc.intent.action.QUICKBOOT_POWERON",
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
        )
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        try {
            when {
                action == ACTION_SYNC -> handleSync(context, intent)
                action == ACTION_CANCEL_ALL -> handleCancelAll(context)
                action == ACTION_FIRE -> handleFire(context, intent)
                action in RESCHEDULE_ACTIONS -> handleBootOrTimeChange(context, intent, action)
            }
        } catch (e: Exception) {
            Log.e(TAG, "处理课程提醒广播异常: action=$action", e)
        }
    }

    private fun handleSync(context: Context, intent: Intent) {
        purgeLegacyPluginAlarms(context)

        val incomingRaw = intent.getStringExtra(EXTRA_ALARMS_JSON)
        val incoming = CourseReminderPolicy.decodeSpecs(incomingRaw)
        val stored = loadStoredSpecs(context)
        val nowMs = System.currentTimeMillis()

        val plan = CourseReminderPolicy.computeSyncPlan(stored, incoming, nowMs)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager

        if (alarmManager != null) {
            for (cancelId in plan.idsToCancel) {
                cancelNativeAlarm(context, alarmManager, cancelId)
            }
            val scheduledSpecs = ArrayList<CourseReminderPolicy.CourseAlarmSpec>(plan.toSchedule.size)
            for (spec in plan.toSchedule) {
                if (scheduleNativeAlarm(context, alarmManager, spec)) {
                    scheduledSpecs.add(spec)
                }
            }
            saveStoredSpecs(context, plan.toRetain + scheduledSpecs)
            Log.d(
                TAG,
                "同步课程提醒完成: scheduled=${scheduledSpecs.size}, cancelled=${plan.idsToCancel.size}"
            )
        } else {
            saveStoredSpecs(context, emptyList())
        }
    }

    private fun handleCancelAll(context: Context) {
        purgeLegacyPluginAlarms(context)

        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        val stored = loadStoredSpecs(context)
        if (alarmManager != null) {
            for (spec in stored) {
                cancelNativeAlarm(context, alarmManager, spec.id)
            }
        }
        saveStoredSpecs(context, emptyList())
        Log.d(TAG, "已取消全部原生课程提醒 (${stored.size})")
    }

    private fun handleBootOrTimeChange(context: Context, intent: Intent, action: String) {
        // 升级覆盖安装或开机时，先清理旧版 flutter_local_notifications 遗留缓存，防止其复活
        purgeLegacyPluginAlarms(context)
        restoreKeyExpiryAlarms(context, intent)

        if (!isReminderEnabledInPrefs(context)) {
            handleCancelAll(context)
            return
        }

        val stored = loadStoredSpecs(context)
        if (stored.isEmpty()) return

        val nowMs = System.currentTimeMillis()
        val bootPlan = CourseReminderPolicy.computeBootReschedulePlan(stored, nowMs)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager

        if (alarmManager != null) {
            for (expiredId in bootPlan.expiredIds) {
                cancelNativeAlarm(context, alarmManager, expiredId)
            }
            val rescheduled = ArrayList<CourseReminderPolicy.CourseAlarmSpec>(bootPlan.toSchedule.size)
            for (spec in bootPlan.toSchedule) {
                if (scheduleNativeAlarm(context, alarmManager, spec)) {
                    rescheduled.add(spec)
                }
            }
            saveStoredSpecs(context, bootPlan.toRetain + rescheduled)
            Log.d(
                TAG,
                "系统事件($action)重排完成: kept=${rescheduled.size}, purgedExpired=${bootPlan.expiredIds.size}"
            )
        }
    }

    private fun handleFire(context: Context, intent: Intent) {
        val alarmId = intent.getIntExtra(EXTRA_ALARM_ID, -1)
        if (alarmId < 0) return

        val stored = loadStoredSpecs(context)
        val storedSpec = stored.firstOrNull { it.id == alarmId }
        if (stored.isNotEmpty()) {
            saveStoredSpecs(context, stored.filterNot { it.id == alarmId })
        }

        val spec = storedSpec ?: run {
            val title = intent.getStringExtra(EXTRA_TITLE) ?: return
            val body = intent.getStringExtra(EXTRA_BODY) ?: return
            val scheduledAtMs = intent.getLongExtra(EXTRA_SCHEDULED_AT_MS, 0L)
            if (scheduledAtMs <= 0L) return
            val courseStartMs = intent.getLongExtra(EXTRA_COURSE_START_MS, 0L)
            CourseReminderPolicy.CourseAlarmSpec(
                id = alarmId,
                title = title,
                body = body,
                scheduledAtMs = scheduledAtMs,
                courseStartMs = courseStartMs,
            )
        }

        val nowMs = System.currentTimeMillis()
        val enabled = isReminderEnabledInPrefs(context)
        if (!CourseReminderPolicy.shouldDeliverNow(spec, nowMs, isReminderEnabled = enabled)) {
            Log.i(
                TAG,
                "跳过已过期或已关闭的课程提醒: id=${spec.id}, scheduledAt=${spec.scheduledAtMs}, now=$nowMs, enabled=$enabled"
            )
            return
        }

        showCourseNotification(context, spec)
    }

    private fun scheduleNativeAlarm(
        context: Context,
        alarmManager: AlarmManager,
        spec: CourseReminderPolicy.CourseAlarmSpec,
    ): Boolean {
        if (spec.scheduledAtMs <= System.currentTimeMillis()) {
            return false
        }
        val pendingIntent = buildFirePendingIntent(context, spec, create = true) ?: return false
        return try {
            val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                alarmManager.canScheduleExactAlarms()
            if (!canExact) {
                Log.w(TAG, "缺少精确闹钟权限，跳过排期 id=${spec.id}")
                return false
            }
            AlarmManagerCompat.setExactAndAllowWhileIdle(
                alarmManager,
                AlarmManager.RTC_WAKEUP,
                spec.scheduledAtMs,
                pendingIntent,
            )
            true
        } catch (e: SecurityException) {
            Log.w(TAG, "注册精确闹钟被系统拒绝: id=${spec.id}", e)
            false
        }
    }

    private fun cancelNativeAlarm(context: Context, alarmManager: AlarmManager, id: Int) {
        val dummySpec = CourseReminderPolicy.CourseAlarmSpec(
            id = id,
            title = "",
            body = "",
            scheduledAtMs = 0L,
        )
        val pendingIntent = buildFirePendingIntent(context, dummySpec, create = false)
        if (pendingIntent != null) {
            alarmManager.cancel(pendingIntent)
            pendingIntent.cancel()
        }
    }

    private fun buildFirePendingIntent(
        context: Context,
        spec: CourseReminderPolicy.CourseAlarmSpec,
        create: Boolean,
    ): PendingIntent? {
        val intent = Intent(context, CourseReminderReceiver::class.java).apply {
            action = ACTION_FIRE
            data = Uri.parse("lumaris://course_reminder/${spec.id}")
            if (create) {
                putExtra(EXTRA_ALARM_ID, spec.id)
                putExtra(EXTRA_TITLE, spec.title)
                putExtra(EXTRA_BODY, spec.body)
                putExtra(EXTRA_SCHEDULED_AT_MS, spec.scheduledAtMs)
                putExtra(EXTRA_COURSE_START_MS, spec.courseStartMs)
            }
        }
        val flags = if (create) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        }
        return PendingIntent.getBroadcast(context, spec.id, intent, flags)
    }

    /**
     * 让插件重新注册存储中剩下的密钥到期提醒（开机后 AlarmManager 会被清空）。
     *
     * 必须在 [purgeLegacyPluginAlarms] 之后调用。插件的开机接收器没有在清单中声明：
     * 系统不保证两个接收器的先后，若它先运行，会把过期的旧课程闹钟重新注册并立即弹出。
     * 时间变更不需要处理，插件接收器会忽略这类广播。
     */
    private fun restoreKeyExpiryAlarms(context: Context, intent: Intent) {
        try {
            ScheduledNotificationBootReceiver().onReceive(context, intent)
        } catch (e: Exception) {
            Log.w(TAG, "恢复密钥到期提醒失败", e)
        }
    }

    /**
     * 清理旧版 flutter_local_notifications 缓存在 scheduled_notifications 中的课程闹钟，
     * 避免升级后旧 PendingIntent 继续触发。同一存储中的密钥到期提醒保持不变。
     */
    private fun purgeLegacyPluginAlarms(context: Context) {
        try {
            val prefs = context.getSharedPreferences(LEGACY_PLUGIN_PREFS, Context.MODE_PRIVATE)
            val raw = prefs.getString(LEGACY_PLUGIN_KEY, null)
            val partition = CourseReminderPolicy.partitionPluginStore(raw) ?: return
            val legacyIds = partition.courseIds
            if (legacyIds.isEmpty()) return

            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            if (alarmManager != null) {
                for (id in legacyIds) {
                    val legacyIntent = Intent(context, ScheduledNotificationReceiver::class.java)
                    val pending = PendingIntent.getBroadcast(
                        context,
                        id,
                        legacyIntent,
                        PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
                    )
                    if (pending != null) {
                        alarmManager.cancel(pending)
                        pending.cancel()
                    }
                }
            }
            // 值为 null 时等同于删除该键
            prefs.edit().putString(LEGACY_PLUGIN_KEY, partition.remainingJson).apply()
            Log.i(TAG, "已清理旧版插件排期缓存: count=${legacyIds.size}")
        } catch (e: Exception) {
            Log.w(TAG, "清理旧版插件排期缓存失败", e)
        }
    }

    private fun showCourseNotification(
        context: Context,
        spec: CourseReminderPolicy.CourseAlarmSpec,
    ) {
        val managerCompat = NotificationManagerCompat.from(context)
        if (!managerCompat.areNotificationsEnabled()) {
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            if (nm != null && nm.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = CHANNEL_DESC
                }
                nm.createNotificationChannel(channel)
            }
        }

        val launchIntent = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
        val contentPendingIntent = if (launchIntent != null) {
            PendingIntent.getActivity(
                context,
                spec.id,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        } else {
            null
        }

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(spec.title)
            .setContentText(spec.body)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setShowWhen(true)
            .setWhen(spec.scheduledAtMs)
            .setTimeoutAfter(NOTIFICATION_TIMEOUT_MS)
            .apply {
                if (contentPendingIntent != null) {
                    setContentIntent(contentPendingIntent)
                }
            }
            .build()

        try {
            managerCompat.notify(spec.id, notification)
        } catch (e: SecurityException) {
            Log.w(TAG, "发送课程提醒通知缺少权限: id=${spec.id}", e)
        }
    }

    private fun isReminderEnabledInPrefs(context: Context): Boolean {
        return try {
            val prefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
            if (prefs.contains(FLUTTER_IS_REMIND_KEY)) {
                prefs.getBoolean(FLUTTER_IS_REMIND_KEY, false)
            } else {
                true
            }
        } catch (_: Exception) {
            true
        }
    }

    private fun loadStoredSpecs(context: Context): List<CourseReminderPolicy.CourseAlarmSpec> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return CourseReminderPolicy.decodeSpecs(prefs.getString(KEY_ALARMS_JSON, null))
    }

    private fun saveStoredSpecs(
        context: Context,
        specs: List<CourseReminderPolicy.CourseAlarmSpec>,
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (specs.isEmpty()) {
            prefs.edit().remove(KEY_ALARMS_JSON).apply()
        } else {
            prefs.edit().putString(KEY_ALARMS_JSON, CourseReminderPolicy.encodeSpecs(specs)).apply()
        }
    }
}
