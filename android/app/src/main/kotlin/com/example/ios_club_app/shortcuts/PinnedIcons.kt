package com.example.ios_club_app.shortcuts

internal data class PinnedIcon(val pinnedId: String, val actionId: String, val title: String, val glyph: String)

// The picker reads desired glyphs immediately. Only acknowledge launcher updates after success.
internal fun syncPinnedIcons(
    pinnedTitles: Map<String, String>,
    titles: Map<String, String>,
    icons: Map<String, String>,
    syncedGlyph: (String) -> String?,
    update: (List<PinnedIcon>) -> Boolean,
    save: (List<PinnedIcon>) -> Unit
) {
    val changes = pinnedTitles.mapNotNull { (pinnedId, currentTitle) ->
        val id = pinnedId.removePrefix("external.")
        val title = titles[id] ?: return@mapNotNull null
        val glyph = icons[id] ?: return@mapNotNull null
        if (currentTitle == title && syncedGlyph(pinnedId) == glyph) return@mapNotNull null
        PinnedIcon(pinnedId, id, title, glyph)
    }
    if (changes.isNotEmpty() && update(changes)) save(changes)
}
