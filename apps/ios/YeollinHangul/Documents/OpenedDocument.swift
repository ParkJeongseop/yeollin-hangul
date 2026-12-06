import Foundation

enum DocumentError: LocalizedError {
    case unreadable(String)
    case unsupported(String)
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .unreadable(let name): return String(localized: "\(name) 파일을 읽을 수 없습니다.")
        case .unsupported(let name): return String(localized: "\(name) 은(는) HWP/HWPX/HML 문서가 아닙니다.")
        case .writeFailed(let detail): return String(localized: "파일을 저장하지 못했습니다. \(detail)")
        }
    }
}

/// 편집기에 열린 실제 파일 하나.
///
/// 파일 앱에서 연 문서는 보안 범위(security-scoped) URL 이므로 열려 있는 동안 접근권을 쥐고 있다.
/// 다른 앱이 "복사해서 열기"로 넘긴 문서는 앱 Documents 의 `받은 문서` 폴더로 옮긴 뒤 연다.
final class OpenedDocument {
    let url: URL
    let fileName: String
    let format: DocumentFormat
    let data: Data
    private(set) var canSaveInPlace: Bool
    private let accessingSecurityScope: Bool

    private init(url: URL, data: Data, accessing: Bool) {
        self.url = url
        self.data = data
        self.accessingSecurityScope = accessing
        let detected = DocumentFormat.detect(fileName: url.lastPathComponent, data: data)
        self.format = detected
        self.fileName = DocumentFormat.displayName(for: url.lastPathComponent, format: detected)
        // 확장자와 실제 형식이 다르면 원본에 덮어쓰지 않는다(다른 이름으로 저장으로 유도).
        let extensionMatches = url.pathExtension.lowercased() == detected.fileExtension
        self.canSaveInPlace = extensionMatches
            && (detected == .hwp || detected == .hwpx)
            && FileManager.default.isWritableFile(atPath: url.path)
    }

    deinit {
        if accessingSecurityScope { url.stopAccessingSecurityScopedResource() }
    }

    static func open(_ incoming: URL) throws -> OpenedDocument {
        let url = try ReceivedDocuments.adoptIfNeeded(incoming)
        let accessing = url.startAccessingSecurityScopedResource()
        do {
            let data = try coordinatedRead(url)
            let document = OpenedDocument(url: url, data: data, accessing: accessing)
            guard document.format != .unknown else {
                throw DocumentError.unsupported(url.lastPathComponent)
            }
            return document
        } catch {
            if accessing { url.stopAccessingSecurityScopedResource() }
            throw error
        }
    }

    func write(_ bytes: Data) throws {
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { target in
            do {
                try bytes.write(to: target, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let error = coordinationError ?? writeError {
            throw DocumentError.writeFailed(error.localizedDescription)
        }
    }

    private static func coordinatedRead(_ url: URL) throws -> Data {
        var coordinationError: NSError?
        var result: Result<Data, Error> = .failure(DocumentError.unreadable(url.lastPathComponent))
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { target in
            result = Result { try Data(contentsOf: target) }
        }
        if coordinationError != nil { throw DocumentError.unreadable(url.lastPathComponent) }
        return try result.get()
    }
}

/// 다른 앱이 보낸 사본(`Documents/Inbox`)은 앱이 수정할 수 없으므로 보이는 폴더로 옮긴다.
/// UIFileSharingEnabled 로 파일 앱의 "나의 iPhone > 열린한글 > 받은 문서"에서 다시 찾을 수 있다.
enum ReceivedDocuments {
    static let folderName = "받은 문서"

    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static func adoptIfNeeded(_ url: URL) throws -> URL {
        let inbox = documentsDirectory.appendingPathComponent("Inbox", isDirectory: true).standardizedFileURL.path
        guard url.standardizedFileURL.path.hasPrefix(inbox + "/") else { return url }
        let folder = documentsDirectory.appendingPathComponent(folderName, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = uniqueURL(in: folder, fileName: url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
    }

    static func uniqueURL(in folder: URL, fileName: String) -> URL {
        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var candidate = folder.appendingPathComponent(fileName)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let name = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            candidate = folder.appendingPathComponent(name)
            index += 1
        }
        return candidate
    }
}
