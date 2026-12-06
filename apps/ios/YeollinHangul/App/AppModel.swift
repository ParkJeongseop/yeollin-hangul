import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published var editor: EditorController?
    let recents = RecentDocumentsStore()

    /// 홈 화면이 창에 붙기 전에는 편집기를 띄울 수 없다(SwiftUI 가 표시 요청을 버린다).
    /// 앱이 꺼진 상태에서 파일 앱·카카오톡으로 열 때 들어온 요청은 홈이 나타난 뒤에 처리한다.
    private var isPresentable = false
    private var pendingURLs: [URL] = []

    func homeDidAppear() {
        guard !isPresentable else { return }
        isPresentable = true
        UITestSupport.resetHomePreferences()
        if let staged = UITestSupport.stagedDocument() { pendingURLs.append(staged) }
        if let next = pendingURLs.last {
            pendingURLs.removeAll()
            open(next)
        }
    }

    func open(_ url: URL) {
        guard isPresentable else {
            pendingURLs.append(url)
            return
        }
        if let editor, editor.dirty {
            Task {
                let replace = await Presenter.confirm(
                    title: String(localized: "저장하지 않은 변경 사항이 있습니다"),
                    message: String(localized: "\(editor.title)의 변경 사항을 버리고 \(url.lastPathComponent)을(를) 열까요?"),
                    confirmTitle: String(localized: "버리고 열기"),
                    destructive: true
                )
                if replace { self.openNow(url) }
            }
            return
        }
        openNow(url)
    }

    func openRecent(_ item: RecentDocument) {
        guard let url = recents.resolve(item) else {
            recents.remove(item)
            Task { await Presenter.alert(title: String(localized: "파일을 찾을 수 없습니다"), message: String(localized: "\(item.name)이(가) 옮겨졌거나 삭제되었습니다.")) }
            return
        }
        open(url)
    }

    func newDocument() {
        present(EditorController(source: .new))
    }

    private func openNow(_ url: URL) {
        do {
            let document = try OpenedDocument.open(url)
            recents.record(document.url)
            present(EditorController(source: .file(document)))
        } catch {
            Task { await Presenter.alert(title: String(localized: "문서를 열 수 없습니다"), message: error.localizedDescription) }
        }
    }

    private func present(_ controller: EditorController) {
        controller.onRequestClose = { [weak self, weak controller] in
            guard let self, self.editor === controller else { return }
            self.editor = nil
        }
        controller.onDocumentSaved = { [weak self] url in
            self?.recents.record(url)
        }
        editor = controller
    }
}
