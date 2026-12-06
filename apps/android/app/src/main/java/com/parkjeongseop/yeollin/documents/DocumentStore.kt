package com.parkjeongseop.yeollin.documents

import com.parkjeongseop.yeollin.R
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns

class DocumentException(message: String) : Exception(message)

/** 편집기에 열린 파일. 바이트는 담지 않는다(로드할 때만 [LoadedDocument] 로 따로 넘긴다). */
data class OpenedDocument(
    val uri: Uri,
    val fileName: String,
    val format: DocumentFormat,
    val canSaveInPlace: Boolean,
)

class LoadedDocument(val document: OpenedDocument, val bytes: ByteArray)

object DocumentStore {
    private const val MAX_BYTES = 200L * 1024 * 1024

    fun load(context: Context, uri: Uri): LoadedDocument {
        val resolver = context.contentResolver
        val rawName = displayName(context, uri) ?: uri.lastPathSegment?.substringAfterLast('/') ?: context.getString(R.string.default_document_name)
        val size = runCatching {
            resolver.openAssetFileDescriptor(uri, "r")?.use { it.length }
        }.getOrNull() ?: -1L
        if (size > MAX_BYTES) throw DocumentException(context.getString(R.string.error_file_too_large))
        val bytes = resolver.openInputStream(uri)?.use { it.readBytes() }
            ?: throw DocumentException(context.getString(R.string.error_file_unreadable, rawName))
        val format = DocumentFormat.detect(rawName, bytes)
        if (format == DocumentFormat.UNKNOWN) throw DocumentException(context.getString(R.string.error_not_hwp, rawName))
        val extensionMatches = rawName.substringAfterLast('.', "").equals(format.extension, ignoreCase = true)
        val canSaveInPlace = format.isSavable && extensionMatches && canWrite(context, uri)
        return LoadedDocument(
            OpenedDocument(uri, DocumentFormat.displayName(rawName, format), format, canSaveInPlace),
            bytes,
        )
    }

    fun write(context: Context, uri: Uri, bytes: ByteArray) {
        val stream = context.contentResolver.openOutputStream(uri, "wt")
            ?: throw DocumentException(context.getString(R.string.error_save_location))
        stream.use { it.write(bytes) }
    }

    fun displayName(context: Context, uri: Uri): String? = runCatching {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0) else null
        }
    }.getOrNull() ?: uri.takeIf { it.scheme == "file" }?.lastPathSegment

    /** 열기 대화상자 등에서 받은 영구 접근권을 보관한다. 쓰기 권한이 없으면 읽기만 보관한다. */
    fun persistAccess(context: Context, uri: Uri): Boolean {
        val resolver = context.contentResolver
        val readWrite = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        return runCatching { resolver.takePersistableUriPermission(uri, readWrite) }.isSuccess ||
            runCatching { resolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION) }.isSuccess
    }

    fun hasPersistedAccess(context: Context, uri: Uri): Boolean =
        context.contentResolver.persistedUriPermissions.any { it.uri == uri && it.isReadPermission }

    /** 내용은 건드리지 않고 쓰기 가능 여부만 확인한다("rw" 는 잘라내지 않는다). */
    private fun canWrite(context: Context, uri: Uri): Boolean = runCatching {
        context.contentResolver.openFileDescriptor(uri, "rw")?.use { true } ?: false
    }.getOrDefault(false)
}
