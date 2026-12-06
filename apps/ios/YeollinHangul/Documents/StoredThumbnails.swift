import CryptoKit
import Foundation

/// 편집기가 그려 준 문서 첫 쪽 그림을 보관한다.
///
/// 미리보기 그림이 들어 있지 않은 문서는 `EmbeddedThumbnail` 로 썸네일을 얻을 수 없다. 그런 문서도 앱에서
/// 한 번 열면 웹이 첫 쪽을 그려 보내고(`document.thumbnail`), 홈의 최근 문서 목록이 여기 둔 그림을 쓴다.
/// 캐시 폴더에 두므로 시스템이 지울 수 있고, 그러면 다시 열 때 새로 만든다.
enum StoredThumbnails {
    /// 보관한 그림이 바뀌면 알린다. 홈 목록이 썸네일을 다시 읽는다.
    static let didChange = Notification.Name("StoredThumbnails.didChange")
    /// 웹이 보내는 그림은 수십 KB 다. 그보다 훨씬 큰 값은 받지 않는다.
    private static let maximumBytes = 2 * 1024 * 1024

    static func save(_ data: Data, for url: URL) {
        guard !data.isEmpty, data.count <= maximumBytes else { return }
        let target = fileURL(for: url)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
            NotificationCenter.default.post(name: didChange, object: nil)
        } catch {
            // 썸네일은 없어도 되는 정보다. 다음에 열 때 다시 시도한다.
        }
    }

    static func data(for url: URL) -> Data? {
        try? Data(contentsOf: fileURL(for: url))
    }

    private static var directory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Thumbnails", isDirectory: true)
    }

    /// 파일 경로를 해시한 이름으로 둔다. 경로에 든 글자와 길이에 상관없이 안전한 파일 이름이 된다.
    private static func fileURL(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.identityPath.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent("\(name).jpg")
    }
}

extension URL {
    /// 같은 파일인지 견줄 때 쓰는 경로. 같은 파일도 얻은 길(파일 선택, 북마크 복원)에 따라 한글 자모 표기
    /// (조합형·완성형)와 심볼릭 링크 표기가 달라지므로 하나로 맞춘다.
    var identityPath: String {
        standardizedFileURL.resolvingSymlinksInPath().path.precomposedStringWithCanonicalMapping
    }
}
