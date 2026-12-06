import XCTest

/// 스토어 등록용 스크린샷을 찍는다. 평소 테스트 실행에서는 건너뛴다.
/// `TEST_RUNNER_YEOLLIN_STORE_SHOTS_DIR=<폴더>` 를 주고 실행하면 그 폴더에 PNG 를 저장한다(docs/RELEASE.md).
final class StoreScreenshotTests: XCTestCase {
    private var app: XCUIApplication!
    private var statePath = ""

    private static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // YeollinHangulUITests
        .deletingLastPathComponent() // ios
        .deletingLastPathComponent() // apps
        .deletingLastPathComponent() // repo root
    private static let samples = repoRoot.appendingPathComponent("third_party/rhwp/samples")
    private static let stateDirectory = repoRoot.appendingPathComponent("apps/ios/build/uitest-state", isDirectory: true)

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        QuiescenceBypass.install()
    }

    override func tearDown() {
        app?.terminate()
        super.tearDown()
    }

    func testStoreScreenshots() throws {
        guard let output = ProcessInfo.processInfo.environment["YEOLLIN_STORE_SHOTS_DIR"], !output.isEmpty else {
            throw XCTSkip("YEOLLIN_STORE_SHOTS_DIR 가 없어 스토어 스크린샷을 건너뜁니다.")
        }
        let directory = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        // 표가 있는 문서를 먼저 열어 최근 문서 목록에 두 개가 보이게 한다.
        try launch(document: "표-텍스트.hwpx", as: "회의록.hwpx")
        waitForState("doc:1", timeout: 150)
        sleep(4)
        try save("03-table-document", to: directory)
        app.buttons["editor.close"].tap()
        XCTAssertTrue(app.buttons["home.new"].waitForExistence(timeout: 30))
        app.terminate()

        try launch(document: "biz_plan.hwp", as: "사업계획서.hwp")
        waitForState("pages:6", timeout: 150)
        sleep(4)
        try save("01-document", to: directory)

        // 오른쪽 위 더보기 메뉴: 다른 형식으로 저장, 공유, PDF 로 내보내기, 인쇄.
        app.buttons["editor.more"].tap()
        sleep(2)
        try save("02-more-menu", to: directory)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).tap()
        sleep(1)

        app.buttons["editor.close"].tap()
        XCTAssertTrue(app.buttons["home.new"].waitForExistence(timeout: 30))
        sleep(1)
        try save("04-home", to: directory)
    }

    private func launch(document sample: String, as stagedName: String) throws {
        app = XCUIApplication()
        // 화면 문구로 버튼을 찾으므로 기기 언어와 상관없이 한국어로 띄운다.
        app.launchArguments += ["-YeollinUITest", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        try FileManager.default.createDirectory(at: Self.stateDirectory, withIntermediateDirectories: true)
        statePath = Self.stateDirectory.appendingPathComponent("StoreScreenshots.txt").path
        try? FileManager.default.removeItem(atPath: statePath)
        app.launchEnvironment["YEOLLIN_UITEST_STATE_PATH"] = statePath
        app.launchEnvironment["YEOLLIN_UITEST_HIDE_WEB_AX"] = "1"
        app.launchEnvironment["YEOLLIN_UITEST_HIDE_DIAGNOSTICS"] = "1"
        let data = try Data(contentsOf: Self.samples.appendingPathComponent(sample))
        app.launchEnvironment["YEOLLIN_UITEST_DOCUMENT_BASE64"] = data.base64EncodedString()
        app.launchEnvironment["YEOLLIN_UITEST_DOCUMENT_NAME"] = stagedName
        app.launch()
    }

    private func waitForState(_ text: String, timeout: TimeInterval) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let state = try? String(contentsOfFile: statePath, encoding: .utf8), state.contains(text) { return }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTFail("'\(text)' 상태를 기다렸지만 나타나지 않았습니다.")
    }

    private func save(_ name: String, to directory: URL) throws {
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
    }
}
