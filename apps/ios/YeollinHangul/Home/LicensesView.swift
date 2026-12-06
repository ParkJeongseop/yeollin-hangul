import SwiftUI
import UIKit

/// 오픈소스 라이선스 고지. 고지문은 `pnpm run build` 가 만든 `licenses.txt` 를 그대로 보여 준다.
struct LicensesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LicenseTextView(text: Self.loadText())
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("오픈소스 라이선스")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("닫기") { dismiss() }
                    }
                }
        }
    }

    private static func loadText() -> String {
        guard let url = Bundle.main.url(forResource: "licenses", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return String(localized: "라이선스 고지문을 불러오지 못했습니다.")
        }
        return text
    }
}

/// 고지문은 수천 줄이라 SwiftUI `Text` 대신 스크롤 성능이 좋은 `UITextView` 로 보여 준다.
private struct LicenseTextView: UIViewRepresentable {
    let text: String

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        view.textContainerInset = UIEdgeInsets(top: 16, left: 12, bottom: 24, right: 12)
        view.dataDetectorTypes = .link
        view.text = text
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {}
}
