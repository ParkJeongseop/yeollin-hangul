import UIKit

@MainActor
enum SharePresenter {
    /// 공유 시트를 띄운다. 사용자가 공유를 끝냈으면 true.
    static func share(fileURL: URL) async -> Bool {
        await withCheckedContinuation { continuation in
            let controller = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
            controller.completionWithItemsHandler = { _, completed, _, _ in
                continuation.resume(returning: completed)
            }
            Presenter.present(controller)
        }
    }
}

/// "다른 이름으로 저장": 파일 앱 위치 선택기로 사본을 내보내고, 사용자가 고른 최종 위치를 돌려준다.
/// iOS 26 내보내기 화면에는 취소 버튼이 없고 시트를 쓸어내려 닫으므로, 그 경우도 취소로 끝낸다.
@MainActor
final class ExportPicker: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
    private var continuation: CheckedContinuation<URL?, Never>?
    private static var active: ExportPicker?

    static func export(_ fileURL: URL) async -> URL? {
        let picker = ExportPicker()
        active = picker
        defer { active = nil }
        return await picker.run(fileURL)
    }

    private func run(_ fileURL: URL) async -> URL? {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            let controller = UIDocumentPickerViewController(forExporting: [fileURL], asCopy: true)
            controller.delegate = self
            controller.shouldShowFileExtensions = true
            Presenter.present(controller)
            controller.presentationController?.delegate = self
            UITestSupport.appendLog("export picker presented")
        }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        UITestSupport.appendLog("export picker picked")
        continuation?.resume(returning: urls.first)
        continuation = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        UITestSupport.appendLog("export picker cancelled")
        continuation?.resume(returning: nil)
        continuation = nil
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        UITestSupport.appendLog("export picker dismissed")
        continuation?.resume(returning: nil)
        continuation = nil
    }
}
