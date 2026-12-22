import Foundation

struct Memo: Codable, Identifiable, Equatable {
    var id = UUID()
    var text = ""
    var updatedAt = Date()

    private var lines: [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
    var isBlank: Bool { lines.isEmpty }
    var title: String { lines.first ?? "새 메모" }
    var preview: String { lines.dropFirst().first ?? "" }

    /// 검색 중이면 검색어가 든 줄, 아니면 둘째 줄
    func preview(matching query: String) -> String {
        guard !query.isEmpty, !title.localizedStandardContains(query) else { return preview }
        return lines.first { $0.localizedStandardContains(query) } ?? preview
    }
}

final class MemoStore: ObservableObject {
    @Published private(set) var memos: [Memo] = []
    @Published private(set) var lastDeleted: Memo?
    @Published private(set) var errorMessage: String?

    let fileURL: URL
    private var pendingSave: DispatchWorkItem?
    private var canSave = true

    static var defaultDirectory: URL {
        // 테스트용 저장 위치 지정
        if let path = ProcessInfo.processInfo.environment["DOG_MEMO_DIR"] {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DogMemo", isDirectory: true)
    }

    init(directory: URL = MemoStore.defaultDirectory) {
        fileURL = directory.appendingPathComponent("memos.json")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                memos = try JSONDecoder().decode([Memo].self, from: Data(contentsOf: fileURL))
            }
        } catch {
            // 읽기 실패 시 기존 파일 덮어쓰기 방지
            canSave = false
            errorMessage = "메모 파일을 읽지 못해 저장을 멈췄습니다"
        }
    }

    var sorted: [Memo] { memos.sorted { $0.updatedAt > $1.updatedAt } }

    func search(_ query: String) -> [Memo] {
        query.isEmpty ? sorted : sorted.filter { $0.text.localizedStandardContains(query) }
    }

    func text(of id: UUID) -> String { memos.first { $0.id == id }?.text ?? "" }

    func add() -> UUID {
        let memo = Memo()
        memos.append(memo)
        return memo.id
    }

    func update(_ id: UUID, text: String) {
        guard let index = memos.firstIndex(where: { $0.id == id }), memos[index].text != text else { return }
        memos[index].text = text
        memos[index].updatedAt = Date()
        scheduleSave()
    }

    func delete(_ id: UUID) {
        guard let index = memos.firstIndex(where: { $0.id == id }) else { return }
        let memo = memos.remove(at: index)
        if !memo.isBlank { lastDeleted = memo }
        saveNow()
    }

    func undoDelete() {
        guard let memo = lastDeleted else { return }
        memos.append(memo)
        lastDeleted = nil
        saveNow()
    }

    func removeBlanks() {
        guard memos.contains(where: \.isBlank) else { return }
        memos.removeAll(where: \.isBlank)
        saveNow()
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    func saveNow() {
        pendingSave?.cancel()
        pendingSave = nil
        guard canSave else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            try encoder.encode(memos).write(to: fileURL, options: .atomic)
            errorMessage = nil
        } catch {
            errorMessage = "메모를 저장하지 못했습니다"
        }
    }
}
