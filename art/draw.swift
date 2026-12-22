import AppKit

// 강아지 그림 생성. 한 칸 96 x 84, 바닥 y = 81, 오른쪽을 보는 모습 기준
let cellW = 96.0, cellH = 84.0, scale = 2.25, cols = 8, rows = 30

func rgb(_ hex: Int, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: a)
}
let gold = rgb(0xD9AE72), deep = rgb(0xBE8C52), pale = rgb(0xEBCD9C), cream = rgb(0xF8E8CB), earDark = rgb(0x6F5443), earIn = rgb(0xE0AC9A)
let outline = rgb(0xA0754A), ink = rgb(0x1E1615), edge = 0.55
var g: CGContext!
enum Mood: String, CaseIterable { case smile, sad, glare }
var mood = Mood.smile

func at(_ x: Double, _ y: Double, rotate: Double = 0, scale k: Double = 1, _ body: () -> Void) {
    g.saveGState(); g.translateBy(x: x, y: y); g.rotate(by: rotate * .pi / 180); g.scaleBy(x: k, y: k); body(); g.restoreGState()
}
func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ c: CGColor) {
    g.setFillColor(c); g.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
}
func line(_ pts: [(Double, Double)], _ w: Double, _ c: CGColor) {
    g.setStrokeColor(c); g.setLineWidth(w); g.setLineCap(.round); g.setLineJoin(.round)
    g.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
    if pts.count == 3 { g.addQuadCurve(to: CGPoint(x: pts[2].0, y: pts[2].1), control: CGPoint(x: pts[1].0, y: pts[1].1)) }
    else { pts.dropFirst().forEach { g.addLine(to: CGPoint(x: $0.0, y: $0.1)) } }
    g.strokePath()
}
typealias Blob = (x: Double, y: Double, rx: Double, ry: Double)
/// 바깥 아래로 결이 흐르는 털 뭉치 모양.
func fluff(_ b: Blob, tufts n: Int, len: Double = 2.6) -> CGPath {
    let p = CGMutablePath(), step = 2 * Double.pi / Double(n)
    func pt(_ a: Double, _ out: Double = 0, _ down: Double = 0) -> CGPoint {
        CGPoint(x: b.x + cos(a) * (b.rx + out), y: b.y + sin(a) * (b.ry + out) + down)
    }
    p.move(to: pt(-.pi / 2))
    // 정수리에서 양옆으로 갈라져 내려오는 털
    for i in 0..<n {
        let a = -Double.pi / 2 + Double(i) * step, e = a + step, right = i < n / 2
        let l = len * [1, 0.7, 1.2, 0.85][i % 4], tip = right ? a + step * 0.86 : a + step * 0.14
        let t = pt(tip, l * 0.75, l * 0.5)
        if right { p.addQuadCurve(to: t, control: pt(a + step * 0.45, l * 0.75)); p.addQuadCurve(to: pt(e), control: pt(e, l * 0.25)) }
        else { p.addQuadCurve(to: t, control: pt(a, l * 0.25)); p.addQuadCurve(to: pt(e), control: pt(a + step * 0.55, l * 0.75)) }
    }
    p.closeSubpath()
    return p
}
/// 경계가 부드럽게 풀리는 털 색 얼룩
func tuft(_ b: Blob, _ n: Int, _ c: CGColor, len: Double = 2.4) {
    for i in 0..<6 {
        let k = 1.12 - Double(i) * 0.07
        g.addPath(fluff((b.x, b.y, b.rx * k, b.ry * k), tufts: n, len: len)); g.setFillColor(c.copy(alpha: 0.3)!); g.fillPath()
    }
}
/// 결을 따라 흐르는 털. 프레임마다 자리가 같도록 고정된 난수 사용
func hair(_ b: Blob, _ n: Int, _ colors: [Int], len: Double = 4, inner: Double = 0, down: Double = 0.7, alpha: Double = 0.5, seed: UInt64) {
    var v = seed
    func next(_ lo: Double, _ hi: Double) -> Double {
        v = v &* 6364136223846793005 &+ 1442695040888963407
        return lo + Double(v >> 40) / Double(1 << 24) * (hi - lo)
    }
    for i in 0..<n {
        let t = next(0, 2 * .pi), k = sqrt(next(inner * inner, 0.92)), l = len * next(0.6, 1)
        let x = b.x + cos(t) * b.rx * k, y = b.y + sin(t) * b.ry * k
        var dx = cos(t) * k, dy = sin(t) * k + down
        let m = max(0.01, hypot(dx, dy)), bend = next(-0.2, 0.2) * l; dx /= m; dy /= m
        line([(x, y), (x + dx * l * 0.5 - dy * bend, y + dy * l * 0.5 + dx * bend), (x + dx * l, y + dy * l)], next(0.4, 0.75), rgb(colors[i % colors.count], alpha * next(0.5, 1)))
    }
}
let paleFur = [0xFFF5E0, 0xDDBB88, 0xF6E2BD], goldFur = [0xF0D5A4, 0xB3834C, 0xE2BC82]
/// 여러 덩어리를 외곽선 하나로 두른 털 뭉치. paint 는 뭉치 안에만 적용
func mass(_ blobs: [Blob], tufts n: Int = 18, len: Double = 2.6, _ paint: () -> Void) {
    let paths = blobs.map { fluff($0, tufts: n, len: len) }
    g.setStrokeColor(outline); g.setLineWidth(edge * 2); g.setLineJoin(.round)
    for p in paths { g.addPath(p); g.strokePath() }
    g.saveGState()
    for p in paths { g.addPath(p) }
    g.clip(); g.setFillColor(gold); g.fill(CGRect(x: -100, y: -100, width: 300, height: 300)); paint()
    g.restoreGState()
}
/// 귀. 매끈하고 둥근 윤곽에 바깥 가장자리만 가는 솜털. 원점은 귀 뿌리 가운데, 바깥쪽은 -x
func ear(_ w: Double, _ h: Double) {
    func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * w, y: y * h) }
    func shape(_ k: Double) -> CGPath {
        let p = CGMutablePath()
        p.move(to: pt(k, 0.45))
        p.addCurve(to: pt(0.05 * k, -k), control1: pt(1.02 * k, -0.25 * k), control2: pt(0.5 * k, -0.98 * k))
        p.addCurve(to: pt(-1.12 * k, 0.45), control1: pt(-0.55 * k, -1.02 * k), control2: pt(-1.12 * k, -0.35 * k))
        p.closeSubpath()
        return p
    }
    // 바깥 가장자리 솜털. 윤곽 안쪽에서 시작해 조금만 나오는 길이
    for i in 0..<26 {
        let t = Double(i) / 25, a = (0.08 + t * 0.9) * .pi / 2
        let x = -sin(a) * 1.0 * w, y = (0.4 - cos(a) * 1.15) * h, l = 1.5 + t * 1.3 + Double(i * 7 % 5) * 0.18
        line([(x + 1.4, y), (x - l * 0.35, y + l * 0.1), (x - l * 0.75, y + l * 0.75)], 0.6, (t < 0.45 ? earDark : gold).copy(alpha: 0.75)!)
    }
    g.addPath(shape(1)); g.setStrokeColor(outline); g.setLineWidth(edge * 1.6); g.setLineJoin(.round); g.strokePath()
    g.saveGState(); g.addPath(shape(1)); g.clip()
    g.setFillColor(rgb(0xC0935E)); g.fill(CGRect(x: -30, y: -30, width: 60, height: 60))
    // 끝으로 갈수록 거뭇해지는 색
    for i in 0..<10 { oval(0, -1.1 * h, w * 1.5, h * (1.25 - Double(i) * 0.1), earDark.copy(alpha: 0.17)!) }
    for i in 0..<4 { g.addPath(shape(0.7 - Double(i) * 0.06)); g.setFillColor(earIn.copy(alpha: 0.32)!); g.fillPath() }
    // 안쪽을 살짝 덮는 귀털
    for i in 0..<9 {
        let y = (0.4 - Double(i) * 0.09) * h, x = (0.85 - Double(i) * 0.035) * w
        line([(x, y), (x - 1.6, y - 1.8), (x - 2.6 - Double(i % 3) * 0.5, y - 3.4)], 0.6, rgb(0xEBCD9C, 0.7))
    }
    g.restoreGState()
}
/// open 은 눈 뜬 정도. 1 은 뜬 눈, 0 은 감은 눈. joy 는 맹한 정도
func eye(_ x: Double, _ y: Double, _ w: Double, side: Double, open: Double, joy: Double) {
    // 바깥 눈꼬리에서 살짝 처지는 선. 웃을 때는 생략
    if mood != .smile { line([(x + side * 1.8 * w, y + 1.1), (x + side * 2.9 * w, y + 1.5), (x + side * 3.7 * w, y + 2.4)], 0.65, rgb(0x5A3D28, 0.55)) }
    guard open > 0.25 else { line([(x - 2.4 * w, y + 0.3), (x, y + 2), (x + 2.4 * w, y + 0.3)], 1.2, ink); return }
    at(x, y + (1 - open) * 1.2) {
        g.scaleBy(x: w, y: open)
        let k = 1 + joy * 0.1, smiling = mood == .smile
        if smiling {
            // 볼이 살짝 밀어 올린 아래 눈꺼풀
            g.addRect(CGRect(x: -9, y: -9, width: 18, height: 18)); g.addEllipse(in: CGRect(x: -5.5, y: 1.9, width: 11, height: 7)); g.clip(using: .evenOdd)
        }
        oval(0, 0, 3.15 * k, 3 * k, rgb(0x2B1D17))
        // 눈동자가 바깥으로 쏠려 안쪽에 드러난 흰자
        if joy > 0 && !smiling { oval(-side * 0.35, 0.1, 2.5 * k, 2.4 * k, rgb(0xFFF8EC, joy)) }
        let out = smiling ? 0 : side * joy * 0.45
        oval(out, -joy * 0.1, 2.7 * k, 2.6 * k, ink); oval(out, 1.1, 1.6, 1, rgb(0x6B4835, 0.85))
        oval(0.75, -1, 0.95 + joy * 0.2, 0.95 + joy * 0.2, rgb(0xFFFFFF)); oval(-0.9, 0.85, 0.45, 0.45, rgb(0xFFFFFF, 0.8))
    }
}
/// 코 밑으로 넓어지는 까만 주둥이 모양. k 는 크기
func muzzle(_ c: Double, _ k: Double, _ squeeze: Double) -> CGPath {
    let p = CGMutablePath()
    func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: c + x * k * squeeze, y: 9.4 + (y - 9.4) * k) }
    p.move(to: pt(0, 3.2))
    for d in [1.0, -1] {
        if d < 0 { p.move(to: pt(0, 3.2)) }
        p.addCurve(to: pt(d * 7.3, 10.4), control1: pt(d * 4.6, 3.2), control2: pt(d * 6.6, 6.8))
        p.addCurve(to: pt(0, 14.9), control1: pt(d * 7.7, 13.6), control2: pt(d * 4, 14.9))
        p.closeSubpath()
    }
    return p
}
/// 머리. 원점은 머리 가운데, turn 0 은 정면, 1 은 오른쪽으로 반쯤 돌린 모습, flap 은 귀 흔들림 각도.
/// 부위 위치는 사진에서 잰 비율(눈 사이 거리 12.6 기준)
func drawHead(turn: Double, open: Double = 1, flap: Double = 0, ruff: Double = 1, joy level: Double = 1) {
    let joy = mood == .glare ? 0 : level
    let c = turn * 4.2, q = 1 - turn * 0.08
    g.saveGState(); defer { g.restoreGState() }
    g.scaleBy(x: 1.03, y: 0.95)
    at(-8.6 + turn, -8.6, rotate: -20 - flap) { ear(7.6, 13) }
    at(8.6 + turn * 0.6, -8.6, rotate: 20 + flap) { g.scaleBy(x: -1, y: 1); ear(7.6 - turn, 13 - turn * 0.6) }
    // 얼굴을 감싸고 가슴까지 이어지는 털
    mass([(0, 0.5, 15, 12.6), (0, 5.2 * ruff, 16.8 - turn, 9.8 + 2.4 * ruff)], tufts: 26, len: 0.8) {
        tuft((c, -4, 14, 9), 18, rgb(0xD39E58), len: 2); tuft((c * 0.6, 13, 17, 9), 20, pale, len: 3); tuft((c, 17, 9.5, 6), 16, cream, len: 3)
    }
    hair((0, 6.5 * ruff, 15.6 - turn, 10 * (0.6 + 0.4 * ruff)), 55, paleFur, down: 0.9, alpha: 0.42, seed: 31)
    hair((0, -3, 14, 10), 45, [0xE8BE80, 0xA9763F, 0xD6A05C], len: 3.2, inner: 0.2, down: 0.1, alpha: 0.34, seed: 7)
    // 미간에 모인 적갈색 털
    for i in 0..<5 { oval(c, -2.6, 3.4 - Double(i) * 0.5, 5.6 - Double(i) * 0.7, rgb(0x8A4F22, 0.13)) }
    // 거뭇한 주둥이. 가장자리는 부드럽게, 턱 쪽은 짙게
    for i in 0..<6 { g.addPath(muzzle(c, 1.03 - Double(i) * 0.05, q)); g.setFillColor(rgb(0x5C4A40, 0.32 - joy * 0.05)); g.fillPath() }
    for i in 0..<4 { oval(c, 11, (5.6 - Double(i) * 0.5) * q, 3 - Double(i) * 0.3, rgb(0x2E2420, 0.2)) }
    // 아래턱의 희끗한 털
    for i in 0..<4 { let k = 1 - Double(i) * 0.17; oval(c, 12.3, 3.6 * k * q, 1.3 * k, rgb(0xCFC2B4, 0.2)) }
    if mood == .smile && joy > 0.5 {
        // 발그레한 볼
        for d in [-1.0, 1] { for i in 0..<4 { let k = 1 - Double(i) * 0.18; oval(c + d * (9.6 - (d > 0 ? turn * 1.6 : 0)), 6.6, 2.7 * k, 1.8 * k, rgb(0xF0807A, 0.13)) } }
    }
    if mood == .smile && joy > 0.5 {
        // 다문 채 입꼬리만 올라간 입과 살짝 보이는 아랫니
        line([(c - 4.9 * q, 8.5), (c - 3 * q, 11.2), (c, 9.9)], 1, ink); line([(c + 4.9 * q, 8.5), (c + 3 * q, 11.2), (c, 9.9)], 1, ink)
        for i in [-1.0, 0, 1] { oval(c + i * 0.85 * q, 10 + abs(i) * 0.12, 0.4 * q, 0.48, rgb(0xFFFDF3)) }
    } else if joy > 0.5 {
        let wide = 4.0, corner = 9.1
        // 헤벌쭉 벌린 입, 아랫니, 옆으로 삐져나온 혀
        let m = CGMutablePath()
        m.move(to: CGPoint(x: c - wide * q, y: corner)); m.addQuadCurve(to: CGPoint(x: c + wide * q, y: corner), control: CGPoint(x: c, y: 10.6))
        m.addQuadCurve(to: CGPoint(x: c - wide * q, y: corner), control: CGPoint(x: c, y: 15.6)); m.closeSubpath()
        g.addPath(m); g.setFillColor(rgb(0x3A1B1A)); g.fillPath()
        g.addPath(m); g.setStrokeColor(ink); g.setLineWidth(0.9); g.setLineJoin(.round); g.strokePath()
        for i in [-2.0, -1.2] { oval(c + i * q, 11.5 + (i + 2) * 0.35, 0.42 * q, 0.55, rgb(0xFFFDF3)) }
        at(c + 1.1 * q, 12.7, rotate: -8) {
            oval(0, 0, 1.95 * q, 2.6, rgb(0xB9606A)); oval(0, -0.1, 1.6 * q, 2.25, rgb(0xF29AA2)); line([(0, -1.4), (0, 0.6)], 0.35, rgb(0xD0707C))
        }
    } else {
        // 다문 입과 가지런한 아랫니
        line([(c - 3.7 * q, 10.1), (c, 9.5), (c + 3.7 * q, 10.1)], 1.15, ink)
        for i in -2...2 { oval(c + Double(i) * 0.8 * q, 9.75 + Double(i * i) * 0.03, 0.4 * q, 0.5, rgb(0xFFFDF3)) }
    }
    // 코 양옆으로 볼록한 희끗한 입술
    for d in [-1.0, 1] {
        for i in 0..<5 { let k = 1 - Double(i) * 0.14; at(c + d * 2.7 * q, 7.6, rotate: d * 18) { oval(0, 0, 2.8 * k * q, 1.9 * k, rgb(0xC9BBAC, 0.22)) } }
        for i in 0..<3 { oval(c + d * (2.4 + Double(i % 2) * 1.1) * q, 7.4 + Double(i) * 0.55, 0.2, 0.2, rgb(0x3A2D27, 0.6)) }
    }
    line([(c, 5.6), (c, 8.9)], 0.6, ink)
    // 넓적한 코
    oval(c, 4.7, 2.75 * q, 1.95, ink); oval(c, 5.6, 1.7 * q, 1.4, ink); oval(c - 0.2, 3.5, 1.3 * q, 0.38, rgb(0xFFFFFF, 0.4))
    let far = c + 6.3 + joy * 0.4 - turn * 0.9
    for (x, d) in [(c - 6.3 - joy * 0.4, -1.0), (far, 1.0)] {
        // 눈 안쪽 위의 거뭇한 눈썹 자국. 웃을 때는 높이 둥글게 올라간 모양
        if mood == .smile && joy > 0.5 {
            for w in [2.1, 1.5, 0.9] { line([(x - 1.6, -4), (x, -5.6), (x + 1.6, -4)], w, rgb(0x5A4030, 0.15)) }
        } else { for i in 0..<5 { let k = 1 - Double(i) * 0.15; at(x - d * (1.1 - joy * 0.7), -3.1 - joy * 1.3, rotate: d * (12 - joy * 57)) { oval(0, 0, 1.15 * k, 1.75 * k, rgb(0x5A4030, 0.15)) } } }
        eye(x, 1.6, d > 0 ? 1 - turn * 0.14 : 1, side: d, open: open, joy: joy)
    }
}
func paw(_ x: Double, _ y: Double, _ w: Double = 4.4) {
    oval(x, y, w + edge, 3 + edge, outline); oval(x, y, w, 3, cream)
}
func leg(_ x: Double, _ y: Double, swing: Double = 0, lift: Double = 0, far: Bool = false, bottom: Double = 76.5) {
    let fx = x + swing, fy = bottom - lift
    line([(x, y), (fx, fy)], 7 + edge * 2, outline)
    paw(fx + 0.8, fy)
    line([(x, y), (fx, fy - 2.5)], 7, far ? deep : gold)
}
/// 풍성한 꼬리. 원점은 꼬리 뿌리, lean 은 뿌리가 향한 각도(0 은 위, 음수는 뒤), curl 은 끝까지 말리는 각도.
/// 뿌리에서 시작한 흔들림(phase, amp)이 끝으로 갈수록 늦게, 크게 전달
func tail(_ x: Double, _ y: Double, lean: Double, curl: Double, phase: Double, amp: Double, size: Double = 1) {
    let n = 24, lag = 1.5
    func heading(_ s: Double) -> Double { (lean + curl * s + amp * (0.35 + 0.65 * s) * sin(phase - lag * s)) * .pi / 180 }
    var spine = [(0.0, 0.0)]
    for i in 0..<n { let h = heading(Double(i) / Double(n)), p = spine[i]; spine.append((p.0 + sin(h) * 0.98, p.1 - cos(h) * 0.98)) }
    func radius(_ s: Double) -> Double { 3.6 + 5.6 * sin(min(1, s * 1.25) * .pi / 2) - 4.2 * pow(max(0, s - 0.55) / 0.45, 2) }
    at(x, y, scale: size) {
        mass(stride(from: 0, through: n, by: 3).map { i in let q = radius(Double(i) / Double(n)); return (spine[i].0, spine[i].1, q, q) }, tufts: 16, len: 0.8) {
            for i in stride(from: 6, through: n, by: 2) { let s = Double(i) / Double(n); oval(spine[i].0, spine[i].1, radius(s) * 0.95, radius(s) * 0.95, cream.copy(alpha: 0.1 + s * 0.3)!) }
        }
        // 등줄기에서 끝 쪽으로 퍼지는 털. 움직이는 반대 방향으로 살짝 쏠림
        var v: UInt64 = 41
        func next() -> Double { v = v &* 6364136223846793005 &+ 1442695040888963407; return Double(v >> 40) / Double(1 << 24) }
        for i in 0..<55 {
            let s = 0.05 + next() * 0.95, u = next() * 2 - 1, k = min(n, Int(s * Double(n))), l = 3 + next() * 2.4, tone = next()
            let h = heading(s), a = h + u * 0.95 - amp * 0.012 * cos(phase - lag * s - 0.4)
            let px = spine[k].0 + cos(h) * u * radius(s) * 0.72, py = spine[k].1 + sin(h) * u * radius(s) * 0.72
            let bend = a + u * 0.35, colors = s > 0.4 ? paleFur : goldFur
            line([(px, py), (px + sin(a) * l * 0.55, py - cos(a) * l * 0.55), (px + sin(a) * l * 0.5 + sin(bend) * l * 0.5, py - cos(a) * l * 0.5 - cos(bend) * l * 0.5)],
                 0.45 + tone * 0.35, rgb(colors[i % 3], 0.3 + tone * 0.3))
        }
    }
}
func body(_ blobs: [Blob], chest: Blob) {
    mass(blobs, tufts: 24, len: 0.9) {
        let b = blobs[0]
        tuft((b.x + 2, b.y - b.ry * 0.75, b.rx * 1.1, b.ry * 0.6), 16, deep, len: 3)
        tuft((b.x + 8, b.y + b.ry * 0.95, b.rx * 1.6, b.ry * 0.45), 18, pale, len: 2); tuft(chest, 16, cream, len: 3)
        for (i, b) in blobs.enumerated() { hair(b, 28, goldFur, alpha: 0.4, seed: UInt64(51 + i)) }
        hair(chest, 28, paleFur, down: 0.9, alpha: 0.42, seed: 61)
    }
}
let tau = 2 * Double.pi
/// 서기, 앉기, 눕기 자세. 값 사이를 섞어 중간 동작 생성
struct Pose {
    var body: [Double], chest: [Double], head: [Double], tail: [Double], paws: [Double], legs: Double
    static func mix(_ a: Pose, _ b: Pose, _ t: Double) -> Pose {
        func m(_ x: [Double], _ y: [Double]) -> [Double] { zip(x, y).map { $0 + ($1 - $0) * t } }
        return Pose(body: m(a.body, b.body), chest: m(a.chest, b.chest), head: m(a.head, b.head), tail: m(a.tail, b.tail), paws: m(a.paws, b.paws), legs: a.legs + (b.legs - a.legs) * t)
    }
}
// head: x, y, 기울기, 크기, 가슴털 / tail: x, y, lean, curl, 크기 / paws: 뒷발 x, 뒷발 폭, 앞발 x, 먼 앞발 x, 높이
let stand = Pose(body: [34, 57.5, 14, 12.8, 46, 57, 15.5, 13, 57, 57, 13, 14.8], chest: [61, 62, 9.5, 11.5], head: [60, 38, 0, 1.14, 1],
                 tail: [25, 53, -30, 95, 1.05], paws: [31.8, 4.4, 53.8, 59.8, 76.5], legs: 1)
