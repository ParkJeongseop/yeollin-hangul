package com.parkjeongseop.hwp.documents

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.zip.ZipInputStream

/**
 * 문서에 저장돼 있는 미리보기 그림을 꺼낸다. 엔진을 띄우지 않는다.
 *
 * 한글은 저장할 때 첫 쪽 그림을 함께 넣는다. HWP(OLE 복합 문서)는 `PrvImage` 스트림,
 * HWPX(ZIP)는 `Preview/PrvImage.*` 항목이다. 그림이 없는 문서는 null 을 돌려준다.
 * iOS 의 `EmbeddedThumbnail.swift` 와 같은 방식이다.
 */
object EmbeddedThumbnail {
    /** 이보다 큰 그림은 썸네일로 보지 않는다(깨진 파일이 큰 메모리를 요구하지 못하게 한다). */
    private const val MAX_IMAGE_BYTES = 16 * 1024 * 1024

    private val OLE_SIGNATURE = intArrayOf(0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1)
    private val ZIP_SIGNATURE = intArrayOf(0x50, 0x4B, 0x03, 0x04)

    fun imageBytes(document: ByteArray): ByteArray? = runCatching {
        when {
            document.startsWith(OLE_SIGNATURE) -> CompoundFile(document).stream("PrvImage")
            document.startsWith(ZIP_SIGNATURE) -> zipEntry(document, "Preview/PrvImage")
            else -> null
        }
    }.getOrNull()

    private fun ByteArray.startsWith(signature: IntArray): Boolean =
        size >= signature.size && signature.indices.all { (this[it].toInt() and 0xFF) == signature[it] }

    // HWPX (ZIP)

    private fun zipEntry(document: ByteArray, prefix: String): ByteArray? {
        ZipInputStream(ByteArrayInputStream(document)).use { zip ->
            while (true) {
                val entry = zip.nextEntry ?: return null
                if (!entry.name.startsWith(prefix)) continue
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(16 * 1024)
                while (true) {
                    val read = zip.read(buffer)
                    if (read < 0) break
                    output.write(buffer, 0, read)
                    if (output.size() > MAX_IMAGE_BYTES) return null
                }
                return output.toByteArray().takeIf { it.isNotEmpty() }
            }
        }
    }

    // HWP 5 (OLE 복합 문서)

    private class CompoundFile(private val data: ByteArray) {
        private val sectorSize: Int
        private val miniSectorSize: Int
        private val miniCutoff: Int
        private val fat: IntArray
        private val miniFat: IntArray
        private val directory: ByteArray
        private val miniStream: ByteArray

        init {
            require(data.size >= 512)
            val sectorShift = data.u16(30)
            val miniShift = data.u16(32)
            require(sectorShift in 9..12 && miniShift in 4..8)
            sectorSize = 1 shl sectorShift
            miniSectorSize = 1 shl miniShift
            miniCutoff = data.u32(56)

            // FAT 섹터 위치 목록(DIFAT): 머리에 109개, 넘치면 DIFAT 섹터 사슬.
            val fatSectors = ArrayList<Int>()
            for (index in 0 until 109) data.u32(76 + index * 4).let { if (it.isSector()) fatSectors += it }
            var next = data.u32(68)
            var guardCount = 0
            while (next.isSector() && guardCount < 4096) {
                val sector = sector(next) ?: break
                val perSector = sectorSize / 4 - 1
                for (index in 0 until perSector) sector.u32(index * 4).let { if (it.isSector()) fatSectors += it }
                next = sector.u32(perSector * 4)
                guardCount += 1
            }
            val entriesPerSector = sectorSize / 4
            fat = IntArray(fatSectors.size * entriesPerSector)
            fatSectors.forEachIndexed { position, index ->
                val sector = requireNotNull(sector(index))
                for (entry in 0 until entriesPerSector) fat[position * entriesPerSector + entry] = sector.u32(entry * 4)
            }

            directory = requireNotNull(chain(data.u32(48), fat, ::sector))
            miniFat = chain(data.u32(60), fat, ::sector)?.let { table -> IntArray(table.size / 4) { table.u32(it * 4) } }
                ?: IntArray(0)
            // 첫 디렉터리 항목(Root Entry)이 작은 스트림들을 담은 미니 스트림을 가리킨다.
            miniStream = if (directory.size >= ENTRY_SIZE) {
                chain(directory.u32(116), fat, ::sector)?.let { it.copyOf(minOf(it.size, directory.u32(120).coerceAtLeast(0))) }
                    ?: ByteArray(0)
            } else {
                ByteArray(0)
            }
        }

        fun stream(name: String): ByteArray? {
            var offset = 0
            while (offset + ENTRY_SIZE <= directory.size) {
                if (matches(offset, name)) {
                    val start = directory.u32(offset + 116)
                    val size = directory.u32(offset + 120)
                    if (size <= 0 || size > MAX_IMAGE_BYTES) return null
                    val stream = if (size < miniCutoff) chain(start, miniFat, ::miniSector) else chain(start, fat, ::sector)
                    return stream?.takeIf { it.size >= size }?.copyOf(size)
                }
                offset += ENTRY_SIZE
            }
            return null
        }

        /** 이름은 UTF-16LE, 길이 필드는 끝의 NUL 을 포함한 바이트 수다. 종류 2 가 스트림이다. */
        private fun matches(offset: Int, name: String): Boolean {
            if (directory[offset + 66].toInt() != 2 || directory.u16(offset + 64) != (name.length + 1) * 2) return false
            return name.indices.all { directory.u16(offset + it * 2) == name[it].code }
        }

        private fun sector(index: Int): ByteArray? {
            val start = (index.toLong() + 1) * sectorSize
            if (index < 0 || start + sectorSize > data.size) return null
            return data.copyOfRange(start.toInt(), start.toInt() + sectorSize)
        }

        private fun miniSector(index: Int): ByteArray? {
            val start = index.toLong() * miniSectorSize
            if (index < 0 || start + miniSectorSize > miniStream.size) return null
            return miniStream.copyOfRange(start.toInt(), start.toInt() + miniSectorSize)
        }

        /** 사슬을 따라 섹터를 이어 붙인다. 고리나 범위를 벗어난 번호가 있으면 null. */
        private fun chain(start: Int, table: IntArray, read: (Int) -> ByteArray?): ByteArray? {
            val result = ByteArrayOutputStream()
            var index = start
            var steps = 0
            while (index != END_OF_CHAIN) {
                if (!index.isSector() || index >= table.size || steps > table.size || result.size() > MAX_IMAGE_BYTES * 2) return null
                result.write(read(index) ?: return null)
                index = table[index]
                steps += 1
            }
            return result.toByteArray()
        }

        /** 섹터 번호는 부호 없는 32비트다. 0xFFFFFFFC 이상(음수)은 사슬 끝·빈 칸 같은 표시다. */
        private fun Int.isSector(): Boolean = this >= 0

        private companion object {
            const val END_OF_CHAIN = -2 // 0xFFFFFFFE
            const val ENTRY_SIZE = 128
        }
    }
}

private fun ByteArray.u16(offset: Int): Int {
    if (offset < 0 || offset + 2 > size) return 0
    return (this[offset].toInt() and 0xFF) or ((this[offset + 1].toInt() and 0xFF) shl 8)
}

private fun ByteArray.u32(offset: Int): Int {
    if (offset < 0 || offset + 4 > size) return 0
    return u16(offset) or (u16(offset + 2) shl 16)
}
