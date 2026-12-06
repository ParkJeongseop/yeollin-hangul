package com.parkjeongseop.hwp.fonts

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class UserFontStoreTest {
    @get:Rule
    val folder = TemporaryFolder()

    private fun store() = UserFontStore(File(folder.root, "fonts"))

    /** 서명만 맞춘 가짜 글꼴. 보관소는 서명과 크기만 본다(이름 해석은 웹 번들이 한다). */
    private fun font(signature: ByteArray, size: Int = 64) = signature + ByteArray(size - signature.size)

    private val trueType = byteArrayOf(0x00, 0x01, 0x00, 0x00)
    private val openType = "OTTO".toByteArray()
    private val collection = "ttcf".toByteArray()

    @Test
    fun storesFontsAndListsThemInTheIndex() {
        val store = store()
        assertEquals("[]", store.list().toString())
        assertEquals("{\"fonts\":[]}", store.indexJson())

        assertEquals("b.otf", store.add("b.otf", font(openType, 100).inputStream()))
        assertEquals("가 \"글꼴\".ttc", store.add("가 \"글꼴\".ttc", font(collection, 200).inputStream()))
        store.add("A.ttf", font(trueType).inputStream())

        assertEquals(listOf("A.ttf", "b.otf", "가 \"글꼴\".ttc"), store.list().map { it.id })
        assertEquals(listOf(64L, 100L, 200L), store.list().map { it.size })
        val json = store.indexJson()
        assertTrue(json, json.startsWith("{\"fonts\":[{\"id\":\"A.ttf\",\"name\":\"A.ttf\",\"size\":64,\"modified\":"))
        assertTrue(json, json.contains("\"id\":\"가 \\\"글꼴\\\".ttc\""))
        assertEquals(200L, store.file("가 \"글꼴\".ttc")?.length())
    }

    @Test
    fun replacesAFontWithTheSameName() {
        val store = store()
        store.add("a.ttf", font(trueType, 64).inputStream())
        store.add("a.ttf", font(trueType, 128).inputStream())
        assertEquals(listOf(128L), store.list().map { it.size })
    }

    @Test
    fun rejectsFilesThatAreNotFonts() {
        val store = store()
        assertThrows(UserFontStore.NotAFontException::class.java) { store.add("note.ttf", "this is not a font".toByteArray().inputStream()) }
        assertThrows(UserFontStore.NotAFontException::class.java) { store.add("web.woff2", font("wOF2".toByteArray()).inputStream()) }
        assertThrows(UserFontStore.NotAFontException::class.java) { store.add("short.ttf", trueType.inputStream()) }
        assertTrue(store.list().isEmpty())
        // 실패한 가져오기가 임시 파일을 남기지 않는다.
        assertEquals(0, File(folder.root, "fonts").listFiles()?.size ?: 0)
    }

    @Test
    fun keepsFilesInsideTheStoreFolder() {
        val store = store()
        val stored = store.add("../../escape/evil.ttf", font(trueType).inputStream())
        assertFalse(stored.contains('/'))
        assertNotNull(store.file(stored))
        assertEquals(File(folder.root, "fonts").canonicalPath, store.file(stored)!!.canonicalFile.parent)

        assertNull(store.file("../$stored"))
        assertNull(store.file(""))
        assertNull(store.file("missing.ttf"))
        // 목록 파일 이름과 숨김 파일 이름은 그대로 쓰지 않는다.
        assertFalse(store.add("index.json", font(trueType).inputStream()) == UserFontStore.INDEX_NAME)
        assertFalse(store.add(".hidden", font(trueType).inputStream()).startsWith("."))
    }

    @Test
    fun removesFonts() {
        val store = store()
        store.add("a.ttf", font(trueType).inputStream())
        store.remove("a.ttf")
        store.remove("missing.ttf")
        assertTrue(store.list().isEmpty())
    }
}
