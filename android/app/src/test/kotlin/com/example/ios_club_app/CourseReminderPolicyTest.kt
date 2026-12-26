package com.example.ios_club_app

import com.example.ios_club_app.CourseReminderPolicy.CourseAlarmSpec
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CourseReminderPolicyTest {
    @Test
    fun should_drop_stale_alarms_when_delayed_until_midnight_by_doze_or_process_freeze() {
        val midnightMs = 1_792_598_400_000L // 00:00:00
        val daytimeAlarms = listOf(
            CourseAlarmSpec(1, "课程提醒", "高等数学 将在15分钟后开始", midnightMs - 16 * 3600_000L - 15 * 60_000L),
            CourseAlarmSpec(2, "课程提醒", "大学英语 将在15分钟后开始", midnightMs - 14 * 3600_000L - 5 * 60_000L),
            CourseAlarmSpec(3, "课程提醒", "线性代数 将在15分钟后开始", midnightMs - 10 * 3600_000L - 15 * 60_000L),
            CourseAlarmSpec(4, "课程提醒", "大学物理 将在15分钟后开始", midnightMs - 8 * 3600_000L - 15 * 60_000L),
            CourseAlarmSpec(5, "课程提醒", "数据结构 将在15分钟后开始", midnightMs - 4 * 3600_000L - 45 * 60_000L),
            CourseAlarmSpec(6, "课程提醒", "程序设计 将在15分钟后开始", midnightMs - 3 * 3600_000L - 45 * 60_000L),
        )

        for (spec in daytimeAlarms) {
            assertFalse(
                "Expected delayed daytime alarm id=${spec.id} to be dropped at 0:00",
                CourseReminderPolicy.shouldDeliverNow(spec, nowMs = midnightMs),
            )
        }
    }

    @Test
    fun should_deliver_alarm_when_on_time_or_within_doze_grace_window() {
        val scheduledMs = 1_792_626_300_000L // 07:45:00
        val courseStartMs = scheduledMs + 15 * 60_000L
        val spec = CourseAlarmSpec(10, "课程提醒", "高等数学 将在15分钟后开始", scheduledMs, courseStartMs)

        assertTrue(CourseReminderPolicy.shouldDeliverNow(spec, nowMs = scheduledMs))
        assertTrue(
            CourseReminderPolicy.shouldDeliverNow(
                spec,
                nowMs = scheduledMs + CourseReminderPolicy.STALE_GRACE_MS,
            ),
        )
        assertFalse(
            CourseReminderPolicy.shouldDeliverNow(
                spec,
                nowMs = scheduledMs + CourseReminderPolicy.STALE_GRACE_MS + 1L,
            ),
        )
        assertFalse(
            CourseReminderPolicy.shouldDeliverNow(
                spec,
                nowMs = scheduledMs,
                isReminderEnabled = false,
            ),
        )
    }

    @Test
    fun should_purge_expired_alarms_and_keep_only_future_ones_when_boot_or_package_replaced_at_midnight() {
        val midnightMs = 1_792_598_400_000L
        val stored = (1..6).map { index ->
            CourseAlarmSpec(
                id = index,
                title = "课程提醒",
                body = "昨日课程$index",
                scheduledAtMs = midnightMs - index * 3600_000L,
            )
        } + listOf(
            CourseAlarmSpec(
                id = 101,
                title = "课程提醒",
                body = "今日早八",
                scheduledAtMs = midnightMs + 7 * 3600_000L + 45 * 60_000L,
            ),
            CourseAlarmSpec(
                id = 102,
                title = "课程提醒",
                body = "今日十点",
                scheduledAtMs = midnightMs + 9 * 3600_000L + 55 * 60_000L,
            ),
        )

        val plan = CourseReminderPolicy.computeBootReschedulePlan(stored, nowMs = midnightMs)

        assertEquals(setOf(1, 2, 3, 4, 5, 6), plan.expiredIds)
        assertEquals(listOf(101, 102), plan.toSchedule.map { it.id })
    }

    @Test
    fun should_cancel_removed_and_past_ids_when_computing_sync_plan() {
        val nowMs = 1_000_000L
        val expiredAtMs = nowMs - CourseReminderPolicy.STALE_GRACE_MS - 1L
        val stored = listOf(
            CourseAlarmSpec(10, "课程提醒", "过期课", expiredAtMs),
            CourseAlarmSpec(20, "课程提醒", "保留课", nowMs + 60_000L),
            CourseAlarmSpec(30, "课程提醒", "移除课", nowMs + 60_000L),
        )
        val incoming = listOf(
            // 10 已超过宽限期，应被取消且不再排入
            CourseAlarmSpec(10, "课程提醒", "过期课", expiredAtMs),
            // 20 仍在未来，应保留并不进入 idsToCancel
            CourseAlarmSpec(20, "课程提醒", "保留课", nowMs + 60_000L),
            // 30 被用户忽略/删除（不在 incoming），应进入 idsToCancel
            // 40 新增课程，应进入 toSchedule
            CourseAlarmSpec(40, "课程提醒", "新增课", nowMs + 30_000L),
        )

        val syncPlan = CourseReminderPolicy.computeSyncPlan(stored, incoming, nowMs)

        assertEquals(setOf(10, 30), syncPlan.idsToCancel)
        assertEquals(listOf(40, 20), syncPlan.toSchedule.map { it.id })
        assertEquals(emptyList<CourseAlarmSpec>(), syncPlan.toRetain)
    }

    @Test
    fun should_keep_undelivered_alarm_when_sync_runs_within_grace_window() {
        val scheduledMs = 1_792_626_300_000L // 07:45
        val nowMs = scheduledMs + 5 * 60_000L // 07:50
        val delayed = CourseAlarmSpec(10, "课程提醒", "高等数学 将在15分钟后开始", scheduledMs)
        val ignored = CourseAlarmSpec(20, "课程提醒", "已忽略的课", scheduledMs)
        val moved = CourseAlarmSpec(30, "课程提醒", "改期的课", scheduledMs)
        // 与 Dart 侧发送的内容一致：宽限期条目只有 id 和时刻
        val incoming = CourseReminderPolicy.decodeSpecs(
            """[
              {"id":10,"title":"","body":"","scheduledAtMs":$scheduledMs},
              {"id":30,"title":"","body":"","scheduledAtMs":${scheduledMs + 60_000L}},
              {"id":40,"title":"","body":"","scheduledAtMs":$scheduledMs}
            ]""",
        )

        val plan = CourseReminderPolicy.computeSyncPlan(
            listOf(delayed, ignored, moved),
            incoming,
            nowMs,
        )

        assertEquals(listOf(delayed), plan.toRetain)
        assertEquals(setOf(20, 30), plan.idsToCancel)
        assertEquals(emptyList<CourseAlarmSpec>(), plan.toSchedule)
    }

    @Test
    fun should_keep_undelivered_alarm_without_rescheduling_when_clock_changes_within_grace_window() {
        val scheduledMs = 1_792_626_300_000L
        val delayed = CourseAlarmSpec(10, "课程提醒", "高等数学", scheduledMs)

        val within = CourseReminderPolicy.computeBootReschedulePlan(
            listOf(delayed),
            nowMs = scheduledMs + CourseReminderPolicy.STALE_GRACE_MS,
        )
        assertEquals(listOf(delayed), within.toRetain)
        assertEquals(emptySet<Int>(), within.expiredIds)
        assertEquals(emptyList<CourseAlarmSpec>(), within.toSchedule)

        val after = CourseReminderPolicy.computeBootReschedulePlan(
            listOf(delayed),
            nowMs = scheduledMs + CourseReminderPolicy.STALE_GRACE_MS + 1L,
        )
        assertEquals(setOf(10), after.expiredIds)
        assertEquals(emptyList<CourseAlarmSpec>(), after.toRetain)
    }

    @Test
    fun should_not_schedule_blank_reminder_when_clock_moves_back_before_grace_entry() {
        val nowMs = 1_000_000L
        val stored = CourseAlarmSpec(10, "课程提醒", "高等数学", nowMs + 1L)
        val incoming = listOf(
            CourseAlarmSpec(10, "", "", nowMs + 1L),
            CourseAlarmSpec(11, "", "", nowMs + 1L),
        )

        val plan = CourseReminderPolicy.computeSyncPlan(listOf(stored), incoming, nowMs)

        assertEquals(listOf(stored), plan.toSchedule)
    }

    @Test
    fun should_roundtrip_encode_and_decode_specs_with_special_characters() {
        val specs = listOf(
            CourseAlarmSpec(
                id = 42,
                title = "课程\"提醒\"",
                body = "高等数学\\A班\n将在15分钟后开始",
                scheduledAtMs = 1_792_626_300_000L,
                courseStartMs = 1_792_627_200_000L,
            ),
        )

        val encoded = CourseReminderPolicy.encodeSpecs(specs)
        val decoded = CourseReminderPolicy.decodeSpecs(encoded)

        assertEquals(specs, decoded)
        assertEquals(emptyList<CourseAlarmSpec>(), CourseReminderPolicy.decodeSpecs(""))
        assertEquals(emptyList<CourseAlarmSpec>(), CourseReminderPolicy.decodeSpecs("{invalid"))
    }

    @Test
    fun should_extract_legacy_plugin_notification_ids_when_migrating() {
        val legacyJson = """
            [
              {"id": 1001, "title": "课程提醒", "scheduledDateTime": "2026-10-20T07:45:00"},
              {"id": 1002, "title": "课程提醒", "scheduledDateTime": "2026-10-20T09:55:00"}
            ]
        """.trimIndent()

        val partition = CourseReminderPolicy.partitionPluginStore(legacyJson)!!

        assertEquals(setOf(1001, 1002), partition.courseIds)
        assertNull(partition.remainingJson)
    }

    @Test
    fun should_keep_key_expiry_entries_unchanged_when_purging_mixed_plugin_store() {
        val keyEntry = """{"id":1610612737,"title":"密钥即将到期","payload":"user-key-expiry:abc:k1:2027-01-01T00:00:00.000Z",""" +
            """"styleInformation":{"htmlFormatTitle":false,"lines":["a]","b}"]},"ledOnMs":null,"scale":1.5}"""
        val mixed = """[{"id":1001,"title":"课程提醒"},$keyEntry,{"id":1002,"payload":"other","platformSpecifics":{"id":7}}]"""

        val partition = CourseReminderPolicy.partitionPluginStore(mixed)!!

        // 嵌套对象里的 id 不能被当作通知 id
        assertEquals(setOf(1001, 1002), partition.courseIds)
        assertEquals("[$keyEntry]", partition.remainingJson)
        // 再次清理不再有课程条目，存储保持不变
        val again = CourseReminderPolicy.partitionPluginStore(partition.remainingJson)!!
        assertEquals(emptySet<Int>(), again.courseIds)
        assertEquals("[$keyEntry]", again.remainingJson)
    }

    @Test
    fun should_leave_plugin_store_alone_when_content_is_unreadable() {
        assertNull(CourseReminderPolicy.partitionPluginStore("[{broken"))
        assertEquals(
            emptySet<Int>(),
            CourseReminderPolicy.partitionPluginStore(null)!!.courseIds,
        )
    }
}
