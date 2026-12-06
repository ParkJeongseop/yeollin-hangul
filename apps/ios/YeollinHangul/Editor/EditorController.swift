import OSLog
import SwiftUI
import WebKit

enum EditorSource {
    case file(OpenedDocument)
    case new
}

/// 문서 하나를 편집하는 WebView 와 브리지 상대편.
///
/// 문서 바이트는 `yeollin://app/__document/<token>` 으로 upstream studio 의 `?url=` 로드 경로에 넘기고,
/// 저장·공유·인쇄 요청은 웹 플러그인(`apps/web/src/plugin.ts`)에서 브리지로 받는다.
@MainActor
final class EditorController: NSObject, ObservableObject, Identifiable {
    let id = UUID()
    @Published private(set) var title: String { didSet { recordDiagnostics() } }
    @Published private(set) var dirty = false { didSet { recordDiagnostics() } }
    @Published private(set) var hasDocument = false { didSet { recordDiagnostics() } }
    @Published private(set) var isBusy = false
    @Published private(set) var pageCount = 0 { didSet { recordDiagnostics() } }
    /// 마지막 브리지 요청 결과(예: `document.save:ok`). 진단 표시와 UI 테스트가 읽는다.
    @Published private(set) var lastResult = "-" { didSet { recordDiagnostics() } }

    let webView: WKWebView
    var onRequestClose: (() -> Void)?
    var onDocumentSaved: ((URL) -> Void)?

    private var source: EditorSource
    private let schemeHandler: WebAssetSchemeHandler
    private var loaded = false
    private var closeAfterSave = false
    private let log = Logger(subsystem: "com.parkjeongseop.hwp", category: "editor")

    init(source: EditorSource) {
        self.source = source
        let webRoot = Bundle.main.url(forResource: "web", withExtension: nil)
            ?? Bundle.main.bundleURL.appendingPathComponent("web", isDirectory: true)
        let handler = WebAssetSchemeHandler(webRoot: webRoot)
        self.schemeHandler = handler

        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(handler, forURLScheme: BridgeProtocol.scheme)
        configuration.dataDetectorTypes = []
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let contentController = WKUserContentController()
        configuration.userContentController = contentController
        self.webView = WKWebView(frame: .zero, configuration: configuration)

        switch source {
        case .file(let document): title = document.fileName
        case .new: title = String(localized: "새 문서")
        }
        super.init()

        contentController.add(WeakMessageHandler(self), name: BridgeProtocol.iosHandlerName)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        #if DEBUG
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        #endif
        if UITestSupport.hidesWebAccessibility {
            // WebView 를 하나의 접근성 요소로 만들어 웹 내용(원격 접근성 트리)을 스냅샷에서 뺀다.
            webView.isAccessibilityElement = true
            webView.accessibilityLabel = String(localized: "편집기")
        }
    }

