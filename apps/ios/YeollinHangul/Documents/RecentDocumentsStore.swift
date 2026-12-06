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
    /// 보관한 썸네일이 바뀔 때마다 올라간다. 홈 목록이 그림을 다시 읽는 신호로 쓴다.
    @Published private(set) var thumbnailRevision = 0

    private let defaultsKey = "recentDocuments.v1"
    private let limit = 30
    private var thumbnailObserver: NSObjectProtocol?

    init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode([RecentDocument].self, from: data) {
            items = decoded
        }
        thumbnailObserver = NotificationCenter.default.addObserver(
            forName: StoredThumbnails.didChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.thumbnailRevision += 1 }
        }
    }

    /// 검색어와 정렬 방식을 적용한 목록. 검색은 이름에서 대소문자를 가리지 않고 찾는다.
    func visibleItems(matching query: String, sort: HomeSort) -> [RecentDocument] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = needle.isEmpty ? items : items.filter { $0.name.localizedCaseInsensitiveContains(needle) }
        switch sort {
        case .recent: return matched
        case .name: return matched.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    func record(_ url: URL) {
        guard let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else {
            return
        }
        let path = url.identityPath
        // 같은 파일의 예전 기록은 뺀다. 파일이 새로 쓰여 북마크가 더는 풀리지 않는 기록도 이름이 같으면 같은 파일로 본다.
        var next = items.filter { item in
            guard let resolved = resolve(item) else { return item.name != url.lastPathComponent }
            return resolved.identityPath != path
        }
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
