package com.example.ios_club_app.shortcuts

import android.app.Activity
import android.app.AlertDialog
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.IntentFilter
import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import com.example.ios_club_app.MainActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.util.UUID

internal fun Context.actionPrefs() = getSharedPreferences("app-actions", Context.MODE_PRIVATE)

private const val OPEN = "com.example.ios_club_app.action.OPEN"
private val actionId = Regex("[A-Za-z0-9_.-]{1,512}")

private fun Context.actionBitmap(id: String): Bitmap {
    val glyph = actionPrefs().getString("glyph.$id", null) ?: "🔗"
    val code = glyph.removePrefix("icon:").toIntOrNull()?.takeIf { glyph.startsWith("icon:") && Character.isValidCodePoint(it) }
    val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textAlign = Paint.Align.CENTER
        textSize = if (code == null) 76f else 88f
        if (code != null) typeface = runCatching {
            Typeface.createFromAsset(assets, "flutter_assets/packages/cupertino_icons/assets/CupertinoIcons.ttf")
        }.getOrNull()
    }
    val symbol = if (code == null) glyph else if (paint.typeface != null) String(Character.toChars(code)) else "🔗"
    val bitmap = Bitmap.createBitmap(192, 192, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    val hue = (id.hashCode() and 0xffff) % 360
    canvas.drawColor(Color.HSVToColor(floatArrayOf(hue.toFloat(), 0.76f, 0.72f)))
    canvas.drawText(symbol, 96f, 96f - (paint.ascent() + paint.descent()) / 2, paint)
    return bitmap
}

private fun Bitmap.asIcon(): Icon = if (Build.VERSION.SDK_INT >= 26) Icon.createWithAdaptiveBitmap(this) else Icon.createWithBitmap(this)

internal fun Context.actionIntent(id: String, source: String): Intent {
    val intent = Intent(this, MainActivity::class.java).setAction(OPEN).putExtra("id", id)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    if (source != "external") {
        val key = "$source:$id"
        val token = actionPrefs().getString(key, null) ?: UUID.randomUUID().toString().also {
            actionPrefs().edit().putString(key, it).apply()
        }
        intent.putExtra("source", source).putExtra("proof", token)
    }
    return intent
}

