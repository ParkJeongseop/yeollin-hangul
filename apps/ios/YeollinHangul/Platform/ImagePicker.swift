import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// 그림 넣기용 이미지. rhwp 가 읽는 형식(PNG, JPEG, GIF, BMP, WebP)만 넘긴다.
struct PickedImage {
    let name: String
    let mimeType: String
    let data: Data
}

/// 사진 보관함·카메라·파일 중에서 이미지 하나를 고른다. 취소하면 nil.
@MainActor
final class ImagePicker: NSObject {
    enum Source {
        case library
        case camera
        case files
    }

    private var continuation: CheckedContinuation<PickedImage?, Never>?
    private static var active: ImagePicker?

    static func pick() async -> PickedImage? {
        guard let source = await chooseSource() else { return nil }
        let picker = ImagePicker()
        active = picker
        defer { active = nil }
        return await picker.run(source)
    }

    private static func chooseSource() async -> Source? {
        await withCheckedContinuation { continuation in
            let sheet = UIAlertController(title: String(localized: "그림 넣기"), message: nil, preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: String(localized: "사진 보관함"), style: .default) { _ in continuation.resume(returning: .library) })
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                sheet.addAction(UIAlertAction(title: String(localized: "사진 찍기"), style: .default) { _ in continuation.resume(returning: .camera) })
            }
            sheet.addAction(UIAlertAction(title: String(localized: "파일에서 선택"), style: .default) { _ in continuation.resume(returning: .files) })
            sheet.addAction(UIAlertAction(title: String(localized: "취소"), style: .cancel) { _ in continuation.resume(returning: nil) })
            Presenter.present(sheet)
            UITestSupport.appendLog("image source sheet presented")
        }
    }

    private func run(_ source: Source) async -> PickedImage? {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            let controller: UIViewController
            switch source {
            case .library:
                var configuration = PHPickerConfiguration()
                configuration.filter = .images
                configuration.selectionLimit = 1
                let picker = PHPickerViewController(configuration: configuration)
                picker.delegate = self
                controller = picker
            case .camera:
                let picker = UIImagePickerController()
                picker.sourceType = .camera
                picker.delegate = self
                controller = picker
            case .files:
                let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: true)
                picker.delegate = self
                controller = picker
            }
            Presenter.present(controller)
            controller.presentationController?.delegate = self
            UITestSupport.appendLog("image picker presented \(source)")
        }
    }

    private func finish(_ image: PickedImage?) {
        UITestSupport.appendLog(image.map { "image picked \($0.mimeType) bytes=\($0.data.count)" } ?? "image pick cancelled")
        continuation?.resume(returning: image)
        continuation = nil
    }
}

extension ImagePicker: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else {
            finish(nil)
            return
        }
        let baseName = provider.suggestedName ?? String(localized: "사진")
        if let type = ImageNormalizer.supportedTypes.first(where: { provider.hasItemConformingToTypeIdentifier($0.identifier) }) {
            provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
                Task { @MainActor in
                    self.finish(data.flatMap { ImageNormalizer.normalize(data: $0, type: type, baseName: baseName) })
                }
            }
        } else {
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                Task { @MainActor in
                    self.finish((object as? UIImage).flatMap { ImageNormalizer.jpeg(from: $0, baseName: baseName) })
                }
            }
        }
    }
}

extension ImagePicker: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        let image = info[.originalImage] as? UIImage
        finish(image.flatMap { ImageNormalizer.jpeg(from: $0, baseName: String(localized: "사진")) })
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
        finish(nil)
    }
}

extension ImagePicker: UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first, let data = try? Data(contentsOf: url) else {
            finish(nil)
            return
        }
        let type = UTType(filenameExtension: url.pathExtension) ?? .image
        finish(ImageNormalizer.normalize(data: data, type: type, baseName: url.deletingPathExtension().lastPathComponent))
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        finish(nil)
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        finish(nil)
    }
}

enum ImageNormalizer {
    static let supportedTypes: [UTType] = [.png, .jpeg, .gif, .bmp, .webP]

    static func mimeType(for type: UTType) -> String? {
        switch type {
        case .png: return "image/png"
        case .jpeg: return "image/jpeg"
        case .gif: return "image/gif"
        case .bmp: return "image/bmp"
        case .webP: return "image/webp"
        default: return nil
        }
    }

    /// 지원 형식이면 그대로, 아니면(HEIC 등) JPEG 로 바꾼다.
    static func normalize(data: Data, type: UTType, baseName: String) -> PickedImage? {
        if let supported = supportedTypes.first(where: { type.conforms(to: $0) }), let mime = mimeType(for: supported) {
            let ext = supported.preferredFilenameExtension ?? "img"
            return PickedImage(name: "\(baseName).\(ext)", mimeType: mime, data: data)
        }
        return UIImage(data: data).flatMap { jpeg(from: $0, baseName: baseName) }
    }

    /// 카메라·HEIC 사진은 EXIF 방향을 반영해 똑바로 다시 그린 뒤 JPEG 로 만든다(rhwp 는 EXIF 방향을 쓰지 않는다).
    static func jpeg(from image: UIImage, baseName: String) -> PickedImage? {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let upright = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
        guard let data = upright.jpegData(compressionQuality: 0.9) else { return nil }
        return PickedImage(name: "\(baseName).jpg", mimeType: "image/jpeg", data: data)
    }
}
