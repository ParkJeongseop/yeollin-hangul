package com.parkjeongseop.hwp.fonts

import java.io.File
import java.io.IOException
import java.io.InputStream

/** 사용자가 앱에 넣은 글꼴 파일. */
data class UserFont(val id: String, val size: Long, val modified: Long)

/**
 * 사용자 글꼴 보관소. 파일은 앱 전용 저장소(`filesDir/fonts`)에만 두고, 시스템에 설치하지 않는다.
 *
 * 편집기(WebView)는 `/user-fonts/index.json` 으로 목록을, `/user-fonts/<id>` 로 바이트를 읽는다
 * (`UserFontsHandler`). 글꼴 이름 해석과 편집기 연결은 웹 번들의 `user-fonts.ts` 가 한다.
 * iOS 의 `UserFonts.swift` 와 같은 규칙이다.
 */
class UserFontStore(private val directory: File) {
    class NotAFontException : IOException("not a font file")
    class TooLargeException : IOException("font file is too large")

    fun list(): List<UserFont> =
        (directory.listFiles() ?: emptyArray())
            .filter { it.isFile && !it.name.startsWith(".") }
            .map { UserFont(it.name, it.length(), it.lastModified() / 1000) }
            .sortedBy { it.id.lowercase() }

    /** 글꼴 파일을 보관소로 복사한다. 같은 이름의 파일이 있으면 바꿔 넣는다. 보관한 파일 이름을 돌려준다. */
    @Throws(IOException::class)
    fun add(fileName: String, input: InputStream): String {
        directory.mkdirs()
        val name = safeFileName(fileName)
        val staging = File(directory, ".incoming-${System.nanoTime()}")
        try {
            var total = 0L
            staging.outputStream().use { output ->
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    total += read
                    if (total > MAX_BYTES) throw TooLargeException()
                    output.write(buffer, 0, read)
                }
            }
            val head = ByteArray(12)
            val headLength = staging.inputStream().use { it.read(head) }
            if (!hasFontSignature(head, headLength)) throw NotAFontException()
            val target = File(directory, name)
            target.delete()
            if (!staging.renameTo(target)) throw IOException("could not store $name")
            return name
        } finally {
            staging.delete()
        }
    }

    fun remove(id: String) {
        file(id)?.delete()
    }

    /** 보관소 바로 아래의 파일만 돌려준다. */
    fun file(id: String): File? {
        if (id.isEmpty() || id != safeFileName(id)) return null
        return File(directory, id).takeIf { it.isFile }
    }

    fun indexJson(): String =
        list().joinToString(prefix = "{\"fonts\":[", postfix = "]}", separator = ",") { font ->
            val name = jsonString(font.id)
            "{\"id\":$name,\"name\":$name,\"size\":${font.size},\"modified\":${font.modified}}"
        }

    companion object {
        const val INDEX_NAME = "index.json"

        /** 이보다 큰 파일은 받지 않는다(upstream 의 호스트 글꼴 한도와 같다). */
        const val MAX_BYTES = 64L * 1024 * 1024

        private val SIGNATURES = setOf(0x00010000L, 0x4F54544FL, 0x74727565L, 0x74746366L)

        /** TrueType/OpenType 단독 글꼴과 글꼴 모음(TTC)만 받는다. WOFF 등은 편집기의 조판 경로가 읽지 못한다. */
        fun hasFontSignature(head: ByteArray, length: Int = head.size): Boolean {
            if (length < 12) return false
            val signature = (0 until 4).fold(0L) { value, index -> (value shl 8) or (head[index].toLong() and 0xFF) }
            return signature in SIGNATURES
        }

        /** 보관 폴더 바로 아래의 파일만 가리키게 한다(경로 구분자·제어 문자 제거). */
        fun safeFileName(name: String): String {
            val cleaned = name.map { if (it == '/' || it == '\\' || it == ':' || it.isISOControl()) '_' else it }
                .joinToString("")
                .trim()
            return if (cleaned.isEmpty() || cleaned.startsWith(".") || cleaned == INDEX_NAME) "font-${System.nanoTime()}.ttf" else cleaned
        }

        private fun jsonString(value: String): String = buildString {
            append('"')
            for (char in value) {
                when {
                    char == '"' -> append("\\\"")
                    char == '\\' -> append("\\\\")
                    char < ' ' -> append("\\u%04x".format(char.code))
                    else -> append(char)
                }
            }
            append('"')
        }
    }
}
