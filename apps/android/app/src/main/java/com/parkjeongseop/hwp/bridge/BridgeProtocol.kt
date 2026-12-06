package com.parkjeongseop.hwp.bridge

import org.json.JSONObject

/**
 * 웹 ↔ 네이티브 브리지 계약 (protocol v1).
 * 정본은 apps/web/src/bridge/protocol.ts 이고 필드 이름을 그대로 맞춘다. 설명은 docs/BRIDGE.md.
 */
object BridgeProtocol {
    const val VERSION = 1
    /** WebViewCompat.addWebMessageListener 로 주입하는 JS 객체 이름. 웹 ANDROID_OBJECT_NAME 과 같아야 한다. */
    const val JS_OBJECT_NAME = "yeollinNative"
    const val ASSET_HOST = "appassets.androidplatform.net"
    const val ORIGIN = "https://$ASSET_HOST"
    const val WEB_PATH = "/web/"
    const val DOCUMENT_PATH = "/__document/"
    const val USER_FONTS_PATH = "/user-fonts/"
}

data class InboundMessage(
    val kind: String,
    val id: Int?,
    val method: String,
    val params: JSONObject,
)

class BridgeException(val code: String, message: String) : Exception(message) {
    companion object {
        fun cancelled() = BridgeException("cancelled", "cancelled")
        fun failed(message: String) = BridgeException("failed", message)
    }
}

object BridgeCodec {
    fun parse(text: String): InboundMessage? = runCatching {
        val json = JSONObject(text)
        if (json.optInt("v") != BridgeProtocol.VERSION) return null
        InboundMessage(
            kind = json.getString("kind"),
            id = if (json.has("id")) json.getInt("id") else null,
            method = json.getString("method"),
            params = json.optJSONObject("params") ?: JSONObject(),
        )
    }.getOrNull()

    fun response(id: Int, result: JSONObject): String = envelope("response")
        .put("id", id)
        .put("ok", true)
        .put("result", result)
        .toString()

    fun error(id: Int, code: String, message: String): String = envelope("response")
        .put("id", id)
        .put("ok", false)
        .put("error", JSONObject().put("code", code).put("message", message))
        .toString()

    fun event(name: String, payload: JSONObject = JSONObject()): String = envelope("event")
        .put("event", name)
        .put("payload", payload)
        .toString()

    private fun envelope(kind: String) = JSONObject().put("v", BridgeProtocol.VERSION).put("kind", kind)
}

data class ContentLoss(val count: Int, val notice: String?) {
    companion object {
        fun from(json: JSONObject?): ContentLoss = ContentLoss(
            count = json?.optInt("count") ?: 0,
            notice = json?.optNullableString("notice"),
        )
    }
}

data class SaveRequest(
    val mode: String,
    val format: String,
    val fileName: String,
    val data: String,
    val contentLoss: ContentLoss,
    val dropsPassword: Boolean,
) {
    companion object {
        fun from(params: JSONObject) = SaveRequest(
            mode = params.getString("mode"),
            format = params.getString("format"),
            fileName = params.getString("fileName"),
            data = params.getString("data"),
            contentLoss = ContentLoss.from(params.optJSONObject("contentLoss")),
            dropsPassword = params.optBoolean("dropsPassword"),
        )
    }
}

data class ShareRequest(val format: String, val fileName: String, val data: String) {
    companion object {
        fun from(params: JSONObject) = ShareRequest(
            format = params.getString("format"),
            fileName = params.getString("fileName"),
            data = params.getString("data"),
        )
    }
}

data class PrintRequest(
    val name: String?,
    val pageCount: Int,
    val pageWidthMm: Double,
    val pageHeightMm: Double,
) {
    companion object {
        fun from(params: JSONObject) = PrintRequest(
            name = params.optNullableString("jobName") ?: params.optNullableString("fileName"),
            pageCount = params.optInt("pageCount"),
            pageWidthMm = params.optDouble("pageWidthMm", 210.0),
            pageHeightMm = params.optDouble("pageHeightMm", 297.0),
        )
    }
}

/** 네이티브 툴바가 웹에 요청하는 명령. 웹 NativeCommandId 와 같은 값. */
enum class NativeCommand(val id: String) {
    SAVE("save"),
    SAVE_AS("saveAs"),
    SAVE_AS_HWP("saveAsHwp"),
    SAVE_AS_HWPX("saveAsHwpx"),
    SHARE("share"),
    PRINT("print"),
    EXPORT_PDF("exportPdf"),
}

private fun JSONObject.optNullableString(name: String): String? =
    if (has(name) && !isNull(name)) getString(name) else null
