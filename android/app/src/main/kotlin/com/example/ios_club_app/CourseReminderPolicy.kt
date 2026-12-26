package com.example.ios_club_app

/**
 * 课程提醒原生排期与投递策略（纯 Kotlin，便于 JVM 单元测试）。
 *
 * 解决两类 Android 半夜集中误弹问题：
 * 1. 应用静默更新（MY_PACKAGE_REPLACED）/ 开机（BOOT_COMPLETED）/ 时钟变更重排时，
 *    绝不把已经过期的历史闹钟重新注册进 AlarmManager（否则 AlarmManager 会当场全部触发）。
 * 2. 国产 ROM 冻结进程 / Doze 延迟数小时后在 0:00 解冻集中派发广播时，
 *    投递前核对当前时刻与计划触发时刻，超过宽限期的过期提醒直接丢弃。
 */
object CourseReminderPolicy {
    /** Doze 延迟容忍窗口（15 分钟），与 Dart 侧 NotificationService 保持一致。 */
    const val STALE_GRACE_MS: Long = 15 * 60 * 1000L

    /** 单应用待触发闹钟安全上限（低于 Android 500 个硬限制）。 */
    const val MAX_PENDING_ALARMS: Int = 450

    data class CourseAlarmSpec(
        val id: Int,
        val title: String,
        val body: String,
        val scheduledAtMs: Long,
        val courseStartMs: Long = 0L,
    )

    /** 密钥到期提醒的 payload 前缀，与 Dart 侧 keyExpiryPayloadPrefix 保持一致。 */
    const val KEY_EXPIRY_PAYLOAD_PREFIX: String = "user-key-expiry:"

    /**
     * @property toRetain 已到点但仍在宽限期内的已有闹钟：系统可能延迟送达，
     *   既不撤销也不重新注册，只保留记录。
     */
    data class SyncPlan(
        val toSchedule: List<CourseAlarmSpec>,
        val idsToCancel: Set<Int>,
        val toRetain: List<CourseAlarmSpec> = emptyList(),
    )

    data class BootReschedulePlan(
        val toSchedule: List<CourseAlarmSpec>,
        val expiredIds: Set<Int>,
        val toRetain: List<CourseAlarmSpec> = emptyList(),
    )

    /**
     * @property courseIds 插件存储中的课程通知，需要撤销。
     * @property remainingJson 只含密钥到期提醒的存储内容，原样保留每一条；没有时为 null。
     */
    data class PluginStorePartition(
        val courseIds: Set<Int>,
        val remainingJson: String?,
    )

    /**
     * 判断闹钟广播到达时是否仍应弹出通知。
     */
    fun shouldDeliverNow(
        spec: CourseAlarmSpec,
        nowMs: Long,
        isReminderEnabled: Boolean = true,
        staleGraceMs: Long = STALE_GRACE_MS,
    ): Boolean {
        if (!isReminderEnabled) return false
        // 超过计划提醒时间 + 宽限期：属于冻结/Doze 积压或脏闹钟，静默丢弃
        if (nowMs > spec.scheduledAtMs + staleGraceMs) return false
        if (spec.courseStartMs > spec.scheduledAtMs &&
            nowMs > spec.courseStartMs + staleGraceMs
        ) {
            return false
        }
        return true
    }

    /**
     * 计算全量同步计划：
     * - 仅注册严格处于未来的提醒（避免向 AlarmManager 注册过去时刻导致立即弹出）；
     * - 已到点但仍在宽限期内、且与已有记录时刻一致的提醒原样保留；
     * - 撤销所有不再属于本次目标集合的旧闹钟 ID。
     *
     * Dart 侧用空标题表示“只保留已有记录”，这类条目不会被注册成新闹钟。
     */
    fun computeSyncPlan(
        stored: List<CourseAlarmSpec>,
        incoming: List<CourseAlarmSpec>,
        nowMs: Long,
        maxAlarms: Int = MAX_PENDING_ALARMS,
        staleGraceMs: Long = STALE_GRACE_MS,
    ): SyncPlan {
        val storedById = stored.associateBy { it.id }
        val future = LinkedHashMap<Int, CourseAlarmSpec>()
        val retained = LinkedHashMap<Int, CourseAlarmSpec>()
        for (spec in incoming) {
            val existing = storedById[spec.id]?.takeIf { it.scheduledAtMs == spec.scheduledAtMs }
            if (spec.scheduledAtMs > nowMs) {
                val usable = if (spec.title.isEmpty()) existing else spec
                if (usable != null) future[spec.id] = usable
            } else if (existing != null && nowMs <= spec.scheduledAtMs + staleGraceMs) {
                retained[spec.id] = existing
            }
        }
        val active = future.values
            .sortedBy { it.scheduledAtMs }
            .take(maxAlarms)
        val keptIds = active.mapTo(HashSet()) { it.id } + retained.keys
        val idsToCancel = stored.map { it.id }.filterTo(LinkedHashSet()) { it !in keptIds }
        return SyncPlan(
            toSchedule = active,
            idsToCancel = idsToCancel,
            toRetain = retained.values.filter { it.id !in future },
        )
    }

