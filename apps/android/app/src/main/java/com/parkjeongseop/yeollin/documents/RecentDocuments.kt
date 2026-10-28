package com.parkjeongseop.yeollin.documents

import android.content.Context
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject

data class RecentDocument(val uri: Uri, val name: String, val openedAt: Long)

/** 영구 접근권이 있는 문서만 최근 목록에 남긴다(다시 열 수 없는 항목을 쌓지 않는다). */
class RecentDocuments(private val context: Context) {
    private val prefs = context.getSharedPreferences("recent_documents", Context.MODE_PRIVATE)

    fun list(): List<RecentDocument> {
        val raw = prefs.getString(KEY, null) ?: return emptyList()
        return runCatching {
            val array = JSONArray(raw)
            (0 until array.length()).map { index ->
                val item = array.getJSONObject(index)
                RecentDocument(Uri.parse(item.getString("uri")), item.getString("name"), item.getLong("openedAt"))
            }
        }.getOrDefault(emptyList())
    }

    fun record(uri: Uri, name: String) {
        if (!DocumentStore.hasPersistedAccess(context, uri)) return
        val next = listOf(RecentDocument(uri, name, System.currentTimeMillis())) + list().filter { it.uri != uri }
        save(next.take(LIMIT))
    }

    fun remove(uri: Uri) {
        save(list().filter { it.uri != uri })
    }

    private fun save(items: List<RecentDocument>) {
        val array = JSONArray()
        items.forEach {
            array.put(JSONObject().put("uri", it.uri.toString()).put("name", it.name).put("openedAt", it.openedAt))
        }
        prefs.edit().putString(KEY, array.toString()).apply()
    }

    private companion object {
        const val KEY = "items.v1"
        const val LIMIT = 30
    }
}
