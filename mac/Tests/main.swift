import Foundation

func check(_ ok: Bool, _ name: String) { print(ok ? "통과" : "실패", name); if !ok { exit(1) } }
let area = CGRect(x: 100, y: 50, width: 1000, height: 700)
var dog = DogBrain(x: 500, y: 50)
var seen = Set<String>(), inside = true, frames = true
for _ in 0..<200_000 {
    dog.step(area: area, width: 128, height: 112, memoOpen: false)
    seen.insert("\(dog.state)")
    inside = inside && dog.x >= 100 && dog.x <= 972 && dog.y == 50
    frames = frames && (0..<DogBrain.frameCount).contains(dog.frame)
}
check(seen == ["walk", "sit", "sleep"], "걷기, 앉기, 잠자기 전환")
check(inside && frames, "화면 안에서만 이동")
dog.pickUp(); dog.y = 500; dog.drop()
for _ in 0..<120 { dog.step(area: area, width: 128, height: 112, memoOpen: false) }
check(dog.y == 50, "놓으면 바닥으로 착지")
let x = dog.x
for _ in 0..<5000 { dog.step(area: area, width: 128, height: 112, memoOpen: true) }
check(dog.x == x && dog.state == .sit, "메모를 열면 앉아서 대기")
dog.stayStill = true; dog.pickUp(); dog.y = 400; dog.drop()
for _ in 0..<5000 { dog.step(area: area, width: 128, height: 112, memoOpen: false) }
check(dog.y == 400 && dog.x == x && dog.state != .walk, "가만히 있기")
// 모든 크기와 화면 배율에서 한 픽셀을 걷는 간격이 일정한지 확인
var steady = true
for width in [64.0, 80, 104] { for scale in [1.0, 1.25, 1.5, 2] {
    let ticks = 1 / (DogBrain.pace(width: width, scale: scale) * scale)
    steady = steady && abs(ticks - ticks.rounded()) < 1e-9 && ticks >= 1
} }
check(steady, "떨림 없는 걸음 간격")
testSearch()