    /**
     * 计算开机 / 应用更新 / 时间变更后的重排计划：
     * 已到点的条目绝不重新塞回 AlarmManager；超过宽限期的标记清理，宽限期内的保留原闹钟。
     */
    fun computeBootReschedulePlan(
        stored: List<CourseAlarmSpec>,
        nowMs: Long,
        maxAlarms: Int = MAX_PENDING_ALARMS,
    ): BootReschedulePlan {
        val sync = computeSyncPlan(stored, stored, nowMs, maxAlarms)
        return BootReschedulePlan(
            toSchedule = sync.toSchedule,
            expiredIds = sync.idsToCancel,
            toRetain = sync.toRetain,
        )
    }

    /**
     * 序列化为紧凑 JSON 数组，不依赖 Android 框架类以便在 JVM 单测中直接验证。
     */
    fun encodeSpecs(specs: List<CourseAlarmSpec>): String {
        if (specs.isEmpty()) return "[]"
        val sb = StringBuilder("[")
        specs.forEachIndexed { index, spec ->
            if (index > 0) sb.append(',')
            sb.append('{')
            sb.append("\"id\":").append(spec.id).append(',')
            sb.append("\"title\":\"").append(escapeJson(spec.title)).append("\",")
            sb.append("\"body\":\"").append(escapeJson(spec.body)).append("\",")
            sb.append("\"scheduledAtMs\":").append(spec.scheduledAtMs).append(',')
            sb.append("\"courseStartMs\":").append(spec.courseStartMs)
            sb.append('}')
        }
        sb.append(']')
        return sb.toString()
    }

    /**
     * 反序列化 JSON 数组；格式异常时安全返回空列表。
     */
    fun decodeSpecs(raw: String?): List<CourseAlarmSpec> {
        if (raw.isNullOrBlank()) return emptyList()
        return try {
            SimpleJsonArrayParser(raw).parseSpecs()
        } catch (_: Exception) {
            emptyList()
        }
    }

    /**
     * 拆分 flutter_local_notifications 的 scheduled_notifications JSON：
     * 课程通知是旧版遗留，需要撤销；密钥到期提醒仍由插件管理，必须原样保留。
     *
     * 内容无法解析时返回 null，调用方不应改动存储。
     */
    fun partitionPluginStore(raw: String?): PluginStorePartition? {
        if (raw.isNullOrBlank()) return PluginStorePartition(emptySet(), null)
        return try {
            val courseIds = LinkedHashSet<Int>()
            val remaining = ArrayList<String>()
            for ((entry, source) in SimpleJsonArrayParser(raw).parseObjects()) {
                val payload = entry["payload"] as? String
                if (payload != null && payload.startsWith(KEY_EXPIRY_PAYLOAD_PREFIX)) {
                    remaining.add(source)
                } else {
                    (entry["id"] as? Long)?.let { courseIds.add(it.toInt()) }
                }
            }
            PluginStorePartition(
                courseIds = courseIds,
                remainingJson = remaining.takeIf { it.isNotEmpty() }?.joinToString(",", "[", "]"),
            )
        } catch (_: Exception) {
            null
        }
    }

    private fun escapeJson(value: String): String {
        val sb = StringBuilder(value.length + 8)
        for (ch in value) {
            when (ch) {
                '\\' -> sb.append("\\\\")
                '"' -> sb.append("\\\"")
                '\b' -> sb.append("\\b")
                '\u000C' -> sb.append("\\f")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\t' -> sb.append("\\t")
                else -> {
                    if (ch.code < 0x20) {
                        sb.append("\\u").append(ch.code.toString(16).padStart(4, '0'))
                    } else {
                        sb.append(ch)
                    }
                }
            }
        }
        return sb.toString()
    }

    private class SimpleJsonArrayParser(private val src: String) {
        private var pos: Int = 0

        fun parseSpecs(): List<CourseAlarmSpec> = parseObjects().mapNotNull { (obj, _) ->
            val id = (obj["id"] as? Long)?.toInt()
            val title = obj["title"] as? String
            val body = obj["body"] as? String
            val scheduledAtMs = obj["scheduledAtMs"] as? Long
            val courseStartMs = (obj["courseStartMs"] as? Long) ?: 0L
            if (id != null && title != null && body != null && scheduledAtMs != null) {
                CourseAlarmSpec(
                    id = id,
                    title = title,
                    body = body,
                    scheduledAtMs = scheduledAtMs,
                    courseStartMs = courseStartMs,
                )
            } else {
                null
            }
        }

