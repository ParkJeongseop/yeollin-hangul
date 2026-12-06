package com.parkjeongseop.hwp.editor

import android.content.res.AssetManager
import android.webkit.WebResourceResponse
import androidx.webkit.WebViewAssetLoader
import com.parkjeongseop.hwp.fonts.UserFontStore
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

/** `/user-fonts/...`: 사용자가 넣은 글꼴 목록(index.json)과 파일. 웹 번들의 user-fonts.ts 가 읽는다. */
class UserFontsHandler(private val store: UserFontStore) : WebViewAssetLoader.PathHandler {
    override fun handle(path: String): WebResourceResponse {
        val name = path.trimStart('/')
        if (name == UserFontStore.INDEX_NAME) {
            return WebResourceResponse("application/json", "utf-8", ByteArrayInputStream(store.indexJson().toByteArray()))
        }
        val file = store.file(name) ?: return notFound()
        return try {
            WebResourceResponse("application/octet-stream", null, file.inputStream())
        } catch (_: IOException) {
            notFound()
        }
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
