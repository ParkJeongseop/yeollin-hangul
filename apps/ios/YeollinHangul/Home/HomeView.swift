import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var recents: RecentDocumentsStore
    @State private var importing = false
    @State private var showingLicenses = false
    @State private var showingFonts = false
    @AppStorage("home.layout") private var layout: HomeLayout = .list
    @AppStorage("home.sort") private var sort: HomeSort = .recent
    @State private var query = ""

    private var visibleItems: [RecentDocument] {
        recents.visibleItems(matching: query, sort: sort)
    }

    var body: some View {
        NavigationStack {
            Group {
                if layout == .grid && !recents.items.isEmpty {
                    grid
                } else {
                    list
                }
            }
            .navigationTitle("열린한글")
            .searchable(text: $query, prompt: Text("문서 이름 검색"))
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
                    // 더 보기 메뉴에는 단추만 들어간다(Picker 는 보이지 않는다). 지금 보기의 반대쪽을 권한다.
                    Button {
                        layout = layout == .grid ? .list : .grid
                    } label: {
                        if layout == .grid {
                            Label("목록으로 보기", systemImage: "list.bullet")
                        } else {
                            Label("아이콘으로 보기", systemImage: "square.grid.2x2")
                        }
                    }
                    .accessibilityIdentifier("home.layout")
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button {
                        sort = sort == .name ? .recent : .name
                    } label: {
                        if sort == .name {
                            Label("최근 연 순서로 정렬", systemImage: "clock")
                        } else {
                            Label("이름순으로 정렬", systemImage: "textformat.abc")
                        }
                    }
                    .accessibilityIdentifier("home.sort")
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button {
                        showingFonts = true
                    } label: {
                        Label("글꼴 관리", systemImage: "textformat")
                    }
                    .accessibilityIdentifier("home.fonts")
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
            .sheet(isPresented: $showingFonts) {
                FontsView()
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

    private var list: some View {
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
            } else if visibleItems.isEmpty {
                Section {
                    Text("검색 결과가 없습니다")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("home.noResults")
                }
            } else {
                Section("최근 문서") {
                    ForEach(visibleItems) { item in
                        Button {
                            model.openRecent(item)
                        } label: {
                            HStack(spacing: 12) {
                                DocumentThumbnailView(item: item, resolve: recents.resolve, revision: recents.thumbnailRevision)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .foregroundStyle(Color(.label))
                                    Text(openedText(item))
                                        .font(.caption)
                                        .foregroundStyle(Color(.secondaryLabel))
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        // 기본 단추 모양은 줄 전체를 강조색으로 물들인다. 아이콘형과 같은 글자색을 쓴다.
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        let shown = visibleItems
                        offsets.map { shown[$0] }.forEach(recents.remove)
                    }
                }
            }
        }
    }

    /// 파일 앱의 아이콘 보기처럼 썸네일을 크게, 이름을 그 아래에 둔다.
    private var grid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("최근 문서")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                if visibleItems.isEmpty {
                    Text("검색 결과가 없습니다")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("home.noResults")
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12, alignment: .top)], spacing: 20) {
                    ForEach(visibleItems) { item in
                        Button {
                            model.openRecent(item)
                        } label: {
                            VStack(spacing: 6) {
                                DocumentThumbnailView(item: item, resolve: recents.resolve, size: DocumentThumbnailView.gridSize,
                                                      revision: recents.thumbnailRevision)
                                Text(item.name)
                                    .font(.caption)
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                Text(openedText(item))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                recents.remove(item)
                            } label: {
                                Label("최근 문서에서 지우기", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(Color(.systemGroupedBackground))
    }

    /// 매초 다시 그리는 `.relative` 스타일 대신 고정 문자열을 쓴다(목록은 화면에 올 때마다 새로 그린다).
    private func openedText(_ item: RecentDocument) -> String {
        item.openedAt.formatted(.relative(presentation: .named))
    }
}

/// 홈의 최근 문서 보기 방식.
enum HomeLayout: String {
    case list
    case grid
}

/// 홈의 최근 문서 정렬 방식.
enum HomeSort: String {
    case recent
    case name
}
