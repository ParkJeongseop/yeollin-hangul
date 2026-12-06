import UIKit

/// SwiftUI 화면 위에 UIKit 컨트롤러(알림, 공유, 문서 선택기, 인쇄)를 띄우는 도우미.
@MainActor
enum Presenter {
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }

    static func present(_ controller: UIViewController) {
        guard let top = topViewController() else { return }
        if let popover = controller.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.minY + 44, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        top.present(controller, animated: true)
    }

    static func alert(title: String, message: String?) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String(localized: "확인"), style: .default) { _ in continuation.resume() })
            present(alert)
        }
    }

    static func confirm(title: String, message: String?, confirmTitle: String, destructive: Bool = false) async -> Bool {
        await withCheckedContinuation { continuation in
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String(localized: "취소"), style: .cancel) { _ in continuation.resume(returning: false) })
            alert.addAction(UIAlertAction(title: confirmTitle, style: destructive ? .destructive : .default) { _ in
                continuation.resume(returning: true)
            })
            present(alert)
        }
    }
}

enum TemporaryFiles {
    /// 공유·내보내기용 임시 파일. 이름이 사용자에게 그대로 보이므로 폴더를 분리해 원래 이름을 유지한다.
    static func write(_ data: Data, named fileName: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("outgoing-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let safeName = fileName.replacingOccurrences(of: "/", with: "_")
        let url = folder.appendingPathComponent(safeName.isEmpty ? String(localized: "문서") : safeName)
        try data.write(to: url, options: .atomic)
        return url
    }
}
