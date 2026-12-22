import CoreGraphics
import Foundation

/// 강아지 움직임 계산. 좌표는 창 왼쪽 아래 기준, 초당 30회 호출
struct DogBrain {
    enum State { case walk, sit, sleep, held, fall }

    var state = State.sit
    var x: Double
    var y: Double
    var facingLeft = false
    var stayStill = false
    private var tick = 0
    private var remaining = 90
    private var speedY = 0.0

    init(x: Double, y: Double) { self.x = x; self.y = y }

    mutating func pickUp() { state = .held; tick = 0 }

    mutating func drop() {
        speedY = 0
        if stayStill { rest(90) } else { state = .fall }
    }

    mutating func sitDown() {
        if state != .held && state != .fall { rest(90) }
    }

    private mutating func rest(_ ticks: Int) { state = .sit; tick = 0; remaining = ticks }

    mutating func step(area: CGRect, width: Double, height: Double, memoOpen: Bool) {
        tick += 1
        let maxX = max(area.minX, area.maxX - width)
        switch state {
        case .held:
            return
        case .fall:
            speedY += 1.2
            y -= speedY
            if y <= area.minY { y = area.minY; rest(60) }
        case .walk:
            let pace = width * 0.013
            x += facingLeft ? -pace : pace
            if x <= area.minX { facingLeft = false } else if x >= maxX { facingLeft = true }
            next(memoOpen)
        case .sit, .sleep:
            if memoOpen && state == .sleep { rest(90) }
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
        if (memoOpen || stayStill) && state == .walk { rest(90) }
        guard remaining <= 0 else { return }
        if memoOpen { rest(90); return }
        tick = 0
        switch Int.random(in: 0..<10) {
        case 0..<5 where !stayStill:
            state = .walk
            remaining = .random(in: 90...300)
            if Int.random(in: 0..<3) == 0 { facingLeft.toggle() }
        case 5..<8: rest(.random(in: 120...300))
        default: state = .sleep; remaining = .random(in: 300...900)
        }
    }

    /// art/draw.swift 의 frames 순서
    var frame: Int {
        switch state {
        case .walk: return (tick / 3) % 8
        case .sit:
            // 옆을 보다가 가끔 이쪽을 보기
            let base = tick % 240 > 170 ? 13 : 8
            return tick % 110 > 105 ? base + 4 : base + (tick / 5) % 4
        case .sleep: return 18 + (tick / 20) % 4
        case .held, .fall: return 22 + (tick / 6) % 2
        }
    }
}
