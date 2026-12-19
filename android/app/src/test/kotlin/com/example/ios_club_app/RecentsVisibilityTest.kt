package com.example.ios_club_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RecentsVisibilityTest {
    @Test fun should_allow_retry_when_task_is_missing() = checkRetry { false }

    @Test fun should_allow_retry_when_system_throws() = checkRetry { throw SecurityException() }

    @Test fun should_allow_disabling_without_retry_when_restore_fails() {
        val requests = mutableListOf<Boolean>()
        val recents = RecentsVisibility({ hidden ->
            requests.add(hidden)
            !hidden
        }, {})

        recents.restore(true)
        assertTrue(recents.restoreFailed)
        assertTrue(recents.setHidden(false))
        assertFalse(recents.hidden)
        assertFalse(recents.restoreFailed)
        recents.restore(false)
        assertEquals(listOf(true, false), requests)
    }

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
