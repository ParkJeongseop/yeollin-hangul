import CoreText
import Foundation

/// 사용자가 앱에 넣은 글꼴 파일.
struct UserFont: Identifiable, Equatable {
    /// 보관 폴더 안의 파일 이름. 웹 번들이 `/user-fonts/<id>` 로 읽는다.
    let id: String
    /// 글꼴에 적힌 이름(없으면 파일 이름).
    let displayName: String
    let size: Int
    let modified: Date
}

/// 사용자 글꼴 보관소. 파일은 앱 컨테이너의 Application Support/Fonts 에만 두고, 시스템에 설치하지 않는다.
///
/// 편집기(WebView)는 `/user-fonts/index.json` 으로 목록을, `/user-fonts/<id>` 로 바이트를 읽는다
/// (`WebAssetSchemeHandler`). 글꼴 이름 해석과 편집기 연결은 웹 번들의 `user-fonts.ts` 가 한다.
enum UserFonts {
    static let pathPrefix = "/user-fonts/"
    static let indexName = "index.json"
    /// 이보다 큰 파일은 받지 않는다(upstream 의 호스트 글꼴 한도와 같다).
    static let maximumBytes = 64 * 1024 * 1024

    enum ImportError: Error {
        case notAFont
        case tooLarge
        case unreadable
    }

    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Fonts", isDirectory: true)
    }

    static func list() -> [UserFont] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        return urls.compactMap { url -> UserFont? in
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { return nil }
            return UserFont(
                id: url.lastPathComponent,
                displayName: displayName(of: url) ?? url.lastPathComponent,
                size: values.fileSize ?? 0,
                modified: values.contentModificationDate ?? .distantPast)
        }
        .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    /// 글꼴 파일을 보관소로 복사한다. 같은 이름의 파일이 있으면 바꿔 넣는다.
    @discardableResult
    static func add(contentsOf source: URL) throws -> String {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: source, options: .mappedIfSafe) else { throw ImportError.unreadable }
        return try add(data: data, fileName: source.lastPathComponent)
    }

    @discardableResult
    static func add(data: Data, fileName: String) throws -> String {
        guard data.count <= maximumBytes else { throw ImportError.tooLarge }
        guard hasFontSignature(data) else { throw ImportError.notAFont }
        let name = safeFileName(fileName)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: directory.appendingPathComponent(name), options: .atomic)
        } catch {
            throw ImportError.unreadable
        }
        return name
    }

    static func remove(id: String) {
        guard let url = fileURL(for: id) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// `/user-fonts/` 아래 요청에 대한 응답 본문. 없는 경로면 nil.
    static func response(forPath path: String) -> (data: Data, mimeType: String)? {
        guard path.hasPrefix(pathPrefix) else { return nil }
        let name = String(path.dropFirst(pathPrefix.count))
        if name == indexName { return (indexJSON(), "application/json") }
        guard let url = fileURL(for: name), let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return (data, "application/octet-stream")
    }

    static func indexJSON() -> Data {
        let fonts = list().map { font -> [String: Any] in
            ["id": font.id, "name": font.displayName, "size": font.size,
             "modified": Int(font.modified.timeIntervalSince1970)]
        }
        return (try? JSONSerialization.data(withJSONObject: ["fonts": fonts])) ?? Data("{\"fonts\":[]}".utf8)
    }

    /// TrueType/OpenType 단독 글꼴과 글꼴 모음(TTC)만 받는다. WOFF 등은 편집기의 조판 경로가 읽지 못한다.
    static func hasFontSignature(_ data: Data) -> Bool {
        guard data.count >= 12 else { return false }
        let signature = data.prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return [0x0001_0000, 0x4F54_544F, 0x7472_7565, 0x7474_6366].contains(signature)
    }

    /// 보관 폴더 바로 아래의 파일만 가리키게 한다(경로 구분자·상위 폴더 표기 제거).
    static func safeFileName(_ name: String) -> String {
        let cleaned = name
            .components(separatedBy: CharacterSet(charactersIn: "/\\:").union(.controlCharacters))
            .joined(separator: "_")
            .trimmingCharacters(in: .whitespaces)
        if cleaned.isEmpty || cleaned.hasPrefix(".") || cleaned == indexName { return "font-\(UUID().uuidString).ttf" }
        return cleaned
    }

    private static func fileURL(for id: String) -> URL? {
        guard !id.isEmpty, id == safeFileName(id) else { return nil }
        let url = directory.appendingPathComponent(id)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private static func displayName(of url: URL) -> String? {
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let first = descriptors.first else { return nil }
        let family = CTFontDescriptorCopyLocalizedAttribute(first, kCTFontFamilyNameAttribute, nil) as? String
        guard let family, !family.isEmpty else { return nil }
        // 모음 파일은 여러 글꼴을 담을 수 있다. 가족 이름이 여럿이면 개수를 덧붙인다.
        let families = Set(descriptors.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String })
        return families.count > 1 ? String(localized: "\(family) 외 \(families.count - 1)개") : family
    }
}
