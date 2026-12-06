import Foundation
import UniformTypeIdentifiers
import WebKit

/// `yeollin://app/...` 요청을 앱 번들의 웹 자원(`web/`)과 현재 문서 바이트로 응답한다.
///
/// 원격 서버가 없으므로 문서 내용이 앱 밖으로 나가지 않는다.
/// `/__document/<token>` 은 upstream studio 의 `?url=` 로드 경로가 읽는 문서 바이트다.
/// `/user-fonts/...` 는 사용자가 넣은 글꼴 목록과 파일이다(`UserFonts`).
final class WebAssetSchemeHandler: NSObject, WKURLSchemeHandler {
    private let webRoot: URL
    private var documents: [String: Data] = [:]

    init(webRoot: URL) {
        self.webRoot = webRoot.standardizedFileURL
    }

    func register(document data: Data) -> String {
        let token = UUID().uuidString
        documents[token] = data
        return token
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        let path = url.path.removingPercentEncoding ?? url.path

        if path.hasPrefix(BridgeProtocol.documentPathPrefix) {
            let token = String(path.dropFirst(BridgeProtocol.documentPathPrefix.count))
            guard let data = documents[token] else {
                respond(urlSchemeTask, url: url, status: 404, mimeType: "text/plain", data: Data())
                return
            }
            respond(urlSchemeTask, url: url, status: 200, mimeType: "application/octet-stream", data: data)
            return
        }

        if path.hasPrefix(UserFonts.pathPrefix) {
            // 사용자가 넣은 글꼴. 목록(index.json)과 파일 바이트를 웹 번들의 user-fonts.ts 가 읽는다.
            if let found = UserFonts.response(forPath: path) {
                respond(urlSchemeTask, url: url, status: 200, mimeType: found.mimeType, data: found.data)
            } else {
                respond(urlSchemeTask, url: url, status: 404, mimeType: "text/plain", data: Data())
            }
            return
        }

        guard let fileURL = resolve(path: path),
              let data = try? Data(contentsOf: fileURL) else {
            respond(urlSchemeTask, url: url, status: 404, mimeType: "text/plain", data: Data())
            return
        }
        respond(urlSchemeTask, url: url, status: 200, mimeType: Self.mimeType(for: fileURL), data: data)
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        // 모든 응답을 동기적으로 끝내므로 중단할 작업이 없다.
    }

    private func resolve(path: String) -> URL? {
        var relative = path
        while relative.hasPrefix("/") { relative.removeFirst() }
        if relative.isEmpty { relative = "index.html" }
        let candidate = webRoot.appendingPathComponent(relative).standardizedFileURL
        // 경로 탈출(../) 차단: 결과가 web 루트 안에 있어야 한다.
        guard candidate.path.hasPrefix(webRoot.path + "/") else { return nil }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            return nil
        }
        return candidate
    }

    private func respond(_ task: WKURLSchemeTask, url: URL, status: Int, mimeType: String, data: Data) {
        let headers = [
            "Content-Type": mimeType,
            "Content-Length": String(data.count),
            "Cache-Control": "no-cache",
        ]
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
            ?? URLResponse(url: url, mimeType: mimeType, expectedContentLength: data.count, textEncodingName: nil)
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    static func mimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json"
        case "wasm": return "application/wasm"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "ttf": return "font/ttf"
        case "otf": return "font/otf"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "ico": return "image/x-icon"
        default:
            return UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        }
    }
}
