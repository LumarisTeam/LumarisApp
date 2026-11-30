package com.example.ios_club_app

import android.util.Log
import android.webkit.CookieManager
import androidx.webkit.CookieManagerCompat
import androidx.webkit.WebViewFeature
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 教务系统 WebView Cookie 的原生读取通道。
 *
 * 与 Dart 侧 `EduCookieService` 严格对齐：
 * - channel 名：[CHANNEL_NAME]
 * - [METHOD_IS_SUPPORTED]：返回 Boolean，表示系统 WebView 是否支持
 *   `WebViewFeature.GET_COOKIE_INFO`
 * - [METHOD_GET_COOKIES]：参数 `{"url": "..."}`，返回 `List<Map>`：
 *   `{name, value, path, domain, secure, httpOnly}`
 *
 * 为什么不用 `CookieManager.getCookie(url)`：它只返回 `name=value` 拼接串，
 * 拿不到 Path，而且 `webview_flutter_android` 的 Dart 解析会在值含 `=` 时截断。
 * `CookieManagerCompat.getCookieInfo` 返回完整的 Set-Cookie 字符串（含 Path），
 * 是 Android 上唯一能严格按 Path 过滤的公开 API。
 *
 * 该类的公开方法保证不抛异常：渠道未注册或系统 WebView 不可用时安全降级。
 */
class EduCookieChannel private constructor() {

    companion object {
        private const val TAG = "EduCookieChannel"

        // ==================== Dart 契约常量（禁止改动）====================
        const val CHANNEL_NAME = "ios_club_app/edu_cookie"
        const val METHOD_IS_SUPPORTED = "isSupported"
        const val METHOD_GET_COOKIES = "getCookies"
        const val ARG_URL = "url"

        private const val ERROR_UNSUPPORTED = "UNSUPPORTED"
        private const val ERROR_BAD_ARGS = "BAD_ARGS"
        private const val ERROR_COOKIE = "COOKIE_ERROR"
        // =================================================================

        @Volatile
        private var channel: MethodChannel? = null

        fun register(flutterEngine: FlutterEngine) {
            val methodChannel = MethodChannel(
                flutterEngine.dartExecutor.binaryMessenger,
                CHANNEL_NAME
            )

            methodChannel.setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
                when (call.method) {
                    METHOD_IS_SUPPORTED -> result.success(isCookieInfoSupported())

                    METHOD_GET_COOKIES -> handleGetCookies(call, result)

                    else -> result.notImplemented()
                }
            }

            channel = methodChannel
        }

        fun release() {
            try {
                channel?.setMethodCallHandler(null)
            } catch (e: Exception) {
                Log.w(TAG, "释放 MethodChannel 失败", e)
            } finally {
                channel = null
            }
        }

        private fun isCookieInfoSupported(): Boolean {
            return try {
                WebViewFeature.isFeatureSupported(WebViewFeature.GET_COOKIE_INFO)
            } catch (e: Throwable) {
                // WebView provider 不可用/被禁用时，这里可能直接抛异常。
                Log.w(TAG, "检查 GET_COOKIE_INFO 支持失败", e)
                false
            }
        }

        private fun handleGetCookies(call: MethodCall, result: MethodChannel.Result) {
            val url = call.argument<String>(ARG_URL)
            if (url.isNullOrBlank()) {
                result.error(ERROR_BAD_ARGS, "url is required", null)
                return
            }
            if (!isCookieInfoSupported()) {
                result.error(
                    ERROR_UNSUPPORTED,
                    "WebViewFeature.GET_COOKIE_INFO is not supported",
                    null
                )
                return
            }

            try {
                val cookieInfos = CookieManagerCompat.getCookieInfo(
                    CookieManager.getInstance(),
                    url
                )
                result.success(cookieInfos.map { parseSetCookie(it) })
            } catch (e: Exception) {
                Log.w(TAG, "读取 WebView Cookie 失败", e)
                result.error(ERROR_COOKIE, e.message, null)
            }
        }

        /**
         * 解析单条 RFC6265 Set-Cookie 字符串。
         * 第一段是 `name=value`，用 `limit = 2` 避免值里的 `=` 被截断。
         */
        private fun parseSetCookie(raw: String): Map<String, Any?> {
            val parts = raw.split(';')
            val nameValue = parts.firstOrNull().orEmpty().split('=', limit = 2)
            val name = nameValue.getOrNull(0)?.trim().orEmpty()
            val value = nameValue.getOrNull(1)?.trim().orEmpty()

            var path = "/"
            var domain: String? = null
            var secure = false
            var httpOnly = false

            for (index in 1 until parts.size) {
                val attribute = parts[index].trim()
                if (attribute.isEmpty()) continue

                val keyValue = attribute.split('=', limit = 2)
                val key = keyValue[0].trim()
                val attributeValue = keyValue.getOrNull(1)?.trim()

                when {
                    key.equals("Path", ignoreCase = true) -> {
                        if (!attributeValue.isNullOrEmpty()) path = attributeValue
                    }
                    key.equals("Domain", ignoreCase = true) -> domain = attributeValue
                    key.equals("Secure", ignoreCase = true) -> secure = true
                    key.equals("HttpOnly", ignoreCase = true) -> httpOnly = true
                }
            }

            return mapOf(
                "name" to name,
                "value" to value,
                "path" to path,
                "domain" to domain,
                "secure" to secure,
                "httpOnly" to httpOnly
            )
        }
    }
}
