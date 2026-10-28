import SwiftUI

@main
struct YeollinHangulApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            HomeView(recents: model.recents)
                .environmentObject(model)
                .fullScreenCover(item: $model.editor) { editor in
                    EditorScreen(controller: editor)
                }
                // 파일 앱의 "열기", 다른 앱의 "열린한글로 열기/복사" 모두 여기로 들어온다.
                .onOpenURL { url in
                    model.open(url)
                }
        }
    }
}
