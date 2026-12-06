import QuickLookThumbnailing
import UIKit

/// 파일 앱 목록에 문서 첫 쪽 그림을 보여 준다. 문서에 저장된 미리보기 그림만 쓰고 엔진은 띄우지 않는다.
final class ThumbnailProvider: QLThumbnailProvider {
    override func provideThumbnail(for request: QLFileThumbnailRequest, _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        guard let data = EmbeddedThumbnail.imageData(contentsOf: request.fileURL),
              let image = UIImage(data: data),
              min(image.size.width, image.size.height) * image.scale >= EmbeddedThumbnail.minimumUsablePixels else {
            // 그림이 없는 문서는 시스템 기본 아이콘으로 둔다.
            handler(nil, nil)
            return
        }
        let scale = min(request.maximumSize.width / image.size.width, request.maximumSize.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        handler(QLThumbnailReply(contextSize: size) {
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
            return true
        }, nil)
    }
}
