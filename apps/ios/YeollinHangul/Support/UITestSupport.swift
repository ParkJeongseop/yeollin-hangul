import Foundation

/// UI 자동화 테스트 전용 진입점. DEBUG 빌드에서 `-YeollinUITest` 인자로 실행했을 때만 동작한다.
enum UITestSupport {
    static let launchArgument = "-YeollinUITest"
    static let documentEnvironmentKey = "YEOLLIN_UITEST_DOCUMENT_BASE64"
    static let documentNameEnvironmentKey = "YEOLLIN_UITEST_DOCUMENT_NAME"
    static let folderName = "UITest"
    /// 편집기 진단 상태를 기록할 파일 경로. 테스트가 접근성 조회 없이 상태를 읽는다.
    static let statePathEnvironmentKey = "YEOLLIN_UITEST_STATE_PATH"
    /// "1" 이면 WebView 내용을 접근성 트리에서 숨긴다(큰 편집기 DOM 스냅샷이 느려서).
    static let hideWebAccessibilityEnvironmentKey = "YEOLLIN_UITEST_HIDE_WEB_AX"

    static var isEnabled: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains(launchArgument)
        #else
        return false
        #endif
    }

    /// "1" 이면 화면 아래 진단 표시를 숨긴다(스토어 스크린샷용). 상태 파일 기록은 그대로 한다.
    static let hideDiagnosticsEnvironmentKey = "YEOLLIN_UITEST_HIDE_DIAGNOSTICS"

    static var showsDiagnostics: Bool {
        isEnabled && ProcessInfo.processInfo.environment[hideDiagnosticsEnvironmentKey] != "1"
    }

    static var hidesWebAccessibility: Bool {
        isEnabled && ProcessInfo.processInfo.environment[hideWebAccessibilityEnvironmentKey] == "1"
    }

    /// 테스트 진단용 로그(상태 파일 옆 `.log`). 웹 로그와 PDF 소요 시간을 남긴다.
    static func appendLog(_ line: String) {
        guard isEnabled, let path = ProcessInfo.processInfo.environment[statePathEnvironmentKey] else { return }
        let entry = "\(ISO8601DateFormatter().string(from: Date())) \(line)\n"
        let logPath = path + ".log"
        if let handle = FileHandle(forWritingAtPath: logPath) {
            handle.seekToEndOfFile()
            handle.write(Data(entry.utf8))
            try? handle.close()
        } else {
            try? entry.write(toFile: logPath, atomically: true, encoding: .utf8)
        }
    }

    static func recordState(_ text: String) {
        guard isEnabled, let path = ProcessInfo.processInfo.environment[statePathEnvironmentKey] else { return }
        try? text.write(toFile: path, atomically: true, encoding: .utf8)
    }

    /// 홈의 보기·정렬 설정을 기본값으로 되돌린다. 이전 실행이 남긴 설정에 따라 테스트 결과가 달라지지 않게 한다.
    static func resetHomePreferences() {
        guard isEnabled else { return }
        ["home.layout", "home.sort"].forEach(UserDefaults.standard.removeObject(forKey:))
    }

    /// 테스트가 넘긴 문서를 Documents/UITest 에 쓰고 그 URL 을 돌려준다. 호스트에서 결과 파일을 검사할 수 있다.
    static func stagedDocument() -> URL? {
        guard isEnabled else { return nil }
        let environment = ProcessInfo.processInfo.environment
        guard let encoded = environment[documentEnvironmentKey],
              let data = Data(base64Encoded: encoded) else { return nil }
        let name = environment[documentNameEnvironmentKey] ?? "uitest.hwp"
        let folder = ReceivedDocuments.documentsDirectory.appendingPathComponent(folderName, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