let sitting = Pose(body: [39, 66, 16, 12.6, 44, 65, 14, 13.4, 50, 62, 15, 17], chest: [55, 64, 9.5, 14], head: [55, 38.5, 0, 1.18, 1],
                   tail: [27, 71, -72, 88, 1.02], paws: [36, 5, 47.5, 57, 77.4], legs: 0)
let lying = Pose(body: [37, 68, 16, 10.4, 43, 68, 15, 10.4, 50, 67.5, 17, 11], chest: [54, 78, 15, 7], head: [65, 61.5, 3, 1.08, 0.78],
                 tail: [27.5, 71, -76, 78, 0.92], paws: [34, 5, 48, 61, 77.5], legs: 0)
func draw(_ p: Pose, turn: Double = 1, open: Double = 1, flap: Double = 0, phase: Double = 0, amp: Double = 0, breath: Double = 0, tilt: Double = 0, sway: Double = 0, squash: Double = 0, joy: Double = 1) {
    g.saveGState(); defer { g.restoreGState() }
    g.translateBy(x: 48, y: 81); g.scaleBy(x: 1 + squash * 0.4, y: 1 - squash); g.translateBy(x: -48, y: -81)
    let b = p.body, x = p.paws, back = (turn - 1) * 4, down = 1 - p.legs
    tail(p.tail[0] + sway * 0.4, p.tail[1], lean: p.tail[2], curl: p.tail[3], phase: phase, amp: amp, size: p.tail[4])
    if p.legs > 0.05 {
        leg(x[0] + 5.2, 68, far: true, bottom: x[4]); leg(x[3] - 0.8, 68, far: true, bottom: x[4])
        leg(x[0] - 0.8, 68, bottom: x[4]); leg(x[2] - 0.8, 68, bottom: x[4])
    }
    body([(b[0] + sway * 0.5, b[1] - breath * 0.3, b[2], b[3] + breath * 0.3), (b[4] + sway * 0.25, b[5] - breath * 0.3, b[6], b[7] + breath * 0.3), (b[8], b[9] - breath * 0.4, b[10], b[11] + breath * 0.4)],
         chest: (p.chest[0] + back, p.chest[1], p.chest[2], p.chest[3]))
    if down > 0.35 { paw(x[0], x[4], x[1]); paw(x[2], x[4]); if p.head[4] > 0.8 { paw(x[3], x[4]) } }
    at(p.head[0] + back, p.head[1] - breath * 0.5, rotate: p.head[2] + tilt, scale: p.head[3]) { drawHead(turn: turn, open: open, flap: flap, ruff: p.head[4], joy: joy) }
    // 앞발에 턱을 괸 자세
    if p.head[4] <= 0.8 { paw(x[3], x[4], 5) }
}
/// 디딘 발은 땅에 붙어 일정한 속도로 밀리고, 뗀 발은 부드럽게 앞으로 이동
func stepping(_ phase: Double) -> (Double, Double) {
    let t = phase - floor(phase), duty = 0.5, reach = 5.6
    if t < duty { return (reach - 2 * reach * t / duty, 0) }
    let u = (t - duty) / (1 - duty)
    return (-reach + 2 * reach * (u - sin(u * tau) / tau), sin(u * .pi) * 3.4)
}
func walk(_ t: Double) {
    let p = t * tau, hop = -0.3 - 0.3 * cos(p * 2 + 0.6), roll = sin(p) * 0.6
    // 대각선 두 발씩 번갈아 딛는 아장아장 걸음
    let nearBack = stepping(t), farFront = nearBack, nearFront = stepping(t - 0.5), farBack = nearFront
    leg(37, 68, swing: farBack.0, lift: farBack.1, far: true); leg(59, 68, swing: farFront.0, lift: farFront.1, far: true)
    let s = stand
    tail(s.tail[0], s.tail[1] + hop + roll, lean: s.tail[2] + sin(p * 2 - 0.5) * 2, curl: s.tail[3], phase: p, amp: 10, size: s.tail[4])
    leg(31, 68, swing: nearBack.0, lift: nearBack.1); leg(53, 68, swing: nearFront.0, lift: nearFront.1)
    body([(34, 57.5 + hop + roll, 14, 12.8), (46, 57 + hop, 15.5, 13), (57, 57 + hop - roll, 13, 14.8)], chest: (61, 62 + hop - roll, 9.5, 11.5))
    at(60 + sin(p * 2) * 0.25, 38.3 - 0.4 * cos(p * 2 - 0.5), rotate: sin(p - 0.5) * 2, scale: 1.14) { drawHead(turn: 1, flap: sin(p * 2 - 1.7) * 2.2) }
}
/// a 부터 b 까지 툭 올라갔다가 c 부터 d 까지 툭 돌아오는 값
func bump(_ t: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
    func up(_ l: Double, _ h: Double) -> Double { ease(min(1, max(0, (t - l) / (h - l)))) }
    return up(a, b) - up(c, d)
}
/// 앉은 모습. 꼬리를 툭툭 두 번 치고 쉬는 동안 옆모습은 귀 쫑긋, 정면은 고개 갸웃
func sit(_ t: Double, turn: Double, open: Double = 1, joy: Double = 1) {
    let p = t * tau * 4, amp = 24 * bump(t, 0, 0.1, 0.42, 0.54)
    let flick = turn > 0.5 ? bump(t, 0.68, 0.7, 0.72, 0.76) : 0, tilt = turn < 0.5 ? bump(t, 0.56, 0.63, 0.88, 0.95) * 9 : 0
    draw(sitting, turn: turn, open: open, flap: flick * 9, phase: p, amp: amp, breath: 0.5 - 0.5 * cos(t * tau), tilt: tilt, sway: sin(p) * amp / 20, joy: joy)
}
func sleep(_ t: Double) {
    let b = 1 - cos(t * tau)
    draw(lying, open: 0, phase: t * tau, amp: 1.5, breath: b)
}
func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }
/// 툭 떨어진 뒤 납작해졌다가 돌아오는 값. at 은 바닥에 닿는 시점
func plop(_ t: Double, at hit: Double) -> (Double, Double) {
    t < hit ? (pow(t / hit, 2), 0) : (1, sin((t - hit) / (1 - hit) * .pi) * (1 - (t - hit) / (1 - hit) * 0.5))
}
/// 섰다가 툭 주저앉기. 거꾸로 재생하면 웅크렸다가 일어서기
func settle(_ t: Double) {
    let (k, q) = plop(t, at: 0.45)
    draw(Pose.mix(stand, sitting, k), flap: q * 8, phase: -1, amp: 10 * (1 - k) + q * 12, squash: q * 0.13)
}
/// 앉았다가 턱부터 툭 눕기. 거꾸로 재생하면 일어나 앉기
func recline(_ t: Double) {
    let (k, q) = plop(t, at: 0.55)
    draw(Pose.mix(sitting, lying, k), open: max(0, 1 - t * 1.6), flap: q * 10, phase: -1, amp: q * 8, squash: q * 0.12)
}
func held(_ t: Double) {
    let s = wave(t)
    tail(33, 65, lean: -100 + s * 3, curl: 60, phase: t * tau, amp: 16)
    leg(52, 68, swing: 2.5 + s * 2.2, far: true)
    leg(41, 69, swing: s * 2.2)
    body([(43, 61, 13, 13.5), (51, 58, 13.5, 15)], chest: (53, 62, 10, 12))
    at(51, 37.5, rotate: s * 2, scale: 1.16) { drawHead(turn: 0, flap: s * 3) }
    paw(43.5 - s * 0.8, 65); paw(58.5 + s * 0.8, 65)
}

