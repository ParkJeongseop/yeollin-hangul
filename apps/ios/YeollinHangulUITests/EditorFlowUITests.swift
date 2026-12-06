import XCTest

/// 시뮬레이터에서 실제 탭·입력으로 열린한글의 네이티브 연결 기능을 확인한다.
/// 샘플 문서는 upstream submodule(third_party/rhwp/samples)에서 읽어 실행 인자로 앱에 넘긴다.
final class EditorFlowUITests: XCTestCase {
    private var app: XCUIApplication!
    private var statePath = ""

    private static let samples = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // YeollinHangulUITests
        .deletingLastPathComponent() // ios
        .deletingLastPathComponent() // apps
        .deletingLastPathComponent() // repo root
        .appendingPathComponent("third_party/rhwp/samples")

    private static let hwpSample = "biz_plan.hwp"
    private static let hwpName = "사업계획서.hwp"
    private static let hwpxSample = "표-텍스트.hwpx"
    private static let firstLaunchTimeout: TimeInterval = 150

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        QuiescenceBypass.install()
    }

    override func tearDown() {
        app?.terminate()
        super.tearDown()
    }

    // MARK: - 문서 열기와 저장

    func test01_OpenHwpRendersAllPagesAndSavesInPlace() throws {
        try launch(document: Self.hwpSample, as: Self.hwpName)
        waitForDiagnostics("pages:6", timeout: Self.firstLaunchTimeout)
        waitForDiagnostics("title:\(Self.hwpName)")
        snapshot("01-opened-hwp")

        app.buttons["editor.save"].tap()
        acceptOverwriteIfAsked()
        waitForDiagnostics("last:document.save:ok:\(Self.hwpName)")
        waitForLog("saved in place \(Self.hwpName)")
        snapshot("01-saved-in-place")
    }

    func test02_OpenHwpxRendersAndSavesInPlace() throws {
        try launch(document: Self.hwpxSample)
        waitForDiagnostics("doc:1", timeout: Self.firstLaunchTimeout)
        XCTAssertFalse(currentState().contains("pages:0"), currentState())
        snapshot("02-opened-hwpx")

        app.buttons["editor.save"].tap()
        acceptOverwriteIfAsked()
        waitForDiagnostics("last:document.save:ok:\(Self.hwpxSample)")
    }

    // MARK: - 편집과 닫기

    func test03_TypingMarksDirtyAndCloseOffersSave() throws {
        // 입력하려면 WebView 안의 입력 요소가 키보드 초점을 받아야 하므로 웹 접근성 트리를 숨기지 않는다.
        try launch(document: Self.hwpSample, as: Self.hwpName, hideWebAccessibility: false)
        waitForDiagnostics("pages:6", timeout: Self.firstLaunchTimeout)

        let webView = app.webViews.firstMatch
        webView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).tap()
        sleep(1)
        app.typeText("Yeollin 열린한글 ")
        waitForDiagnostics("dirty:1")
        snapshot("03-typed")

        app.buttons["editor.close"].tap()
        let saveAndClose = app.buttons["저장하고 닫기"]
        XCTAssertTrue(saveAndClose.waitForExistence(timeout: 10), "변경 사항이 있으면 닫기 전에 저장을 물어야 한다")
        snapshot("03-close-confirmation")
        saveAndClose.tap()
        acceptOverwriteIfAsked()

        XCTAssertTrue(app.buttons["home.new"].waitForExistence(timeout: 30), "저장 뒤 홈으로 돌아가야 한다")
        XCTAssertTrue(app.staticTexts[Self.hwpName].waitForExistence(timeout: 10), "최근 문서에 남아야 한다")
        snapshot("03-home-with-recent")
    }

    // MARK: - 홈 화면

    func test10_HomeSwitchesLayoutSortsSearchesAndShowsFonts() throws {
        try launch(document: Self.hwpSample, as: Self.hwpName)
        waitForDiagnostics("pages:6", timeout: Self.firstLaunchTimeout)
        // 편집기가 첫 쪽 그림을 보내면 홈이 미리보기 그림이 없는 문서의 썸네일로 쓴다.
        waitForLog("thumbnail stored", timeout: 60)
        app.buttons["editor.close"].tap()
        XCTAssertTrue(app.buttons["home.new"].waitForExistence(timeout: 30), "닫으면 홈으로 돌아가야 한다")
        // 아이콘형에서는 이름이 단추의 이름표에 합쳐지므로 요소 종류를 가리지 않고 이름표로 찾는다.
        let recent = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", Self.hwpName)).firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 10), "최근 문서에 남아야 한다")

        // 보기 방식: 두 번 바꾸면 처음으로 돌아오고, 그 사이에도 문서가 보여야 한다.
        let firstLayout = tapHomeMenu(anyOf: ["아이콘으로 보기", "목록으로 보기"])
        XCTAssertTrue(recent.waitForExistence(timeout: 10), "보기 방식을 바꿔도 문서가 보여야 한다")
        snapshot("10-home-layout-switched")
        let secondLayout = tapHomeMenu(anyOf: ["아이콘으로 보기", "목록으로 보기"])
        XCTAssertNotEqual(firstLayout, secondLayout, "메뉴는 지금 보기의 반대쪽을 권해야 한다")
        XCTAssertTrue(recent.waitForExistence(timeout: 10))

        // 정렬
        let firstSort = tapHomeMenu(anyOf: ["이름순으로 정렬", "최근 연 순서로 정렬"])
        // 이름순에서는 문서가 목록 아래로 밀려 화면 밖일 수 있다. 최근 순서로 돌아온 뒤에 확인한다.
        let secondSort = tapHomeMenu(anyOf: ["이름순으로 정렬", "최근 연 순서로 정렬"])
        XCTAssertNotEqual(firstSort, secondSort)
        XCTAssertTrue(recent.waitForExistence(timeout: 10), "정렬을 되돌리면 방금 연 문서가 맨 위에 보여야 한다")

        // 검색
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "검색 칸이 있어야 한다")
        search.tap()
        search.typeText("zzz-no-such-name")
        XCTAssertTrue(app.descendants(matching: .any)["home.noResults"].waitForExistence(timeout: 10),
                      "맞는 문서가 없으면 그렇게 알려야 한다")
        XCTAssertFalse(recent.exists, "검색어에 맞지 않는 문서는 숨겨야 한다")
        snapshot("10-home-search-empty")
        // 검색 닫기 단추는 시스템이 만든다. 문구로 찾고, 없으면 검색 칸과 같은 높이의 화면 오른쪽 끝을 누른다.
        if let close = ["닫기", "취소"].map({ app.buttons[$0].firstMatch }).first(where: { $0.exists }) {
            close.tap()
        } else {
            let window = app.windows.firstMatch.frame
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: window.maxX - 32, dy: search.frame.midY)).tap()
        }
        XCTAssertTrue(recent.waitForExistence(timeout: 10), "검색을 끝내면 문서가 다시 보여야 한다")

        // 글꼴 관리
        tapHomeMenu(anyOf: ["글꼴 관리"])
        XCTAssertTrue(app.buttons["fonts.add"].waitForExistence(timeout: 10), "글꼴 관리 화면이 떠야 한다")
        snapshot("10-fonts")
        app.buttons["닫기"].firstMatch.tap()
        XCTAssertTrue(app.buttons["home.new"].waitForExistence(timeout: 10))
    }

    // MARK: - 인쇄·PDF·공유

    func test04_PrintShowsSystemPrintSheetWithDocumentPages() throws {
        try launch(document: Self.hwpSample, as: Self.hwpName)
        waitForDiagnostics("pages:6", timeout: Self.firstLaunchTimeout)

        openMoreMenu(["인쇄"])
        let options = app.staticTexts["옵션"]
        XCTAssertTrue(options.waitForExistence(timeout: 120), "시스템 인쇄 화면이 떠야 한다")
        sleep(2)
        snapshot("04-print-sheet")
        // PDF 를 문서 쪽 크기로 만들어 넘기므로 6쪽 문서는 6쪽으로 인쇄되어야 한다(포매터 여백으로 12쪽이 되던 문제).
        XCTAssertTrue(app.staticTexts["1~6페이지"].exists, "인쇄 범위가 문서 쪽 수와 같아야 한다")
        closeSheet()
        waitForDiagnostics("last:document.print:dismissed")
    }

    func test05_ExportPdfOpensShareSheet() throws {
        try launch(document: Self.hwpSample, as: Self.hwpName)
        waitForDiagnostics("pages:6", timeout: Self.firstLaunchTimeout)

        openMoreMenu(["PDF로 내보내기"])
        XCTAssertTrue(waitForShareSheet(timeout: 120), "PDF 공유 시트가 떠야 한다")
        sleep(2)
        snapshot("05-pdf-share-sheet")
        closeSheet()
        waitForDiagnostics("last:document.exportPdf:dismissed")
        XCTAssertTrue(currentLog().contains("pdf pages=6 expected=6"), "PDF 는 문서와 같은 6쪽이어야 한다: \(currentLog())")
    }

    func test06_ShareOpensShareSheet() throws {
        try launch(document: Self.hwpSample, as: Self.hwpName)
        waitForDiagnostics("pages:6", timeout: Self.firstLaunchTimeout)

        openMoreMenu(["공유"])
        XCTAssertTrue(waitForShareSheet(timeout: 60), "문서 공유 시트가 떠야 한다")
        sleep(2)
        snapshot("06-share-sheet")
        closeSheet()
        waitForDiagnostics("last:document.share:dismissed")
    }

    // MARK: - 다른 이름으로 저장과 새 문서

    func test07_SaveAsHwpxThroughDocumentPicker() throws {
        // 저장 위치에 같은 이름이 있으면 "기존 항목 대치"가 뜨므로 실행마다 이름을 바꾼다.
        let base = "사업계획서-\(Int(Date().timeIntervalSince1970) % 100000)"
        try launch(document: Self.hwpSample, as: "\(base).hwp")
        waitForDiagnostics("pages:6", timeout: Self.firstLaunchTimeout)

        openMoreMenu(["다른 이름으로 저장", "HWPX로 저장"])
        waitForLog("export picker presented")
        sleep(3)
        snapshot("07-document-picker")
        tapPickerSaveButton()
        waitForDiagnostics("last:document.save:ok:\(base).hwpx")
        waitForDiagnostics("title:\(base).hwpx")
        snapshot("07-saved-as-hwpx")
    }

    func test08_NewDocumentCreatesBlankPageAndSavesThroughPicker() throws {
        try launch(document: nil)
        let newButton = app.buttons["home.new"]
        XCTAssertTrue(newButton.waitForExistence(timeout: 30))
        snapshot("08-home")
        newButton.tap()
        waitForDiagnostics("pages:1", timeout: Self.firstLaunchTimeout)
        waitForDiagnostics("doc:1")
        snapshot("08-new-document")

        app.buttons["editor.save"].tap()
        // 위치 선택기는 다른 프로세스의 화면이라 접근성 조회가 불안정하다. 앱이 남긴 로그로 표시 여부를 확인한다.
        waitForLog("export picker presented")
        sleep(3)
        snapshot("08-save-location-picker")
        tapPickerSaveButton()
        waitForDiagnostics("last:document.save:ok:새 문서", timeout: 60)
        snapshot("08-new-document-saved")

        waitForLog("saved as 새 문서")

        // 저장한 위치가 이후 제자리 저장의 대상이 된다(위치 선택기 없이 덮어쓴다).
        app.buttons["editor.save"].tap()
        waitForLog("saved in place 새 문서")
        XCTAssertEqual(currentLog().components(separatedBy: "export picker presented").count - 1, 1, "두 번째 저장은 위치를 다시 묻지 않아야 한다")
    }

    // MARK: - 사진 가져오기

    func test09_InsertPictureFromPhotoLibraryAndPlaceIt() throws {
        try launch(document: Self.hwpSample, as: Self.hwpName, hideWebAccessibility: false)
        waitForDiagnostics("pages:6", timeout: Self.firstLaunchTimeout)

        // 웹 내용은 WebView 요소의 하위가 아니라 별도 원격 트리로 붙으므로 앱 전체에서 찾는다.
        // upstream 메뉴 막대는 터치로 여닫기가 불안정해(모바일 UX 과제) 기본 도구 상자의 "그림" 버튼을 쓴다.
        let next = app.buttons["다음 도구 그룹"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 60), "도구 상자 넘기기 버튼이 보여야 한다")
        let picture = app.buttons["그림"].firstMatch
        var attempts = 0
        while !picture.isHittable && attempts < 16 {
            next.tap()
            sleep(1)
            attempts += 1
        }
        XCTAssertTrue(picture.isHittable, "도구 상자의 그림 버튼을 누를 수 있어야 한다")
        picture.tap()

        // 웹 플러그인이 upstream 의 파일 입력 대신 네이티브 선택기를 연다.
        waitForLog("image source sheet presented")
        snapshot("09-image-source")
        app.buttons["사진 보관함"].firstMatch.tap()
        waitForLog("image picker presented library")
        // 사진 선택기는 다른 프로세스 화면이고 시뮬레이터에서 로드가 수십 초 걸릴 수 있다.
        // 선택될 때까지 첫 번째 사진 칸 위치(iOS 26 배치)를 몇 초 간격으로 누른다.
        let firstPhoto = app.coordinate(withNormalizedOffset: CGVector(dx: 0.17, dy: 0.40))
        XCTAssertTrue(retry(until: { self.currentLog().contains("image picked") }, timeout: 90) {
            firstPhoto.tap()
        }, "사진을 선택하지 못했다: \(currentLog())")
        snapshot("09-photo-picked")
        waitForDiagnostics("last:media.pickImage:ok")
        waitForLog("image placement ready")
        sleep(1)
        snapshot("09-placement-mode")

        // 그림 배치 모드에서 본문을 누르면 그림이 들어가고 문서가 수정 상태가 된다.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).tap()
        waitForDiagnostics("dirty:1")
        sleep(1)
        snapshot("09-picture-placed")
    }

    // MARK: - 도우미

    private static let stateDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("build/uitest-state", isDirectory: true)

    private func launch(document sample: String?, as stagedName: String? = nil, hideWebAccessibility: Bool = true) throws {
        app = XCUIApplication()
        // 화면 문구로 버튼을 찾으므로 기기 언어와 상관없이 한국어로 띄운다.
        app.launchArguments += ["-YeollinUITest", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        try FileManager.default.createDirectory(at: Self.stateDirectory, withIntermediateDirectories: true)
        statePath = Self.stateDirectory.appendingPathComponent("\(name.filter { $0.isLetter || $0.isNumber }).txt").path
        try? FileManager.default.removeItem(atPath: statePath)
        try? FileManager.default.removeItem(atPath: statePath + ".log")
        app.launchEnvironment["YEOLLIN_UITEST_STATE_PATH"] = statePath
        app.launchEnvironment["YEOLLIN_UITEST_HIDE_WEB_AX"] = hideWebAccessibility ? "1" : "0"
        if let sample {
            let url = Self.samples.appendingPathComponent(sample)
            let data = try Data(contentsOf: url)
            app.launchEnvironment["YEOLLIN_UITEST_DOCUMENT_BASE64"] = data.base64EncodedString()
            app.launchEnvironment["YEOLLIN_UITEST_DOCUMENT_NAME"] = stagedName ?? sample
        }
        app.launch()
    }

    /// 앱이 기록한 진단 상태 파일. 접근성 스냅샷 없이 읽으므로 WebView 크기와 무관하게 빠르다.
    private func currentState() -> String {
        (try? String(contentsOfFile: statePath, encoding: .utf8)) ?? "(상태 파일 없음)"
    }

    private func waitForDiagnostics(_ text: String, timeout: TimeInterval = 60, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if currentState().contains(text) { return }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTFail("'\(text)' 을(를) 기다렸지만 현재 상태는 \(currentState())", file: file, line: line)
    }

    /// 홈의 더 보기 메뉴를 열고 `titles` 가운데 보이는 항목을 누른다. 누른 항목의 문구를 돌려준다.
    /// 보기·정렬 설정은 기기에 남으므로 지금 어느 쪽이든 동작하도록 두 문구를 모두 받는다.
    @discardableResult
    private func tapHomeMenu(anyOf titles: [String], file: StaticString = #filePath, line: UInt = #line) -> String {
        // 더 보기 단추는 시스템이 만들어 식별자가 없다. 문구로 찾고, 없으면 "열기" 단추 바로 오른쪽을 누른다.
        let more = app.buttons["더 보기"].firstMatch
        if more.exists {
            more.tap()
        } else {
            let open = app.buttons["home.open"]
            open.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .withOffset(CGVector(dx: 58, dy: 0)).tap()
        }
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            if let title = titles.first(where: { app.buttons[$0].exists }) {
                app.buttons[title].firstMatch.tap()
                return title
            }
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTFail("홈 메뉴에서 \(titles) 을(를) 찾지 못했다", file: file, line: line)
        return ""
    }

    private func openMoreMenu(_ path: [String]) {
        app.buttons["editor.more"].tap()
        for title in path {
            let item = app.buttons[title].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 10), "메뉴 항목 \(title) 이(가) 보여야 한다")
            item.tap()
        }
    }

    private func acceptOverwriteIfAsked() {
        let overwrite = app.alerts.buttons["덮어쓰기"]
        if overwrite.waitForExistence(timeout: 3) {
            snapshot("overwrite-confirmation")
            overwrite.tap()
        }
    }

    /// 시스템 시트의 닫기 버튼. 편집기 자체의 "닫기"(editor.close)와 이름이 같으므로 식별자로 거른다.
    private var sheetCloseButton: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == '닫기' AND identifier != 'editor.close'")).firstMatch
    }

    private func waitForShareSheet(timeout: TimeInterval) -> Bool {
        let sheet = app.otherElements["ActivityListView"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if sheet.exists || sheetCloseButton.exists { return true }
            sleep(1)
        }
        return false
    }

    private func closeSheet() {
        let close = sheetCloseButton
        if close.exists {
            close.tap()
        } else {
            swipeDownSheet()
        }
    }

    private func swipeDownSheet() {
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))
        top.press(forDuration: 0.1, thenDragTo: bottom)
    }

    /// 로그에 `text` 가 `count` 번보다 많이 나올 때까지 기다린다(같은 동작을 반복할 때 이전 기록과 구분).
    private func waitForLog(_ text: String, count: Int = 0, timeout: TimeInterval = 30, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if currentLog().components(separatedBy: text).count - 1 > count { return }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTFail("로그에서 '\(text)' 을(를) 찾지 못했다: \(currentLog())", file: file, line: line)
    }

    /// 내보내기 위치 선택기의 "저장". 원격 화면이라 로드가 늦고 접근성 조회도 불안정하므로,
    /// 선택이 끝났다는 앱 로그가 나올 때까지 몇 초 간격으로 다시 누른다.
    /// 같은 이름이 있어 "기존 항목 대치"가 뜨면 대치한다.
    private func tapPickerSaveButton() {
        let before = currentLog().components(separatedBy: "export picker picked").count - 1
        let picked = { self.currentLog().components(separatedBy: "export picker picked").count - 1 > before }
        let saveButton = app.buttons.matching(
            NSPredicate(format: "(label == '저장' OR label == '이동') AND identifier != 'editor.save'")
        ).firstMatch
        let replace = app.buttons["대치"].firstMatch
        // "기존 항목 대치" 확인창은 선택기 프로세스의 알림이라 XCUITest 가 방해 요소로 보고 기본 처리기가 "중단"을 누른다.
        // 방해 요소 모니터를 등록해 "대치"를 누르게 한다.
        let monitor = addUIInterruptionMonitor(withDescription: "기존 항목 대치") { alert in
            let button = alert.buttons["대치"]
            guard button.exists else { return false }
            button.tap()
            return true
        }
        defer { removeUIInterruptionMonitor(monitor) }
        let succeeded = retry(until: picked, timeout: 120) {
            if replace.exists {
                self.snapshot("picker-replace-confirmation")
                replace.tap()
            } else if saveButton.exists {
                saveButton.tap()
            } else {
                self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.11)).tap()
            }
        }
        XCTAssertTrue(succeeded, "위치 선택기에서 저장하지 못했다: \(currentLog())")
    }

    /// `action` 을 몇 초 간격으로 반복하다 `condition` 이 참이 되면 true.
    @discardableResult
    private func retry(until condition: () -> Bool, timeout: TimeInterval, interval: TimeInterval = 6, action: () -> Void) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            action()
            let wait = Date().addingTimeInterval(interval)
            while Date() < wait {
                if condition() { return true }
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        return condition()
    }

    private func currentLog() -> String {
        (try? String(contentsOfFile: statePath + ".log", encoding: .utf8)) ?? ""
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
