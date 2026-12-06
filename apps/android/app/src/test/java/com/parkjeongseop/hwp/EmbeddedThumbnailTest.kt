package com.parkjeongseop.hwp

import com.parkjeongseop.hwp.documents.EmbeddedThumbnail
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

class EmbeddedThumbnailTest {
    /** upstream 샘플. submodule 을 받지 않은 환경에서는 건너뛴다. */
    private fun sample(path: String): ByteArray {
        val file = File("../../../third_party/rhwp/$path")
        assumeTrue("샘플 없음: $path", file.exists())
        return file.readBytes()
    }

    private fun ByteArray.isPngOrGif(): Boolean {
        val head = take(4).map { it.toInt() and 0xFF }
        return head == listOf(0x89, 0x50, 0x4E, 0x47) || head.take(3) == listOf(0x47, 0x49, 0x46)
    }

    @Test
    fun readsPreviewStreamFromHwp() {
        for (name in listOf("biz_plan.hwp", "BlogForm_BookReview.hwp", "kps-ai.hwp")) {
            val image = EmbeddedThumbnail.imageBytes(sample("rhwp-studio/public/samples/$name"))
            assertNotNull(name, image)
            assertTrue(name, image!!.isPngOrGif())
        }
    }

    @Test
    fun readsPreviewEntryFromHwpx() {
        val image = EmbeddedThumbnail.imageBytes(sample("rhwp-studio/public/samples/form-002.hwpx"))
        assertNotNull(image)
        assertTrue(image!!.isPngOrGif())
    }

    @Test
    fun readsDeflatedZipEntry() {
        val picture = ByteArray(4096) { (it % 7).toByte() }
        val archive = ByteArrayOutputStream().also { bytes ->
            ZipOutputStream(bytes).use { zip ->
                zip.putNextEntry(ZipEntry("mimetype"))
                zip.write("application/hwp+zip".toByteArray())
                zip.closeEntry()
                zip.putNextEntry(ZipEntry("Preview/PrvImage.png"))
                zip.write(picture)
                zip.closeEntry()
            }
        }.toByteArray()
        assertArrayEquals(picture, EmbeddedThumbnail.imageBytes(archive))
    }

    @Test
    fun returnsNullWithoutPreviewOrOnBrokenInput() {
        val archive = ByteArrayOutputStream().also { bytes ->
            ZipOutputStream(bytes).use { zip ->
                zip.putNextEntry(ZipEntry("Contents/section0.xml"))
                zip.write("<x/>".toByteArray())
                zip.closeEntry()
            }
        }.toByteArray()
        assertNull(EmbeddedThumbnail.imageBytes(archive))
        assertNull(EmbeddedThumbnail.imageBytes(ByteArray(0)))
        assertNull(EmbeddedThumbnail.imageBytes("plain text".toByteArray()))
        // OLE 서명만 있고 나머지가 잘린 파일.
        val truncated = sample("rhwp-studio/public/samples/biz_plan.hwp").copyOf(700)
        assertNull(EmbeddedThumbnail.imageBytes(truncated))
    }
}
