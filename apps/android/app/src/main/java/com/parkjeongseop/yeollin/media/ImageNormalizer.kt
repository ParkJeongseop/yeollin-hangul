package com.parkjeongseop.yeollin.media

import com.parkjeongseop.yeollin.R
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import com.parkjeongseop.yeollin.documents.DocumentStore
import java.io.ByteArrayOutputStream

/** 그림 넣기용 이미지. rhwp 가 읽는 형식(PNG, JPEG, GIF, BMP, WebP)만 웹에 넘긴다. */
class PickedImage(val name: String, val mimeType: String, val bytes: ByteArray)

object ImageNormalizer {
    private val SUPPORTED = mapOf(
        "image/png" to "png",
        "image/jpeg" to "jpg",
        "image/gif" to "gif",
        "image/bmp" to "bmp",
        "image/webp" to "webp",
    )

    /**
     * 지원 형식은 그대로 넘기고, HEIC 등은 JPEG 로 바꾼다.
     * 카메라 사진은 EXIF 방향을 반영해 다시 인코딩한다(rhwp 는 EXIF 방향을 쓰지 않는다).
     */
    fun load(context: Context, uri: Uri, fromCamera: Boolean): PickedImage {
        val resolver = context.contentResolver
        val mime = resolver.getType(uri)?.lowercase()
        val baseName = (DocumentStore.displayName(context, uri) ?: context.getString(R.string.default_photo_name)).substringBeforeLast('.').ifBlank { context.getString(R.string.default_photo_name) }
        val ext = SUPPORTED[mime]
        if (!fromCamera && mime != null && ext != null) {
            val bytes = resolver.openInputStream(uri)?.use { it.readBytes() }
                ?: throw IllegalStateException(context.getString(R.string.error_image_unreadable))
            return PickedImage("$baseName.$ext", mime, bytes)
        }
        val bitmap = decodeUpright(context, uri)
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out)
        return PickedImage("$baseName.jpg", "image/jpeg", out.toByteArray())
    }

    private fun decodeUpright(context: Context, uri: Uri): Bitmap =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            // ImageDecoder 는 EXIF 방향을 적용해 똑바로 디코딩한다.
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri)) { decoder, _, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }
        } else {
            context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it) }
                ?: throw IllegalStateException(context.getString(R.string.error_image_unreadable))
        }
}
