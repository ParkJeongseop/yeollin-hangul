import ObjectiveC
import XCTest

/// XCUITest 는 동작마다 앱이 "한가해질" 때까지 기다린다. 편집기 커서가 계속 깜빡이는 WebView 는
/// 한가해지지 않아 동작마다 60초씩 지연된다. 테스트는 앱이 기록한 상태 파일로 직접 기다리므로 이 대기를 끈다.
enum QuiescenceBypass {
    private static var installed = false

    static func install() {
        guard !installed, let processClass = NSClassFromString("XCUIApplicationProcess") else { return }
        installed = true
        let single = NSSelectorFromString("waitForQuiescenceIncludingAnimationsIdle:")
        if let method = class_getInstanceMethod(processClass, single) {
            let noop: @convention(block) (AnyObject, Bool) -> Void = { _, _ in }
            method_setImplementation(method, imp_implementationWithBlock(noop))
        }
        let withEvent = NSSelectorFromString("waitForQuiescenceIncludingAnimationsIdle:isPreEvent:")
        if let method = class_getInstanceMethod(processClass, withEvent) {
            let noop: @convention(block) (AnyObject, Bool, Bool) -> Void = { _, _, _ in }
            method_setImplementation(method, imp_implementationWithBlock(noop))
        }
    }
}
