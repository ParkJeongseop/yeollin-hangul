import Foundation

struct RecentDocument: Identifiable, Codable, Equatable {
    var id: String { bookmark.base64EncodedString() }
    let name: String
    let bookmark: Data
    let openedAt: Date
}

/// 최근 문서 목록. 보안 범위 URL 을 다시 열 수 있도록 북마크로 저장한다.
@MainActor
final class RecentDocumentsStore: ObservableObject {
    @Published private(set) var items: [RecentDocument] = []

    private let defaultsKey = "recentDocuments.v1"
    private let limit = 30

    init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode([RecentDocument].self, from: data) {
            items = decoded
        }
    }

    func record(_ url: URL) {
        guard let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else {
            return
        }
        var next = items.filter { resolve($0)?.standardizedFileURL != url.standardizedFileURL }
        next.insert(RecentDocument(name: url.lastPathComponent, bookmark: bookmark, openedAt: Date()), at: 0)
        items = Array(next.prefix(limit))
        persist()
    }

    func remove(_ item: RecentDocument) {
        items.removeAll { $0 == item }
        persist()
    }

    func resolve(_ item: RecentDocument) -> URL? {
        var stale = false
        return try? URL(resolvingBookmarkData: item.bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}
