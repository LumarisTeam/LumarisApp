package com.example.ios_club_app.shortcuts

import org.junit.Assert.assertEquals
import org.junit.Test

class PinnedIconsTest {
    @Test fun should_retry_only_unsynced_shortcuts_when_rate_limited() {
        val synced = mutableMapOf("bus" to "new", "external.bus" to "old")
        val attempts = mutableListOf<List<String>>()
        fun sync(success: Boolean) = syncPinnedIcons(
            mapOf("bus" to "Bus", "external.bus" to "Bus"),
            mapOf("bus" to "Bus"), mapOf("bus" to "new"),
            syncedGlyph = synced::get,
            update = { changes ->
                attempts.add(changes.map { it.pinnedId })
                success
            },
            save = { changes -> changes.forEach { synced[it.pinnedId] = it.glyph } }
        )

        sync(false)
        assertEquals("old", synced["external.bus"])
        sync(true)
        sync(true)
        assertEquals("new", synced["external.bus"])
        assertEquals(listOf(listOf("external.bus"), listOf("external.bus")), attempts)
    }
}
