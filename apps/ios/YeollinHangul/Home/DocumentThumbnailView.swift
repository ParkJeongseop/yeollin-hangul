import SwiftUI

/// 최근 문서의 썸네일. 문서에 저장된 미리보기 그림을 보여 주고, 없으면 문서 아이콘을 보여 준다.
struct DocumentThumbnailView: View {
    /// 목록형 줄에 쓰는 크기.
    static let listSize = CGSize(width: 40, height: 52)
    /// 아이콘형 칸에 쓰는 크기.
    static let gridSize = CGSize(width: 96, height: 124)

    let item: RecentDocument
    let resolve: (RecentDocument) -> URL?
    var size = DocumentThumbnailView.listSize
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .background(Color.white)
                    .overlay(Rectangle().stroke(Color(.separator), lineWidth: 0.5))
            } else {
                Image(systemName: "doc.text")
                    .font(.system(size: size.height * 0.5))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
        .task(id: item.id) {
            image = await DocumentThumbnailCache.shared.image(for: item, resolve: resolve)
        }
    }
}

/// 썸네일을 한 번만 읽어 두는 메모리 캐시.
@MainActor
final class DocumentThumbnailCache {
    static let shared = DocumentThumbnailCache()
    private let cache = NSCache<NSString, UIImage>()
    /// 가장 큰 표시 크기(아이콘형 96x124pt)의 3배 화면에 맞춘 픽셀 크기. 목록형도 같은 그림을 줄여 쓴다.
    private let pixelSize = CGSize(width: 288, height: 372)

    func image(for item: RecentDocument, resolve: (RecentDocument) -> URL?) async -> UIImage? {
        let key = "\(item.id)|\(item.openedAt.timeIntervalSince1970)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let url = resolve(item) else { return nil }
        let size = pixelSize
        let image = await Task.detached(priority: .utility) { () -> UIImage? in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = EmbeddedThumbnail.imageData(contentsOf: url), let full = UIImage(data: data) else { return nil }
            return await full.byPreparingThumbnail(ofSize: size) ?? full
        }.value
        if let image { cache.setObject(image, forKey: key) }
        return image
    }
}