    func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        // 편집기 언어는 앱 화면 언어를 따른다(한국어면 ko, 아니면 en). upstream 은 기기 언어를 스스로 따르지 않는다.
        let language = Bundle.main.preferredLocalizations.first?.hasPrefix("ko") == true ? "ko" : "en"
        var items = [("chrome", "embed"), ("lang", language)]
        if case .file(let document) = source {
            let token = schemeHandler.register(document: document.data)
            items.append(("url", "\(BridgeProtocol.scheme)://\(BridgeProtocol.host)\(BridgeProtocol.documentPathPrefix)\(token)"))
            items.append(("filename", document.fileName))
        }
        var components = URLComponents()
        components.scheme = BridgeProtocol.scheme
        components.host = BridgeProtocol.host
        components.path = "/index.html"
        components.percentEncodedQuery = items.map { "\($0.0)=\(Self.encodeQueryValue($0.1))" }.joined(separator: "&")
        if let url = components.url {
            webView.load(URLRequest(url: url))
        }
    }

    /// 네이티브 툴바의 명령을 웹 플러그인에 전달한다.
    func run(_ command: NativeCommand) {
        send(BridgeEncoder.event("command", payload: CommandPayload(id: command.rawValue)))
    }

    func requestClose(saveFirst: Bool) {
        if saveFirst {
            closeAfterSave = true
            run(.save)
        } else {
            onRequestClose?()
        }
    }

    // MARK: - 브리지 수신

    fileprivate func handle(messageBody body: Any) {
        guard let text = body as? String, let data = text.data(using: .utf8),
              let header = try? JSONDecoder().decode(InboundHeader.self, from: data),
              header.v == BridgeProtocol.version else {
            log.error("알 수 없는 브리지 메시지를 무시합니다.")
            return
        }
        switch header.kind {
        case "notify":
            handleNotify(method: header.method, data: data)
        case "request":
            guard let id = header.id else { return }
            Task { await self.handleRequest(id: id, method: header.method, data: data) }
        default:
            break
        }
    }

    private func handleNotify(method: String, data: Data) {
        switch method {
        case "document.stateChanged":
            guard let state = try? decode(StateParams.self, data) else { return }
            dirty = state.dirty
            hasDocument = state.hasDocument
            pageCount = state.pageCount
            if !state.fileName.isEmpty { title = state.fileName }
        case "document.thumbnail":
            // 파일이 있는 문서만 보관한다. 새 문서는 저장한 뒤에 다시 온다.
            guard case .file(let document) = source,
                  let thumbnail = try? decode(ThumbnailParams.self, data),
                  thumbnail.mimeType == "image/jpeg",
                  let image = Data(base64Encoded: thumbnail.data) else { return }
            StoredThumbnails.save(image, for: document.url)
            UITestSupport.appendLog("thumbnail stored bytes=\(image.count)")
        case "app.log":
            guard let entry = try? decode(LogParams.self, data) else { return }
            log.log("web[\(entry.level, privacy: .public)] \(entry.message, privacy: .public)")
            UITestSupport.appendLog("web[\(entry.level)] \(entry.message)")
        default:
            break
        }
    }

    private func handleRequest(id: Int, method: String, data: Data) async {
        do {
            switch method {
            case "app.ready":
                _ = try decode(ReadyParams.self, data)
                respond(id, ReadyResult(appVersion: Self.appVersion))
                sendInitialEvent()
            case "document.save":
                let result = try await save(try decode(SaveParams.self, data))
                respond(id, result)
                lastResult = "\(method):ok:\(result.fileName ?? "")"
                if result.saved, closeAfterSave {
                    closeAfterSave = false
                    onRequestClose?()
                }
            case "document.share":
                let result = try await share(try decode(ShareParams.self, data))
                respond(id, result)
                lastResult = "\(method):\(result.completed ? "completed" : "dismissed")"
            case "document.print":
                let result = await printDocument(try decode(PrintParams.self, data))
                respond(id, result)
                lastResult = "\(method):\(result.completed ? "completed" : "dismissed")"
            case "media.pickImage":
                _ = try decode(PickImageParams.self, data)
                guard let picked = await ImagePicker.pick() else { throw BridgeError.cancelled }
                respond(id, PickImageResult(name: picked.name, mimeType: picked.mimeType, data: picked.data.base64EncodedString()))
                lastResult = "\(method):ok:\(picked.mimeType)"
            case "document.exportPdf":
                let result = try await exportPDF(try decode(PrintParams.self, data))
                respond(id, result)
                lastResult = "\(method):\(result.completed ? "completed" : "dismissed")"
            default:
                throw BridgeError.failed(String(localized: "지원하지 않는 요청입니다: \(method)"))
            }
        } catch let error as BridgeError {
            if method == "document.save" { closeAfterSave = false }
            lastResult = "\(method):\(error.code)"
            send(BridgeEncoder.error(id: id, error))
        } catch {
            if method == "document.save" { closeAfterSave = false }
            lastResult = "\(method):failed"
            log.error("브리지 요청 실패 \(method, privacy: .public): \(error.localizedDescription, privacy: .public)")
            send(BridgeEncoder.error(id: id, .failed(error.localizedDescription)))
        }
    }

    var diagnosticsText: String {
        "pages:\(pageCount) dirty:\(dirty ? 1 : 0) doc:\(hasDocument ? 1 : 0) last:\(lastResult)"
    }

    private func recordDiagnostics() {
        UITestSupport.recordState("\(diagnosticsText) title:\(title)")
    }

    private func sendInitialEvent() {
        switch source {
        case .file(let document):
            send(BridgeEncoder.event("document.opened", payload: OpenedPayload(
                fileName: document.fileName,
                canSaveInPlace: document.canSaveInPlace
            )))
        case .new:
            send(BridgeEncoder.event("document.new", payload: EmptyPayload()))
        }
    }

    // MARK: - 저장·공유·인쇄

    private func save(_ params: SaveParams) async throws -> SaveResult {
        guard let bytes = Data(base64Encoded: params.data) else {
            throw BridgeError.failed(String(localized: "저장할 문서 데이터가 손상되었습니다."))
        }
        isBusy = true
        defer { isBusy = false }

        if params.mode == "save", case .file(let document) = source,
           document.canSaveInPlace, document.format.rawValue == params.format {
            if params.contentLoss.count > 0 || params.dropsPassword {
                let confirmed = await Presenter.confirm(
                    title: String(localized: "원본 파일에 덮어쓸까요?"),
                    message: Self.overwriteWarning(params),
                    confirmTitle: String(localized: "덮어쓰기"),
                    destructive: true
                )
                guard confirmed else { throw BridgeError.cancelled }
            }
            try document.write(bytes)
            UITestSupport.appendLog("saved in place \(document.fileName) bytes=\(bytes.count)")
            return SaveResult(saved: true, fileName: document.fileName, canSaveInPlace: true)
        }

        if params.dropsPassword {
            let confirmed = await Presenter.confirm(
                title: String(localized: "암호 없이 저장"),
                message: String(localized: "저장한 파일에는 원본 문서의 암호가 적용되지 않습니다."),
                confirmTitle: String(localized: "계속")
            )
            guard confirmed else { throw BridgeError.cancelled }
        }
        let outgoing = try TemporaryFiles.write(bytes, named: params.fileName)
        guard let destination = await ExportPicker.export(outgoing) else { throw BridgeError.cancelled }

        UITestSupport.appendLog("saved as \(destination.lastPathComponent) bytes=\(bytes.count)")
        let reopened = try? OpenedDocument.open(destination)
        if let reopened {
            source = .file(reopened)
            onDocumentSaved?(reopened.url)
        }
        if params.contentLoss.count > 0, let notice = params.contentLoss.notice {
            await Presenter.alert(title: String(localized: "일부 내용을 보존하지 못했습니다"), message: notice)
        }
        return SaveResult(
            saved: true,
            fileName: destination.lastPathComponent,
            canSaveInPlace: reopened?.canSaveInPlace ?? false
        )
    }

    private func share(_ params: ShareParams) async throws -> CompletedResult {
        guard let bytes = Data(base64Encoded: params.data) else {
            throw BridgeError.failed(String(localized: "공유할 문서 데이터가 손상되었습니다."))
        }
        let outgoing = try TemporaryFiles.write(bytes, named: params.fileName)
        return CompletedResult(completed: await SharePresenter.share(fileURL: outgoing))
    }

    private func printDocument(_ params: PrintParams) async -> CompletedResult {
        let pdf = renderPDF(params)
        return CompletedResult(completed: await PrintService.print(pdf: pdf.data, jobName: params.jobName ?? title))
    }

    private func exportPDF(_ params: PrintParams) async throws -> CompletedResult {
        let pdf = renderPDF(params)
        let outgoing = try TemporaryFiles.write(pdf.data, named: params.fileName ?? "\(title).pdf")
        return CompletedResult(completed: await SharePresenter.share(fileURL: outgoing))
    }

    private func renderPDF(_ params: PrintParams) -> PrintService.RenderedPDF {
        isBusy = true
        defer { isBusy = false }
        let started = Date()
        let pdf = PrintService.makePDF(webView: webView, pageWidthMm: params.pageWidthMm, pageHeightMm: params.pageHeightMm)
        let elapsed = Date().timeIntervalSince(started)
        if pdf.pageCount != params.pageCount {
            log.error("PDF 쪽 수가 문서와 다릅니다: pdf=\(pdf.pageCount) document=\(params.pageCount)")
        }
        UITestSupport.appendLog(String(format: "pdf pages=%d expected=%d bytes=%d elapsed=%.1fs", pdf.pageCount, params.pageCount, pdf.data.count, elapsed))
        return pdf
    }

    // MARK: - 전송

    private func respond<R: Encodable>(_ id: Int, _ result: R) {
        send(BridgeEncoder.response(id: id, result: result))
    }

    private func send(_ json: String) {
        webView.callAsyncJavaScript(
            "if (window.__yeollinBridge) { window.__yeollinBridge.receive(message); }",
            arguments: ["message": json],
            in: nil,
            in: .page,
            completionHandler: nil
        )
    }

    private func decode<P: Decodable>(_ type: P.Type, _ data: Data) throws -> P {
        do {
            return try JSONDecoder().decode(InboundParams<P>.self, from: data).params
        } catch {
            throw BridgeError.failed(String(localized: "잘못된 브리지 요청입니다."))
        }
    }

    private static func overwriteWarning(_ params: SaveParams) -> String {
        var lines: [String] = []
        if params.dropsPassword { lines.append(String(localized: "원본 문서의 암호가 적용되지 않은 상태로 저장됩니다.")) }
        if params.contentLoss.count > 0 {
            lines.append(String(localized: "이 형식으로 저장하면 \(params.contentLoss.count)건의 내용을 보존하지 못합니다."))
            if let notice = params.contentLoss.notice { lines.append(notice) }
        }
        lines.append(String(localized: "원본을 지키려면 취소한 뒤 다른 이름으로 저장하세요."))
        return lines.joined(separator: "\n\n")
    }

    private static func encodeQueryValue(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=?#")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "\(version) (\(build))"
    }
}

