package com.parkjeongseop.hwp.documents

import android.content.Context
import java.io.File
import java.security.MessageDigest

/**
 * 편집기가 그려 준 문서 첫 쪽 그림을 보관한다.
 *
 * 미리보기 그림이 들어 있지 않은 문서는 [EmbeddedThumbnail] 로 썸네일을 얻을 수 없다. 그런 문서도 앱에서
 * 한 번 열면 웹이 첫 쪽을 그려 보내고(`document.thumbnail`), 홈의 최근 문서 목록이 여기 둔 그림을 쓴다.
 * 캐시 폴더에 두므로 시스템이 지울 수 있고, 그러면 다시 열 때 새로 만든다.
 */
class StoredThumbnails(private val directory: File) {
    /** [key] 는 문서를 가리키는 문자열(문서 URI)이다. */
    fun save(key: String, image: ByteArray): Boolean {
        if (image.isEmpty() || image.size > MAX_BYTES) return false
        return runCatching {
            directory.mkdirs()
            val incoming = File(directory, ".incoming-${System.nanoTime()}")
            incoming.writeBytes(image)
            val target = file(key)
            if (!incoming.renameTo(target)) {
                incoming.delete()
                return false
            }
            true
        }.getOrDefault(false)
    }

    fun read(key: String): ByteArray? = file(key).takeIf { it.isFile }?.let { runCatching { it.readBytes() }.getOrNull() }

    /** 보관한 그림이 바뀐 시각. 없으면 0. 목록이 그림을 다시 읽을지 정할 때 쓴다. */
    fun modified(key: String): Long = file(key).lastModified()

    /** 문서 URI 를 해시한 이름으로 둔다. URI 에 든 글자와 길이에 상관없이 안전한 파일 이름이 된다. */
    private fun file(key: String): File {
        val digest = MessageDigest.getInstance("SHA-256").digest(key.toByteArray(Charsets.UTF_8))
        return File(directory, digest.joinToString("") { "%02x".format(it) } + ".jpg")
    }

    companion object {
        /** 웹이 보내는 그림은 수십 KB 다. 그보다 훨씬 큰 값은 받지 않는다. */
        const val MAX_BYTES = 2 * 1024 * 1024

        fun of(context: Context) = StoredThumbnails(File(context.cacheDir, "thumbnails"))
    }
}
