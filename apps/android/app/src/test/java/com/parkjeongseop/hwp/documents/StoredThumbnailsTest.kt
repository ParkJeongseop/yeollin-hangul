package com.parkjeongseop.hwp.documents

import java.io.File
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class StoredThumbnailsTest {
    @get:Rule
    val folder = TemporaryFolder()

    private fun store() = StoredThumbnails(File(folder.root, "thumbnails"))

    @Test
    fun savesAndReadsPerDocument() {
        val store = store()
        val first = "content://provider/document/한글 문서.hwp"
        assertNull(store.read(first))
        assertEquals(0L, store.modified(first))
        assertTrue(store.save(first, byteArrayOf(1, 2, 3)))
        assertTrue(store.save("content://provider/document/other.hwp", byteArrayOf(9)))
        assertArrayEquals(byteArrayOf(1, 2, 3), store.read(first))
        assertTrue(store.modified(first) > 0)
    }

    @Test
    fun replacesExistingImage() {
        val store = store()
        store.save("doc", byteArrayOf(1))
        assertTrue(store.save("doc", byteArrayOf(2, 2)))
        assertArrayEquals(byteArrayOf(2, 2), store.read("doc"))
        assertEquals(1, File(folder.root, "thumbnails").listFiles()!!.size)
    }

    @Test
    fun rejectsEmptyAndOversized() {
        val store = store()
        assertFalse(store.save("doc", ByteArray(0)))
        assertFalse(store.save("doc", ByteArray(StoredThumbnails.MAX_BYTES + 1)))
        assertNull(store.read("doc"))
    }
}
