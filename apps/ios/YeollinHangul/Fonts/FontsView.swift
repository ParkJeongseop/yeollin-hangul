import SwiftUI
import UniformTypeIdentifiers

/// 글꼴 관리. 사용자가 가진 글꼴 파일을 앱에 넣어, 문서가 그 글꼴을 쓸 때 제 모양으로 보이게 한다.
struct FontsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var fonts: [UserFont] = []
    @State private var importing = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if fonts.isEmpty {
                        Text("추가한 글꼴이 없습니다")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(fonts) { font in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(font.displayName)
                                Text(verbatim: "\(font.id) · \(ByteCountFormatter.string(fromByteCount: Int64(font.size), countStyle: .file))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityIdentifier("fonts.item")
                        }
                        .onDelete { offsets in
                            offsets.map { fonts[$0].id }.forEach(UserFonts.remove)
                            reload()
                        }
                    }
                } header: {
                    Text("추가한 글꼴")
                } footer: {
                    Text("문서에 쓰인 글꼴이 기기에 없으면 비슷한 글꼴로 바꿔 보여 줍니다. 가지고 있는 글꼴 파일(TTF, OTF, TTC)을 추가하면 그 글꼴로 보이고 인쇄됩니다. 추가한 글꼴은 다음에 문서를 열 때부터 적용됩니다.\n\n사용 권한이 있는 글꼴만 추가하세요. 글꼴은 이 기기의 열린한글 안에만 저장됩니다.")
                }
            }
            .navigationTitle("글꼴 관리")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        importing = true
                    } label: {
                        Label("글꼴 추가", systemImage: "plus")
                    }
                    .accessibilityIdentifier("fonts.add")
                }
            }
            // 고른 파일을 복사본으로 받도록(asCopy) 문서 선택기를 직접 띄운다.
            .sheet(isPresented: $importing) {
                FontPicker(onPick: add)
                    .ignoresSafeArea()
            }
            .alert("일부 파일을 추가하지 못했습니다", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
            .onAppear(perform: reload)
        }
    }

    private func reload() {
        fonts = UserFonts.list()
    }

    private func add(_ urls: [URL]) {
        var messages: [String] = []
        for url in urls {
            do {
                try UserFonts.add(contentsOf: url)
            } catch UserFonts.ImportError.notAFont {
                messages.append(String(localized: "\(url.lastPathComponent): TTF, OTF, TTC 글꼴 파일이 아닙니다."))
            } catch UserFonts.ImportError.tooLarge {
                messages.append(String(localized: "\(url.lastPathComponent): 파일이 너무 큽니다."))
            } catch {
                messages.append(String(localized: "\(url.lastPathComponent): 파일을 읽을 수 없습니다."))
            }
        }
        reload()
        failure = messages.isEmpty ? nil : messages.joined(separator: "\n")
    }
}

/// 글꼴 파일 선택기. 고른 파일은 앱으로 복사해 받는다(원본 위치 접근 권한을 붙들지 않는다).
private struct FontPicker: UIViewControllerRepresentable {
    let onPick: ([URL]) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.font], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: ([URL]) -> Void

        init(onPick: @escaping ([URL]) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }
    }
}