        /** 解析顶层数组，返回每个对象及其原始文本。 */
        fun parseObjects(): List<Pair<Map<String, Any?>, String>> {
            skipWhitespace()
            expect('[')
            skipWhitespace()
            if (peek() == ']') {
                pos++
                return emptyList()
            }
            val list = ArrayList<Pair<Map<String, Any?>, String>>()
            while (true) {
                skipWhitespace()
                val start = pos
                val obj = parseObject()
                list.add(obj to src.substring(start, pos))
                skipWhitespace()
                when (peek()) {
                    ',' -> pos++
                    ']' -> {
                        pos++
                        return list
                    }
                    else -> throw IllegalArgumentException("Expected ',' or ']' at $pos")
                }
            }
        }

        private fun parseObject(): Map<String, Any?> {
            expect('{')
            skipWhitespace()
            val map = HashMap<String, Any?>()
            if (peek() == '}') {
                pos++
                return map
            }
            while (pos < src.length) {
                skipWhitespace()
                val key = parseString()
                skipWhitespace()
                expect(':')
                skipWhitespace()
                val value = parseValue()
                map[key] = value
                skipWhitespace()
                when (peek()) {
                    ',' -> pos++
                    '}' -> {
                        pos++
                        break
                    }
                    else -> throw IllegalArgumentException("Expected ',' or '}' at $pos")
                }
            }
            return map
        }

        private fun parseValue(): Any? {
            skipWhitespace()
            return when (val ch = peek()) {
                '"' -> parseString()
                '{' -> parseObject()
                '[' -> {
                    parseNestedArray()
                    null
                }
                't' -> {
                    expectLiteral("true")
                    true
                }
                'f' -> {
                    expectLiteral("false")
                    false
                }
                'n' -> {
                    expectLiteral("null")
                    null
                }
                '-', in '0'..'9' -> parseLong()
                else -> throw IllegalArgumentException("Unexpected char '$ch' at $pos")
            }
        }

        private fun parseNestedArray() {
            expect('[')
            skipWhitespace()
            if (peek() == ']') {
                pos++
                return
            }
            while (pos < src.length) {
                parseValue()
                skipWhitespace()
                when (peek()) {
                    ',' -> pos++
                    ']' -> {
                        pos++
                        return
                    }
                    else -> throw IllegalArgumentException("Invalid array at $pos")
                }
            }
        }

        private fun parseString(): String {
            expect('"')
            val sb = StringBuilder()
            while (pos < src.length) {
                val ch = src[pos++]
                if (ch == '"') return sb.toString()
                if (ch == '\\') {
                    if (pos >= src.length) throw IllegalArgumentException("Unterminated escape")
                    when (val esc = src[pos++]) {
                        '"' -> sb.append('"')
                        '\\' -> sb.append('\\')
                        '/' -> sb.append('/')
                        'b' -> sb.append('\b')
                        'f' -> sb.append('\u000C')
                        'n' -> sb.append('\n')
                        'r' -> sb.append('\r')
                        't' -> sb.append('\t')
                        'u' -> {
                            if (pos + 4 > src.length) {
                                throw IllegalArgumentException("Invalid unicode escape")
                            }
                            val hex = src.substring(pos, pos + 4)
                            sb.append(hex.toInt(16).toChar())
                            pos += 4
                        }
                        else -> sb.append(esc)
                    }
                } else {
                    sb.append(ch)
                }
            }
            throw IllegalArgumentException("Unterminated string")
        }

        private fun parseLong(): Long {
            val start = pos
            if (peek() == '-') pos++
            while (pos < src.length && src[pos] in '0'..'9') {
                pos++
            }
            // Skip fractional / exponent part if present
            val intPart = src.substring(start, pos)
            if (pos < src.length && (src[pos] == '.' || src[pos] == 'e' || src[pos] == 'E')) {
                while (pos < src.length && src[pos] !in charArrayOf(',', '}', ']', ' ', '\n', '\r', '\t')) {
                    pos++
                }
            }
            return intPart.toLong()
        }

        private fun expectLiteral(literal: String) {
            if (!src.startsWith(literal, pos)) {
                throw IllegalArgumentException("Expected $literal at $pos")
            }
            pos += literal.length
        }

        private fun skipWhitespace() {
            while (pos < src.length && src[pos].isWhitespace()) {
                pos++
            }
        }

        private fun peek(): Char {
            if (pos >= src.length) throw IllegalArgumentException("Unexpected EOF")
            return src[pos]
        }

        private fun expect(expected: Char) {
            val actual = peek()
            if (actual != expected) {
                throw IllegalArgumentException("Expected '$expected' but got '$actual' at $pos")
            }
            pos++
        }
    }
}
