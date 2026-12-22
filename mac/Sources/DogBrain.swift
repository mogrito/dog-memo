import CoreGraphics
import Foundation

/// 강아지 움직임 계산. 좌표는 창 왼쪽 아래 기준, 초당 60회 호출
struct DogBrain {
    enum State { case walk, sit, sleep, held, fall }

    static let frameCount = 238
    var state = State.sit
    var x: Double
    var y: Double
    var facingLeft = false
    var stayStill = false
    /// 한 번에 걷는 거리. 화면 픽셀에 딱 맞아야 걸음이 떨리지 않음
    var pace = 1.0 / 3
    private var tick = 0
    /// 자세를 바꾸는 중간 동작의 첫 그림, 장수, 재생 방향
    private var move = (first: 0, count: 0, step: 1)
    private var remaining = 180
    private var speedY = 0.0

    init(x: Double, y: Double) { self.x = x; self.y = y }

    /// 화면 픽셀 하나를 항상 같은 횟수에 나눠 걷는 속도
    static func pace(width: Double, scale: Double) -> Double {
        1 / (max(1, (1 / (width * 0.0036 * scale)).rounded()) * scale)
    }

    /// 중간 동작이 끝난 뒤 지난 시간. 음수면 중간 동작 재생 중
    private var time: Int { tick - move.count * 3 }

    private mutating func enter(_ new: State) {
        switch (state, new) {
        case (.walk, .sit), (.fall, .sit): move = (220, 8, 1)
        case (.sit, .walk): move = (227, 8, -1)
        case (.sit, .sleep): move = (228, 10, 1)
        case (.sleep, .sit): move = (237, 10, -1)
        default: move = (0, 0, 1)
        }
        state = new
        tick = 0
    }

    mutating func pickUp() { enter(.held) }

    mutating func drop() {
        speedY = 0
        if stayStill { rest(180) } else { enter(.fall) }
    }

    mutating func sitDown() {
        if state != .held && state != .fall { rest(180) }
    }

    private mutating func rest(_ ticks: Int) {
        if state != .sit { enter(.sit) }
        remaining = ticks
    }

    mutating func step(area: CGRect, width: Double, height: Double, memoOpen: Bool) {
        tick += 1
        let maxX = max(area.minX, area.maxX - width)
        switch state {
        case .held:
            return
        case .fall:
            speedY += 0.3
            y -= speedY
            if y <= area.minY { y = area.minY; rest(120) }
        case .walk:
            if time >= 0 { x += facingLeft ? -pace : pace }
            if x <= area.minX { facingLeft = false } else if x >= maxX { facingLeft = true }
            next(memoOpen)
        case .sit, .sleep:
            if memoOpen && state == .sleep { rest(180) }
            next(memoOpen)
        }
        x = min(max(x, area.minX), maxX)
        if state != .fall {
            // 가만히 있기 상태가 아니면 바닥에 붙이기
            y = stayStill ? min(max(y, area.minY), area.maxY - height) : area.minY
        }
    }

    private mutating func next(_ memoOpen: Bool) {
        remaining -= 1
        if (memoOpen || stayStill) && state == .walk { rest(180) }
        guard remaining <= 0, canChange else { return }
        if memoOpen { rest(180); return }
        // 걷거나 자다가는 먼저 앉기
        if state != .sit { rest(.random(in: 120...420)); return }
        switch Int.random(in: 0..<20) {
        case 0..<15 where !stayStill:
            enter(.walk)
            remaining = .random(in: 240...840)
            if Int.random(in: 0..<3) == 0 { facingLeft.toggle() }
        case 0..<18: rest(.random(in: 240...600))
        default: enter(.sleep); remaining = .random(in: 600...1800)
        }
    }

    /// 그림이 튀지 않고 다음 자세로 이어지는 순간
    private var canChange: Bool {
        switch state {
        case .walk: return time >= 0 && time % 72 == 0
        case .sit: return time > 0 && [128, 256, 384].contains(time % 640)
        default: return time >= 0 && time % 240 == 0
        }
    }

    /// 눕는 동작까지 끝나고 자는 중
    var isAsleep: Bool { state == .sleep && time >= 0 }

    /// art/draw.swift 의 frames 순서
    var frame: Int {
        if time < 0 { return move.first + tick / 3 * move.step }
        switch state {
        case .walk: return time / 2 % 36
        case .sit:
            // 옆을 세 바퀴, 이쪽을 두 바퀴 보며 바퀴 첫머리에서 고개 돌리기와 깜빡임
            let round = time / 128 % 5, i = time / 2 % 64
            if round == 0 && time >= 640 && i < 8 { return 184 + i }
            if round == 3 && i < 8 { return 176 + i }
            if round == 1 && i < 6 { return 164 + i }
            if round == 4 && i < 6 { return 170 + i }
            return (round < 3 ? 36 : 100) + i
        case .sleep: return 192 + time / 15 % 16
        case .held, .fall: return 208 + time / 4 % 12
        }
    }
}
