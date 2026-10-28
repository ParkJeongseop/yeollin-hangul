package com.parkjeongseop.yeollin.documents

enum class DocumentFormat(val extension: String?, val mimeType: String) {
    HWP("hwp", "application/x-hwp"),
    HWPX("hwpx", "application/hwp+zip"),
    HML("hml", "application/xml"),
    UNKNOWN(null, "application/octet-stream");

    val isSavable: Boolean get() = this == HWP || this == HWPX

    companion object {
        private val OLE = byteArrayOf(0xD0.toByte(), 0xCF.toByte(), 0x11, 0xE0.toByte(), 0xA1.toByte(), 0xB1.toByte(), 0x1A, 0xE1.toByte())
        private val HWP3 = "HWP Document File".toByteArray(Charsets.US_ASCII)
        private val ZIP = byteArrayOf(0x50, 0x4B, 0x03, 0x04)

        fun fromExtension(value: String): DocumentFormat? =
            entries.firstOrNull { it.extension != null && it.extension.equals(value, ignoreCase = true) }

        /** 확장자를 먼저 보고, 없거나 낯설면 파일 서명으로 판정한다(메신저가 확장자를 바꾸는 경우 대비). */
        fun detect(fileName: String, bytes: ByteArray): DocumentFormat =
            fromExtension(fileName.substringAfterLast('.', "")) ?: sniff(bytes)

        fun sniff(bytes: ByteArray): DocumentFormat = when {
            bytes.startsWith(OLE) || bytes.startsWith(HWP3) -> HWP
            bytes.startsWith(ZIP) -> HWPX
            String(bytes.copyOf(minOf(bytes.size, 512)), Charsets.UTF_8).contains("<HWPML") -> HML
            else -> UNKNOWN
        }

        /** 웹에 넘길 이름. 확장자가 형식과 다르면 붙인다. */
        fun displayName(fileName: String, format: DocumentFormat): String {
            val ext = format.extension ?: return fileName
            return if (fileName.substringAfterLast('.', "").equals(ext, ignoreCase = true)) fileName else "$fileName.$ext"
        }

        private fun ByteArray.startsWith(prefix: ByteArray): Boolean =
            size >= prefix.size && prefix.indices.all { this[it] == prefix[it] }
    }
}
