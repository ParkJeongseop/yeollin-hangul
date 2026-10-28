package com.parkjeongseop.yeollin

import com.parkjeongseop.yeollin.documents.DocumentFormat
import org.junit.Assert.assertEquals
import org.junit.Test

class DocumentFormatTest {
    private val ole = byteArrayOf(0xD0.toByte(), 0xCF.toByte(), 0x11, 0xE0.toByte(), 0xA1.toByte(), 0xB1.toByte(), 0x1A, 0xE1.toByte(), 0, 0)
    private val zip = byteArrayOf(0x50, 0x4B, 0x03, 0x04, 0, 0)

    @Test
    fun extensionWinsWhenKnown() {
        assertEquals(DocumentFormat.HWP, DocumentFormat.detect("보고서.HWP", zip))
        assertEquals(DocumentFormat.HWPX, DocumentFormat.detect("보고서.hwpx", ole))
    }

    @Test
    fun signatureDecidesWhenMessengerDropsExtension() {
        assertEquals(DocumentFormat.HWP, DocumentFormat.detect("카톡파일", ole))
        assertEquals(DocumentFormat.HWPX, DocumentFormat.detect("download.bin", zip))
        assertEquals(DocumentFormat.HML, DocumentFormat.detect("x", "<?xml version=\"1.0\"?><HWPML>".toByteArray()))
        assertEquals(DocumentFormat.UNKNOWN, DocumentFormat.detect("photo.jpg", byteArrayOf(0xFF.toByte(), 0xD8.toByte())))
    }

    @Test
    fun displayNameAddsMissingExtension() {
        assertEquals("카톡파일.hwp", DocumentFormat.displayName("카톡파일", DocumentFormat.HWP))
        assertEquals("a.hwpx", DocumentFormat.displayName("a.hwpx", DocumentFormat.HWPX))
    }
}