func loop(_ n: Int, _ draw: @escaping (Double) -> Void) -> [() -> Void] { (0..<n).map { i in { draw(Double(i) / Double(n)) } } }
func wave(_ t: Double) -> Double { sin(t * 2 * .pi) }
func part(_ n: Int, _ draw: @escaping (Int) -> Void) -> [() -> Void] { (0..<n).map { i in { draw(i) } } }
var frames = loop(36) { walk($0) }                             // 0-35 걷기
frames += loop(64) { sit($0, turn: 1) }                        // 36-99 옆을 보고 앉기
frames += loop(64) { sit($0, turn: 0) }                        // 100-163 이쪽 보고 앉기
let lids = [0.6, 0, 0, 0, 0.4, 0.8]
frames += part(6) { sit(Double($0) / 64, turn: 1, open: lids[$0]) }   // 164-169 옆모습 깜빡임
frames += part(6) { sit(Double($0) / 64, turn: 0, open: lids[$0]) }   // 170-175 정면 깜빡임
frames += part(8) { sit(Double($0) / 64, turn: 1 - ease(Double($0 + 1) / 9)) }  // 176-183 이쪽으로 고개 돌리기
frames += part(8) { sit(Double($0) / 64, turn: ease(Double($0 + 1) / 9)) }      // 184-191 옆으로 고개 돌리기
frames += loop(16) { sleep($0) }                               // 192-207 잠
frames += loop(12) { held($0) }                                // 208-219 들림
frames += part(8) { settle(Double($0 + 1) / 9) }               // 220-227 앉는 중
frames += part(10) { recline(Double($0 + 1) / 11) }            // 228-237 눕는 중