// MARK: - WebKit 위임

extension EditorController: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else { return .cancel }
        switch scheme {
        case BridgeProtocol.scheme, "about", "blob", "data":
            return .allow
        case "http", "https", "mailto", "tel":
            // 문서 속 하이퍼링크는 앱 밖(사파리 등)에서 연다.
            await UIApplication.shared.open(url)
            return .cancel
        default:
            return .cancel
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        log.error("WebContent 프로세스가 종료되어 문서를 다시 엽니다.")
        loaded = false
        loadIfNeeded()
        Task { await Presenter.alert(title: String(localized: "편집기를 다시 열었습니다"), message: String(localized: "메모리가 부족해 편집기가 종료되었습니다. 저장하지 않은 변경 사항은 사라졌을 수 있습니다.")) }
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        await Presenter.alert(title: String(localized: "열린한글"), message: message)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await Presenter.confirm(title: String(localized: "열린한글"), message: message, confirmTitle: String(localized: "확인"))
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        await withCheckedContinuation { continuation in
            let alert = UIAlertController(title: String(localized: "열린한글"), message: prompt, preferredStyle: .alert)
            alert.addTextField { $0.text = defaultText }
            alert.addAction(UIAlertAction(title: String(localized: "취소"), style: .cancel) { _ in continuation.resume(returning: nil) })
            alert.addAction(UIAlertAction(title: String(localized: "확인"), style: .default) { _ in
                continuation.resume(returning: alert.textFields?.first?.text ?? "")
            })
            Presenter.present(alert)
        }
    }
}

/// WKUserContentController 가 핸들러를 강하게 잡으므로 순환 참조를 끊는다.
@MainActor
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: EditorController?

    init(_ target: EditorController) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.handle(messageBody: message.body)
    }
}
