import Foundation
import UniformTypeIdentifiers

enum DocumentFormat: String {
    case hwp
    case hwpx
    case hml
    case unknown

    var fileExtension: String? {
        self == .unknown ? nil : rawValue
    }

    /// 확장자를 먼저 보고, 없거나 낯설면 파일 서명으로 판정한다.
    /// 카카오톡 등에서 넘어온 파일은 확장자가 빠지거나 바뀐 경우가 있다.
    static func detect(fileName: String, data: Data) -> DocumentFormat {
        switch (fileName as NSString).pathExtension.lowercased() {
        case "hwp": return .hwp
        case "hwpx": return .hwpx
        case "hml": return .hml
        default: return sniff(data)
        }
    }

    static func sniff(_ data: Data) -> DocumentFormat {
        let ole: [UInt8] = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]
        let hwp3 = Array("HWP Document File".utf8)
        let zip: [UInt8] = [0x50, 0x4B, 0x03, 0x04]
        if data.starts(with: ole) || data.starts(with: hwp3) { return .hwp }
        if data.starts(with: zip) { return .hwpx }
        let prefix = String(decoding: data.prefix(512), as: UTF8.self)
        if prefix.contains("<HWPML") { return .hml }
        return .unknown
    }

    /// 웹에 넘길 파일 이름. 확장자가 형식과 맞지 않으면 붙인다.
    static func displayName(for fileName: String, format: DocumentFormat) -> String {
        guard let ext = format.fileExtension else { return fileName }
        if (fileName as NSString).pathExtension.lowercased() == ext { return fileName }
        return "\(fileName).\(ext)"
    }
}

extension UTType {
    static let hwp = UTType(importedAs: "com.hancom.hwp", conformingTo: .data)
    static let hwpx = UTType(importedAs: "com.hancom.hwpx", conformingTo: .zip)
    static let hml = UTType(exportedAs: "com.parkjeongseop.yeollin.hml", conformingTo: .xml)
}
