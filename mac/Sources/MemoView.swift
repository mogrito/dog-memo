import AppKit
import SwiftUI

final class Navigation: ObservableObject {
    @Published var openID: UUID?
    @Published var query = ""
    @Published var searchRequest = 0
    var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }
    var showSettings: () -> Void = {}
    var close: () -> Void = {}
    var moved: () -> Void = {}
}

struct MemoView: View {
    @ObservedObject var store: MemoStore
    @ObservedObject var nav: Navigation
    @FocusState private var searching: Bool

    var body: some View {
        VStack(spacing: 0) {
            if let id = nav.openID {
                EditorView(store: store, nav: nav, id: id).id(id)
            } else {
                list
            }
            if let message = store.errorMessage {
                Text(message).font(.caption).foregroundStyle(.red).padding(8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.paper)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.12)))
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack {
                Text("메모").font(.headline).allowsHitTesting(false)
                Spacer()
                Button { nav.openID = store.add() } label: { Image(systemName: "square.and.pencil") }
                    .help("새 메모 (Cmd+N)")
                    .accessibilityLabel("새 메모")
                Button { nav.showSettings() } label: { Image(systemName: "gearshape") }
                    .help("설정")
                    .accessibilityLabel("설정")
                Button { nav.close() } label: { Image(systemName: "xmark") }
                    .help("닫기")
                    .accessibilityLabel("닫기")
            }
            .buttonStyle(.borderless)
            .padding(12)
            .background(DragArea(moved: nav.moved))
            Divider()
            if store.memos.isEmpty {
                VStack(spacing: 10) {
                    Text("아직 메모가 없습니다").foregroundStyle(.secondary)
                    Button("새 메모 쓰기") { nav.openID = store.add() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                searchField
                let found = store.search(nav.trimmedQuery)
                if found.isEmpty {
                    Text("찾는 메모가 없습니다")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(found) { memo in
                            MemoRow(memo: memo, query: nav.trimmedQuery,
                                    open: { nav.openID = memo.id },
                                    delete: { store.delete(memo.id) })
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: found.isEmpty ? 0 : .infinity)
            }
            if store.lastDeleted != nil {
                Divider()
                HStack {
                    Text("메모를 삭제했습니다").foregroundStyle(.secondary)
                    Spacer()
                    Button("되돌리기") { store.undoDelete() }
                }
                .font(.callout)
                .padding(10)
            }
        }
    }
}

extension MemoView {
    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("메모 검색", text: $nav.query)
                .textFieldStyle(.plain)
                .focused($searching)
            if !nav.query.isEmpty {
                Button { nav.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(0.06)))
        .padding([.horizontal, .top], 10)
        .onChange(of: nav.searchRequest) { searching = true }
    }
}

struct MemoRow: View {
    let memo: Memo
    let query: String
    let open: () -> Void
    let delete: () -> Void
    @State private var hovering = false

    private var dateText: String {
        Calendar.current.isDateInToday(memo.updatedAt)
            ? memo.updatedAt.formatted(date: .omitted, time: .shortened)
            : memo.updatedAt.formatted(.dateTime.month().day())
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(memo.title).fontWeight(.medium).lineLimit(1)
                    HStack(spacing: 6) {
                        Text(dateText)
                        Text(memo.preview(matching: query)).lineLimit(1)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: delete) { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .opacity(hovering ? 1 : 0)
                .help("삭제")
                .accessibilityLabel("\(memo.title) 삭제")
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(hovering ? 0.07 : 0)))
        .onHover { hovering = $0 }
        .contextMenu { Button("삭제", action: delete) }
    }
}

struct EditorView: View {
    @ObservedObject var store: MemoStore
    @ObservedObject var nav: Navigation
    let id: UUID
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    nav.openID = nil
                    store.removeBlanks()
                } label: { Label("목록", systemImage: "chevron.left") }
                Spacer()
                Button {
                    nav.openID = nil
                    store.delete(id)
                } label: { Image(systemName: "trash") }
                    .help("삭제")
                    .accessibilityLabel("이 메모 삭제")
                Button { nav.showSettings() } label: { Image(systemName: "gearshape") }
                    .help("설정")
                    .accessibilityLabel("설정")
                Button { nav.close() } label: { Image(systemName: "xmark") }
                    .help("닫기")
                    .accessibilityLabel("닫기")
            }
            .buttonStyle(.borderless)
            .padding(12)
            .background(DragArea(moved: nav.moved))
            Divider()
            TextEditor(text: Binding(get: { store.text(of: id) },
                                     set: { store.update(id, text: $0) }))
                .font(.system(size: 14))
                .lineSpacing(3)
                .scrollContentBackground(.hidden)
                .padding(8)
                .focused($focused)
        }
        .onAppear { DispatchQueue.main.async { focused = true } }
    }
}

extension Color {
    /// 밝은 화면은 크림색, 어두운 화면은 짙은 갈색
    static let paper = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(red: 0.17, green: 0.14, blue: 0.12, alpha: 1)
            : NSColor(red: 1, green: 0.976, blue: 0.93, alpha: 1)
    })
}

/// 끌어서 메모 창을 옮기는 머리글 영역
struct DragArea: NSViewRepresentable {
    let moved: () -> Void

    final class DragView: NSView {
        var moved: () -> Void = {}
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            moved()
            window?.performDrag(with: event)
        }
    }

    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) { view.moved = moved }
}
