import SwiftUI
import WebKit

struct EditorScreen: View {
    @ObservedObject var controller: EditorController
    @State private var confirmingClose = false

    var body: some View {
        NavigationStack {
            EditorWebView(webView: controller.webView)
                .ignoresSafeArea(.container, edges: .bottom)
                .navigationTitle(controller.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            if controller.dirty {
                                confirmingClose = true
                            } else {
                                controller.requestClose(saveFirst: false)
                            }
                        } label: {
                            Label("닫기", systemImage: "chevron.backward")
                        }
                        .accessibilityIdentifier("editor.close")
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if controller.isBusy {
                            ProgressView()
                        }
                        Button("저장") { controller.run(.save) }
                            .disabled(!controller.hasDocument)
                            .accessibilityIdentifier("editor.save")
                        Menu {
                            Menu("다른 이름으로 저장") {
                                Button("HWP로 저장") { controller.run(.saveAsHwp) }
                                Button("HWPX로 저장") { controller.run(.saveAsHwpx) }
                            }
                            Button { controller.run(.share) } label: {
                                Label("공유", systemImage: "square.and.arrow.up")
                            }
                            Button { controller.run(.exportPdf) } label: {
                                Label("PDF로 내보내기", systemImage: "doc.richtext")
                            }
                            Button { controller.run(.print) } label: {
                                Label("인쇄", systemImage: "printer")
                            }
                        } label: {
                            Label("더 보기", systemImage: "ellipsis.circle")
                        }
                        .disabled(!controller.hasDocument)
                        .accessibilityIdentifier("editor.more")
                    }
                }
                .confirmationDialog(
                    "저장하지 않은 변경 사항이 있습니다",
                    isPresented: $confirmingClose,
                    titleVisibility: .visible
                ) {
                    Button("저장하고 닫기") { controller.requestClose(saveFirst: true) }
                    Button("저장하지 않고 닫기", role: .destructive) { controller.requestClose(saveFirst: false) }
                    Button("취소", role: .cancel) {}
                }
                .overlay(alignment: .bottomLeading) {
                    if UITestSupport.showsDiagnostics {
                        Text(controller.diagnosticsText)
                            .font(.caption2.monospaced())
                            .padding(4)
                            .background(Color.yellow.opacity(0.85))
                            .accessibilityIdentifier("editor.diagnostics")
                    }
                }
                .onAppear { controller.loadIfNeeded() }
        }
    }
}

struct EditorWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