class ActionBridge(private val host: MainActivity, engine: FlutterEngine) {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "lumaris/actions")
    private val prefs = host.actionPrefs()
    private val manager by lazy { requireNotNull(host.getSystemService(ShortcutManager::class.java)) }
    private var ready = false
    private var pending: Map<String, String>? = null
    private val handler = Handler(Looper.getMainLooper())
    private var pinResult: MethodChannel.Result? = null
    private var pinReceiver: BroadcastReceiver? = null
    private var newPinId: String? = null
    private val checkPin = Runnable {
        if (pinResult != null && Build.VERSION.SDK_INT >= 26) {
            val id = newPinId
            finishPin(id != null && runCatching { manager.pinnedShortcuts.any { it.id == id } }.getOrDefault(false))
        }
    }

    init {
        if (host.intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) receive(host.intent)
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "initialPayment" -> result.success(pending?.takeIf { it["id"] == "payment.qrcode" })
                    "ready" -> {
                        ready = true
                        result.success(pending?.takeUnless { it["request"] == call.arguments })
                        pending = null
                    }
                    "sync" -> {
                        ActionSlot.sync(host, call.argument<List<Map<String, String>>>("slots").orEmpty())
                        val choices = call.argument<Map<String, String>>("choices").orEmpty()
                        val menu = call.argument<Map<String, String>>("menu").orEmpty()
                        val icons = call.argument<Map<String, String>>("icons").orEmpty()
                        val titles = call.argument<Map<String, String>>("titles").orEmpty()
                        val changed = icons.filter { (id, glyph) -> prefs.getString("glyph.$id", null) != glyph }
                        val editor = prefs.edit().putString("choices", JSONObject(choices).toString())
                        changed.forEach { (id, glyph) -> editor.putString("glyph.$id", glyph) }
                        editor.apply()
                        if (Build.VERSION.SDK_INT >= 25) {
                            val entries = menu.entries.take(manager.maxShortcutCountPerActivity)
                            val current = manager.dynamicShortcuts.sortedBy { it.rank }
                            val revision = entries.joinToString(prefix = OPEN) { "${it.key}:${icons[it.key]}" }
                            if (prefs.getString("menuGlyphs", null) != revision || current.map { it.id to it.shortLabel.toString() } != entries.map { it.key to it.value }) {
                                if (manager.setDynamicShortcuts(entries.mapIndexed { index, item ->
                                    shortcut(item.key, item.value).setRank(index).build()
                                })) prefs.edit().putString("menuGlyphs", revision).apply()
                            }
                            syncPinnedIcons(
                                manager.pinnedShortcuts.associate { it.id to it.shortLabel.toString() },
                                titles, icons,
                                syncedGlyph = { prefs.getString("pinnedGlyph.$it", null) },
                                update = { changes ->
                                    manager.updateShortcuts(changes.map { item ->
                                        ShortcutInfo.Builder(host, item.pinnedId)
                                            .setShortLabel(item.title).setLongLabel(item.title)
                                            .setIcon(host.actionBitmap(item.actionId).asIcon())
                                            .build()
                                    })
                                },
                                save = { changes ->
                                    val synced = prefs.edit()
                                    changes.forEach { synced.putString("pinnedGlyph.${it.pinnedId}", it.glyph) }
                                    synced.apply()
                                }
                            )
                        }
                        result.success(true)
                    }
                    "pin" -> pin(call.argument<String>("id")!!, call.argument<String>("title")!!, result)
                    "tile" -> result.success(ActionSlot.request(host, call.argument<String>("id")!!.toInt(), call.argument<String>("title")!!))
                    "background" -> result.success(host.moveTaskToBack(true))
                    else -> result.notImplemented()
                }
            } catch (error: RuntimeException) {
                result.error("shortcuts", error.javaClass.simpleName, null)
            }
        }
    }

    private fun shortcut(id: String, title: String) = ShortcutInfo.Builder(host, id)
        .setShortLabel(title).setLongLabel(title)
        .setIcon(host.actionBitmap(id).asIcon())
        .setIntent(host.actionIntent(id, "launcher"))

    private fun pin(id: String, title: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 26 || !manager.isRequestPinShortcutSupported || pinResult != null) {
            result.success(false)
            return
        }
        val action = "${host.packageName}.PIN.${UUID.randomUUID()}"
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = finishPin(true)
        }
        ContextCompat.registerReceiver(host, receiver, IntentFilter(action), ContextCompat.RECEIVER_NOT_EXPORTED)
        pinReceiver = receiver
        pinResult = result
        val alreadyPinned = runCatching { manager.pinnedShortcuts.any { it.id == id } }.getOrDefault(true)
        newPinId = if (alreadyPinned) null else id
        try {
            val callback = PendingIntent.getBroadcast(host, 0, Intent(action).setPackage(host.packageName),
                PendingIntent.FLAG_ONE_SHOT or PendingIntent.FLAG_IMMUTABLE)
            if (manager.requestPinShortcut(shortcut(id, title).build(), callback.intentSender)) {
                handler.postDelayed(checkPin, 4000)
            } else finishPin(false)
        } catch (error: RuntimeException) {
            finishPin(false)
        }
    }

    fun pause() = handler.removeCallbacks(checkPin)

    fun resume() {
        if (pinResult != null) handler.postDelayed(checkPin, 850)
    }

    private fun finishPin(success: Boolean) {
        handler.removeCallbacks(checkPin)
        pinReceiver?.let { host.unregisterReceiver(it) }
        pinReceiver = null
        pinResult?.success(success)
        pinResult = null
        newPinId = null
    }

    fun receive(intent: Intent) {
        val operation = intent.action ?: return
        val id = when {
            operation == Intent.ACTION_VIEW && intent.dataString.orEmpty().startsWith("lumaris://action/") -> intent.dataString!!.removePrefix("lumaris://action/")
            operation.startsWith("$OPEN.") && intent.data == null -> operation.removePrefix("$OPEN.")
            operation == OPEN && intent.data == null -> intent.getStringExtra("id") ?: return
            else -> return
        }
        if (!actionId.matches(id)) return
        val source = intent.getStringExtra("source")
        val proof = intent.getStringExtra("proof")
        val trusted = source in setOf("launcher", "control") && proof != null && proof == prefs.getString("$source:$id", null)
        val request = mapOf("id" to id, "source" to if (trusted) source!! else "external", "request" to UUID.randomUUID().toString())
        host.intent = Intent(Intent.ACTION_MAIN)
        if (ready) channel.invokeMethod("open", request) else pending = request
    }

    fun close() {
        finishPin(false)
        channel.setMethodCallHandler(null)
    }
}

class ActionPicker : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val choices = JSONObject(actionPrefs().getString("choices", "{}")!!)
        val ids = choices.keys().asSequence().toList()
        if (ids.isEmpty()) {
            finish()
            return
        }
        val labels = ids.map { choices.getString(it) }.toTypedArray()
        AlertDialog.Builder(this).setTitle(applicationInfo.loadLabel(packageManager))
            .setItems(labels) { _, index ->
                val target = actionIntent(ids[index], "external")
                val bitmap = actionBitmap(ids[index])
                val response = if (Build.VERSION.SDK_INT >= 26) {
                    getSystemService(ShortcutManager::class.java)?.createShortcutResultIntent(
                        ShortcutInfo.Builder(this, "external.${ids[index]}").setShortLabel(labels[index])
                            .setIcon(bitmap.asIcon()).setIntent(target).build()
                    ) ?: Intent()
                } else Intent()
                response.putExtra(Intent.EXTRA_SHORTCUT_NAME, labels[index])
                    .putExtra(Intent.EXTRA_SHORTCUT_INTENT, target)
                    .putExtra(Intent.EXTRA_SHORTCUT_ICON, bitmap)
                setResult(RESULT_OK, response)
                finish()
            }.setOnCancelListener { finish() }.show()
    }
}
