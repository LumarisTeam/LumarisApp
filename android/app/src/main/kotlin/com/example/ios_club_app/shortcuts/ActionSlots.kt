package com.example.ios_club_app.shortcuts

import android.app.PendingIntent
import android.app.StatusBarManager
import android.content.ComponentName
import android.content.Context
import android.graphics.drawable.Icon
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import com.example.ios_club_app.R

class ActionSlot1 : ActionSlot(0)
class ActionSlot2 : ActionSlot(1)
class ActionSlot3 : ActionSlot(2)
class ActionSlot4 : ActionSlot(3)

abstract class ActionSlot(private val index: Int) : TileService() {
    companion object {
        private val slots = listOf(ActionSlot1::class.java, ActionSlot2::class.java, ActionSlot3::class.java, ActionSlot4::class.java)

        fun sync(context: Context, bindings: List<Map<String, String>>) {
            val editor = context.actionPrefs().edit()
            slots.indices.forEach { slot ->
                editor.putString("id.$slot", bindings.getOrNull(slot)?.get("id"))
                editor.putString("title.$slot", bindings.getOrNull(slot)?.get("title"))
            }
            editor.apply()
            slots.forEach { requestListeningState(context, ComponentName(context, it)) }
        }

        fun request(context: Context, slot: Int, title: String): Boolean {
            if (Build.VERSION.SDK_INT < 33 || slot !in slots.indices) return false
            val manager = context.getSystemService(StatusBarManager::class.java) ?: return false
            manager.requestAddTileService(
                ComponentName(context, slots[slot]), title, Icon.createWithResource(context, R.drawable.action_tile), context.mainExecutor
            ) { }
            return true
        }
    }

    override fun onStartListening() {
        super.onStartListening()
        val title = actionPrefs().getString("title.$index", null)
        qsTile?.apply {
            label = title ?: "光序 ${index + 1}"
            state = if (title == null) Tile.STATE_UNAVAILABLE else Tile.STATE_INACTIVE
            updateTile()
        }
    }

    @Suppress("DEPRECATION")
    override fun onClick() {
        super.onClick()
        unlockAndRun {
            val id = actionPrefs().getString("id.$index", null) ?: return@unlockAndRun
            val intent = actionIntent(id, "control")
            if (Build.VERSION.SDK_INT >= 34) {
                startActivityAndCollapse(PendingIntent.getActivity(this, index, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            } else {
                startActivityAndCollapse(intent)
            }
        }
    }
}
