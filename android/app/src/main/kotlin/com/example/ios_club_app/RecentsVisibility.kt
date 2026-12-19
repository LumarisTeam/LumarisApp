package com.example.ios_club_app

/** 当前任务的实际执行结果。持久化偏好只在用户操作成功后由 Activity 写入。 */
internal class RecentsVisibility(
    private val applyToTask: (Boolean) -> Boolean,
    private val logFailure: (Exception) -> Unit,
) {
    var hidden = false
        private set
    var restoreFailed = false
        private set

    fun restore(preferred: Boolean) {
        hidden = preferred && setHidden(true)
        restoreFailed = preferred && !hidden
    }

    fun setHidden(value: Boolean): Boolean {
        try {
            if (!applyToTask(value)) return false
        } catch (error: Exception) {
            logFailure(error)
            return false
        }
        hidden = value
        restoreFailed = false
        return true
    }
}
