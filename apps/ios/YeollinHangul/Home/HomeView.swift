import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var recents: RecentDocumentsStore
    @State private var importing = false
    @State private var showingLicenses = false

    var body: some View {
        NavigationStack {
            List {
                if recents.items.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("한글 문서를 열어 보세요")
                                .font(.headline)
                            Text("파일 앱이나 카카오톡에서 HWP·HWPX 파일을 열린한글로 열 수도 있습니다.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                    }
                } else {
                    Section("최근 문서") {
                        ForEach(recents.items) { item in
                            Button {
                                model.openRecent(item)
                            } label: {
                                HStack(spacing: 12) {
                                    DocumentThumbnailView(item: item, resolve: recents.resolve)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .foregroundStyle(.primary)
                                        // 매초 다시 그리는 `.relative` 스타일 대신 고정 문자열을 쓴다(목록은 화면에 올 때마다 새로 그린다).
                                        Text(item.openedAt.formatted(.relative(presentation: .named)))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .onDelete { offsets in
                            offsets.map { recents.items[$0] }.forEach(recents.remove)
                        }
                    }
                }
            }
            .navigationTitle("열린한글")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        model.newDocument()
                    } label: {
                        Label("새 문서", systemImage: "square.and.pencil")
                    }
                    .accessibilityIdentifier("home.new")
                    Button {
                        importing = true
                    } label: {
                        Label("열기", systemImage: "folder")
                    }
                    .accessibilityIdentifier("home.open")
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button {
                        showingLicenses = true
                    } label: {
                        Label("오픈소스 라이선스", systemImage: "doc.plaintext")
                    }
                    .accessibilityIdentifier("home.licenses")
                }
            }
            .sheet(isPresented: $showingLicenses) {
                LicensesView()
            }
            .task {
                // 첫 프레임이 창에 붙은 다음 대기 중인 열기 요청을 처리한다.
                await Task.yield()
                model.homeDidAppear()
            }
            .fileImporter(
                isPresented: $importing,
                allowedContentTypes: [.hwp, .hwpx, .hml],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    model.open(url)
                }
            }
        }
    }
}