func render(_ path: String, w: Double, h: Double, k: Double, bg: [CGColor] = [], _ body: () -> Void) {
    g = CGContext(data: nil, width: Int(w * k), height: Int(h * k), bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    g.translateBy(x: 0, y: h * k); g.scaleBy(x: k, y: -k)
    for (i, c) in bg.enumerated() { g.setFillColor(c); g.fill(CGRect(x: 0, y: h * Double(i) / Double(bg.count), width: w, height: h / Double(bg.count))) }
    body()
    try! NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
/// 흰 배경에서도 보이도록 옅은 그림자와 함께 한 칸 그리기
func cell(_ i: Int) {
    g.saveGState(); g.clip(to: CGRect(x: 0, y: 0, width: cellW, height: cellH))
    g.setShadow(offset: .zero, blur: 3, color: rgb(0x3A2A1E, 0.25)); g.beginTransparencyLayer(auxiliaryInfo: nil)
    frames[i](); g.endTransparencyLayer(); g.restoreGState()
}
func sheet() { for i in frames.indices { at(Double(i % cols) * cellW, Double(i / cols) * cellH) { cell(i) } } }
/// 윈도우 아이콘 파일. 작은 크기에서도 보이도록 얼굴만 그리기
func ico(_ path: String) {
    func le(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).map { UInt8(v >> (8 * $0) & 255) } }
    let sizes = [16, 20, 24, 32, 48, 64, 256]
    var head = le(0, 2) + le(1, 2) + le(sizes.count, 2), images: [UInt8] = []
    for n in sizes {
        let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g = c
        let k = Double(n) / 42
        c.translateBy(x: 0, y: Double(n)); c.scaleBy(x: k, y: -k)
        at(21, 24) { drawHead(turn: 0) }
        var data: [UInt8]
        if n == 256 {
            data = [UInt8](NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!)
        } else {
            let px = c.data!.bindMemory(to: UInt8.self, capacity: n * n * 4), mask = (n + 31) / 32 * 4 * n
            data = le(40, 4) + le(n, 4) + le(n * 2, 4) + le(1, 2) + le(32, 2) + le(0, 4) + le(n * n * 4 + mask, 4) + le(0, 16)
            for y in (0..<n).reversed() {
                for x in 0..<n {
                    let o = (y * n + x) * 4, a = Int(px[o + 3])
                    data += [2, 1, 0].map { a == 0 ? 0 : UInt8(min(255, Int(px[o + $0]) * 255 / a)) } + [UInt8(a)]
                }
            }
            data += [UInt8](repeating: 0, count: mask)
        }
        head += [UInt8(n % 256), UInt8(n % 256), 0, 0] + le(1, 2) + le(32, 2) + le(data.count, 4) + le(6 + 16 * sizes.count + images.count, 4)
        images += data
    }
    try! Data(head + images).write(to: URL(fileURLWithPath: path))
}
let out = CommandLine.arguments[1]
ico(out + "/../windows/DogMemo/dog.ico")
for m in Mood.allCases {
    mood = m
    render(out + "/dog-\(m).png", w: cellW * 8, h: cellH * Double(rows), k: scale) { sheet() }
    render(out + "/face-\(m).png", w: 42, h: 42, k: 120 / 42) { at(21, 24) { drawHead(turn: 0) } }
}
mood = .smile
render(out + "/icon.png", w: 96, h: 96, k: 1024 / 96) { at(4, 7) { cell(100) } }
if CommandLine.arguments.count > 2 {
    render(CommandLine.arguments[2], w: cellW * 8, h: cellH * Double(rows), k: 1.4, bg: [rgb(0xF4F4F4)]) { sheet() }
}
if CommandLine.arguments.count > 3 {
    render(CommandLine.arguments[3], w: cellW * 4, h: cellH * 2, k: 4, bg: [rgb(0x23262E), rgb(0xF4F4F4)]) {
        for (n, i) in [0, 44, 108, 192, 12, 171, 208, 146].enumerated() { at(Double(n % 4) * cellW, Double(n / 4) * cellH) { cell(i) } }
    }
}
