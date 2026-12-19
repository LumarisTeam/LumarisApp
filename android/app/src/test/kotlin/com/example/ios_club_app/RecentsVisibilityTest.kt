package com.example.ios_club_app

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RecentsVisibilityTest {
    @Test fun should_allow_retry_when_task_is_missing() = checkRetry { false }

    @Test fun should_allow_retry_when_system_throws() = checkRetry { throw SecurityException() }

    private fun checkRetry(failure: () -> Boolean) {
        var available = true
        val recents = RecentsVisibility({ available || failure() }, {})
        recents.restore(true)
        assertTrue(recents.hidden)

        available = false
        recents.restore(true)
        assertFalse(recents.hidden)
        assertTrue(recents.restoreFailed)
        assertFalse(recents.setHidden(true))
        assertTrue(recents.restoreFailed)

        available = true
        assertTrue(recents.setHidden(true))
        assertTrue(recents.hidden)
        assertFalse(recents.restoreFailed)
    }
}
