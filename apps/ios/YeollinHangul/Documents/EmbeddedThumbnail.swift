import Compression
import CoreGraphics
import Foundation

/// 문서에 저장돼 있는 미리보기 그림을 꺼낸다. 엔진을 띄우지 않으므로 썸네일 확장에서도 가볍게 쓴다.
///
/// 한글은 저장할 때 첫 쪽 그림을 함께 넣는다. HWP(OLE 복합 문서)는 `PrvImage` 스트림,
/// HWPX(ZIP)는 `Preview/PrvImage.*` 항목이다. 그림이 없는 문서는 nil 을 돌려준다.
enum EmbeddedThumbnail {
    /// 이보다 큰 그림은 썸네일로 보지 않는다(깨진 파일이 큰 메모리를 요구하지 못하게 한다).
    private static let maximumImageBytes = 16 * 1024 * 1024
    /// 이보다 작은 그림은 미리보기로 쓰지 않는다. rhwp 가 HWPX 로 저장할 때 1x1 자리표시 그림을 넣기 때문이다.
    static let minimumUsablePixels: CGFloat = 16

    static func imageData(contentsOf url: URL) -> Data? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return imageData(in: data)
    }

    static func imageData(in data: Data) -> Data? {
        let bytes = [UInt8](data.prefix(8))
        if bytes == [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1] { return CompoundFile(data)?.stream(named: "PrvImage") }
        if bytes.starts(with: [0x50, 0x4B, 0x03, 0x04]) { return ZipArchive(data)?.entry(withPrefix: "Preview/PrvImage") }
        return nil
    }

    // MARK: - OLE 복합 문서 (HWP 5)

    private struct CompoundFile {
        private static let endOfChain: UInt32 = 0xFFFF_FFFE
        private static let freeSector: UInt32 = 0xFFFF_FFFF
        private static let entrySize = 128

        private let data: Data
        private let sectorSize: Int
        private let miniSectorSize: Int
        private let miniCutoff: Int
        private var fat: [UInt32] = []
        private var miniFat: [UInt32] = []
        private var directory = Data()
        private var miniStream = Data()

        init?(_ data: Data) {
            guard data.count >= 512 else { return nil }
            self.data = data
            let sectorShift = Int(data.u16(30)), miniShift = Int(data.u16(32))
            guard (9...12).contains(sectorShift), (4...8).contains(miniShift) else { return nil }
            sectorSize = 1 << sectorShift
            miniSectorSize = 1 << miniShift
            miniCutoff = Int(data.u32(56))

            // FAT 섹터 위치 목록(DIFAT): 머리에 109개, 넘치면 DIFAT 섹터 사슬.
            var fatSectors = (0..<109).map { data.u32(76 + $0 * 4) }.filter { $0 < Self.endOfChain }
            var next = data.u32(68), guardCount = 0
            while next < Self.endOfChain, guardCount < 4096, let sector = sector(next) {
                let perSector = sectorSize / 4 - 1
                fatSectors += (0..<perSector).map { sector.u32($0 * 4) }.filter { $0 < Self.endOfChain }
                next = sector.u32(perSector * 4)
                guardCount += 1
            }
            for index in fatSectors {
                guard let sector = sector(index) else { return nil }
                fat += (0..<sectorSize / 4).map { sector.u32($0 * 4) }
            }

            guard let directory = chain(from: data.u32(48), table: fat, read: sector) else { return nil }
            self.directory = directory
            if let table = chain(from: data.u32(60), table: fat, read: sector) {
                miniFat = (0..<table.count / 4).map { table.u32($0 * 4) }
            }
            // 첫 디렉터리 항목(Root Entry)이 작은 스트림들을 담은 미니 스트림을 가리킨다.
            if directory.count >= Self.entrySize,
               let stream = chain(from: directory.u32(116), table: fat, read: sector) {
                miniStream = stream.prefix(Int(directory.u32(120)))
            }
        }

        func stream(named name: String) -> Data? {
            let target = Array(name.utf16)
            for offset in stride(from: 0, to: directory.count - Self.entrySize + 1, by: Self.entrySize) {
                let nameBytes = Int(directory.u16(offset + 64))
                guard directory[directory.startIndex + offset + 66] == 2, nameBytes == (target.count + 1) * 2 else { continue }
                let found = (0..<target.count).map { directory.u16(offset + $0 * 2) }
                guard found == target else { continue }
                let start = directory.u32(offset + 116), size = Int(directory.u32(offset + 120))
                guard size > 0, size <= maximumImageBytes else { return nil }
                let stream = size < miniCutoff
                    ? chain(from: start, table: miniFat, read: miniSector)
                    : chain(from: start, table: fat, read: sector)
                guard let stream, stream.count >= size else { return nil }
                return Data(stream.prefix(size))
            }
            return nil
        }

        private func sector(_ index: UInt32) -> Data? {
            let start = (Int(index) + 1) * sectorSize
            guard start + sectorSize <= data.count else { return nil }
            return data.subdata(in: data.startIndex + start..<data.startIndex + start + sectorSize)
        }

        private func miniSector(_ index: UInt32) -> Data? {
            let start = Int(index) * miniSectorSize
            guard start + miniSectorSize <= miniStream.count else { return nil }
            return miniStream.subdata(in: miniStream.startIndex + start..<miniStream.startIndex + start + miniSectorSize)
        }

        /// 사슬을 따라 섹터를 이어 붙인다. 고리나 범위를 벗어난 번호가 있으면 nil.
        private func chain(from start: UInt32, table: [UInt32], read: (UInt32) -> Data?) -> Data? {
            var result = Data(), index = start, steps = 0
            while index != Self.endOfChain {
                guard index < Self.endOfChain, Int(index) < table.count, steps <= table.count,
                      result.count <= maximumImageBytes * 2, let part = read(index) else { return nil }
                result.append(part)
                index = table[Int(index)]
                steps += 1
            }
            return result
        }
    }

    // MARK: - ZIP (HWPX)

    private struct ZipArchive {
        private let data: Data
        private let directoryOffset: Int
        private let entryCount: Int

        init?(_ data: Data) {
            // 끝에서부터 중앙 디렉터리 끝 기록(서명 PK\5\6)을 찾는다. 주석이 붙을 수 있어 뒤 64KB 까지 본다.
            guard data.count >= 22 else { return nil }
            let lowest = max(0, data.count - 22 - 0xFFFF)
            guard let end = stride(from: data.count - 22, through: lowest, by: -1).first(where: { data.u32($0) == 0x0605_4B50 }) else {
                return nil
            }
            self.data = data
            entryCount = Int(data.u16(end + 10))
            directoryOffset = Int(data.u32(end + 16))
        }

        func entry(withPrefix prefix: String) -> Data? {
            var offset = directoryOffset
            for _ in 0..<entryCount {
                guard offset + 46 <= data.count, data.u32(offset) == 0x0201_4B50 else { return nil }
                let method = data.u16(offset + 10)
                let compressedSize = Int(data.u32(offset + 20)), size = Int(data.u32(offset + 24))
                let nameLength = Int(data.u16(offset + 28))
                let skip = Int(data.u16(offset + 30)) + Int(data.u16(offset + 32))
                let localOffset = Int(data.u32(offset + 42))
                guard offset + 46 + nameLength <= data.count else { return nil }
                let name = String(decoding: data.slice(offset + 46, nameLength), as: UTF8.self)
                if name.hasPrefix(prefix) {
                    return read(localOffset: localOffset, method: method, compressedSize: compressedSize, size: size)
                }
                offset += 46 + nameLength + skip
            }
            return nil
        }

        private func read(localOffset: Int, method: UInt16, compressedSize: Int, size: Int) -> Data? {
            guard localOffset + 30 <= data.count, data.u32(localOffset) == 0x0403_4B50,
                  size > 0, size <= maximumImageBytes else { return nil }
            let start = localOffset + 30 + Int(data.u16(localOffset + 26)) + Int(data.u16(localOffset + 28))
            guard start + compressedSize <= data.count else { return nil }
            let body = data.slice(start, compressedSize)
            switch method {
            case 0: return body
            case 8: return inflate(body, size: size)
            default: return nil
            }
        }

        private func inflate(_ body: Data, size: Int) -> Data? {
            var output = Data(count: size)
            let written = output.withUnsafeMutableBytes { destination in
                body.withUnsafeBytes { source in
                    compression_decode_buffer(
                        destination.bindMemory(to: UInt8.self).baseAddress!, size,
                        source.bindMemory(to: UInt8.self).baseAddress!, body.count, nil, COMPRESSION_ZLIB)
                }
            }
            return written == size ? output : nil
        }
    }
}

private extension Data {
    func u16(_ offset: Int) -> UInt16 {
        guard offset >= 0, offset + 2 <= count else { return 0 }
        let base = startIndex + offset
        return UInt16(self[base]) | UInt16(self[base + 1]) << 8
    }

    func u32(_ offset: Int) -> UInt32 {
        guard offset >= 0, offset + 4 <= count else { return 0 }
        let base = startIndex + offset
        return UInt32(self[base]) | UInt32(self[base + 1]) << 8 | UInt32(self[base + 2]) << 16 | UInt32(self[base + 3]) << 24
    }

    func slice(_ offset: Int, _ length: Int) -> Data {
        subdata(in: startIndex + offset..<startIndex + offset + length)
    }
}
