package com.parkjeongseop.yeollin.editor

import android.content.res.AssetManager
import android.webkit.WebResourceResponse
import androidx.webkit.WebViewAssetLoader
import java.io.ByteArrayInputStream
import java.io.IOException

/** assets/web 의 편집기 자원을 MIME 을 정확히 붙여 응답한다(WASM 은 application/wasm 이어야 한다). */
class WebAssetHandler(private val assets: AssetManager) : WebViewAssetLoader.PathHandler {
    override fun handle(path: String): WebResourceResponse {
        val relative = path.trimStart('/').ifEmpty { "index.html" }
        if (relative.split('/').any { it == ".." }) return notFound()
        return try {
            val stream = assets.open("web/$relative")
            WebResourceResponse(mimeType(relative), encodingFor(relative), stream).apply {
                responseHeaders = mapOf("Cache-Control" to "no-cache")
            }
        } catch (_: IOException) {
            notFound()
        }
    }

    companion object {
        fun mimeType(path: String): String = when (path.substringAfterLast('.', "").lowercase()) {
            "html" -> "text/html"
            "js", "mjs" -> "text/javascript"
            "css" -> "text/css"
            "json" -> "application/json"
            "wasm" -> "application/wasm"
            "woff2" -> "font/woff2"
            "woff" -> "font/woff"
            "ttf" -> "font/ttf"
            "otf" -> "font/otf"
            "svg" -> "image/svg+xml"
            "png" -> "image/png"
            "jpg", "jpeg" -> "image/jpeg"
            "gif" -> "image/gif"
            "webp" -> "image/webp"
            "ico" -> "image/x-icon"
            else -> "application/octet-stream"
        }

        private fun encodingFor(path: String): String? =
            if (mimeType(path).startsWith("text/") || path.endsWith(".json") || path.endsWith(".svg")) "utf-8" else null
    }
}

/** `/__document/<token>`: upstream studio 의 `?url=` 로드 경로가 읽는 문서 바이트. */
class DocumentHandler(private val lookup: (String) -> ByteArray?) : WebViewAssetLoader.PathHandler {
    override fun handle(path: String): WebResourceResponse {
        val bytes = lookup(path.trimStart('/')) ?: return notFound()
        return WebResourceResponse("application/octet-stream", null, ByteArrayInputStream(bytes))
    }
}

private fun notFound() = WebResourceResponse(
    "text/plain",
    "utf-8",
    404,
    "Not Found",
    emptyMap(),
    ByteArrayInputStream(ByteArray(0)),
)
