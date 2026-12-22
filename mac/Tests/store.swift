import Foundation

/// 저장소 검색 테스트. main.swift 에서 호출
func testSearch() {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = MemoStore(directory: dir)
    let a = store.add(), b = store.add()
    store.update(a, text: "장보기\n우유, 달걀\nMilk 큰 것")
    store.update(b, text: "주말 영화\n추천 목록")
    check(store.search("달걀").map(\.id) == [a], "본문 검색")
    check(store.search("milk").map(\.id) == [a], "영문 대소문자 구분 없는 검색")
    check(store.search("").count == 2 && store.search("없는말").isEmpty, "빈 검색어와 결과 없음")
    check(store.search("milk")[0].preview(matching: "milk") == "Milk 큰 것", "검색어가 든 줄 미리보기")
    store.saveNow()
    try? FileManager.default.removeItem(at: dir)
}
