package com.parkjeongseop.hwp.home

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import com.parkjeongseop.hwp.R
import com.parkjeongseop.hwp.documents.EmbeddedThumbnail
import com.parkjeongseop.hwp.documents.RecentDocument
import com.parkjeongseop.hwp.documents.StoredThumbnails
import java.io.ByteArrayOutputStream
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * 최근 문서의 썸네일을 읽어 [ImageView] 에 넣는다.
 * 문서에 저장된 미리보기 그림을 쓰고, 없으면 편집기에서 열었을 때 보관해 둔 첫 쪽 그림을,
 * 그것도 없으면 문서 아이콘을 남긴다.
 */
class ThumbnailLoader(context: Context, private val scope: CoroutineScope) {
    private val context = context.applicationContext
    private val stored = StoredThumbnails.of(context)
    private val cache = object : LruCache<String, Bitmap>(CACHE_BYTES) {
        override fun sizeOf(key: String, value: Bitmap): Int = value.byteCount
    }
    /** 그림이 없다고 확인된 문서. 화면을 굴릴 때마다 파일을 다시 읽지 않는다. */
    private val missing = HashSet<String>()
    private val io = Dispatchers.IO.limitedParallelism(2)

    fun bind(view: ImageView, item: RecentDocument) {
        // 보관한 그림이 새로 생기거나 바뀌면 다시 읽도록 그 시각도 열쇠에 넣는다.
        val key = "${item.uri}|${item.openedAt}|${stored.modified(item.uri.toString())}"
        view.tag = key
        val cached = cache.get(key)
        if (cached != null) return show(view, cached)
        showPlaceholder(view)
        if (key in missing) return
        scope.launch {
            val bitmap = withContext(io) { runCatching { decode(item) }.getOrNull() }
            if (bitmap == null) missing += key else cache.put(key, bitmap)
            if (bitmap != null && view.tag == key) show(view, bitmap)
        }
    }

    private fun show(view: ImageView, bitmap: Bitmap) {
        // 칸(부모)에 꽉 차도록 그림 비율대로 크기를 정한다. 작은 그림도 키워서 칸마다 크기가 같아 보이게 한다.
        val box = (view.parent as View).layoutParams
        val scale = minOf(box.width.toFloat() / bitmap.width, box.height.toFloat() / bitmap.height)
        view.layoutParams = view.layoutParams.apply {
            width = (bitmap.width * scale).toInt().coerceAtLeast(1)
            height = (bitmap.height * scale).toInt().coerceAtLeast(1)
        }
        view.setImageBitmap(bitmap)
        view.setBackgroundColor(android.graphics.Color.WHITE)
        view.foreground = context.getDrawable(R.drawable.thumbnail_frame)
    }

    private fun showPlaceholder(view: ImageView) {
        view.layoutParams = view.layoutParams.apply {
            width = ViewGroup.LayoutParams.WRAP_CONTENT
            height = ViewGroup.LayoutParams.WRAP_CONTENT
        }
        view.setImageResource(R.drawable.ic_document)
        view.background = null
        view.foreground = null
    }

    private fun decode(item: RecentDocument): Bitmap? {
        // 문서에 든 그림을 먼저 쓴다. 없거나 자리표시 그림(1x1)이면 편집기가 보관해 둔 첫 쪽 그림을 쓴다.
        val embedded = runCatching { readLimited(item)?.let(EmbeddedThumbnail::imageBytes) }.getOrNull()
        return embedded?.let(::decodeUsable) ?: stored.read(item.uri.toString())?.let(::decodeUsable)
    }

    private fun decodeUsable(image: ByteArray): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(image, 0, image.size, bounds)
        if (minOf(bounds.outWidth, bounds.outHeight) < MIN_USABLE_PIXELS) return null
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= TARGET_PIXELS && bounds.outHeight / (sample * 2) >= TARGET_PIXELS) sample *= 2
        return BitmapFactory.decodeByteArray(image, 0, image.size, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    /** 너무 큰 문서는 썸네일을 위해 통째로 읽지 않는다. */
    private fun readLimited(item: RecentDocument): ByteArray? =
        context.contentResolver.openInputStream(item.uri)?.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                output.write(buffer, 0, read)
                if (output.size() > MAX_DOCUMENT_BYTES) return null
            }
            output.toByteArray()
        }

    private companion object {
        const val CACHE_BYTES = 12 * 1024 * 1024
        const val MAX_DOCUMENT_BYTES = 48 * 1024 * 1024
        /** 아이콘형 칸(96x124dp)을 고밀도 화면에서 채울 만한 짧은 변 픽셀 수. */
        const val TARGET_PIXELS = 300
        /** 이보다 작은 그림은 미리보기로 쓰지 않는다. rhwp 가 HWPX 로 저장할 때 1x1 자리표시 그림을 넣기 때문이다. */
        const val MIN_USABLE_PIXELS = 16
    }
}
