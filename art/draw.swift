import AppKit

// 강아지 그림 생성. 한 칸 96 x 84, 바닥 y = 81, 오른쪽을 보는 옆모습 기준
let cellW = 96.0, cellH = 84.0, scale = 3.0, cols = 8

func rgb(_ hex: Int, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: a)
}
let tan = 0xDDAA6C, tanDark = 0xC18A4F, light = 0xEFCB98, cream = 0xFAE9CF
let ear = 0x8A6447, earTip = 0x5A4335, muzzle = 0x6B5143, ink = 0x231B1A
var g: CGContext!

func at(_ x: Double, _ y: Double, rotate: Double = 0, _ body: () -> Void) {
    g.saveGState(); g.translateBy(x: x, y: y); g.rotate(by: rotate * .pi / 180); body(); g.restoreGState()
}
func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ c: CGColor) {
    g.setFillColor(c); g.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
}
/// 둥근 털 뭉치 모양
func fluff(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, bumps: Int = 13, puff: Double = 0.09) -> CGPath {
    let p = CGMutablePath(), step = 2 * Double.pi / Double(bumps)
    func pt(_ a: Double, _ k: Double) -> CGPoint { CGPoint(x: x + cos(a) * rx * k, y: y + sin(a) * ry * k) }
    p.move(to: pt(0, 1))
    for i in 0..<bumps { p.addQuadCurve(to: pt(Double(i + 1) * step, 1), control: pt((Double(i) + 0.5) * step, 1 + puff * 2)) }
    p.closeSubpath()
    return p
}
/// 위에서 아래로 색이 부드럽게 바뀌는 채우기
func shade(_ path: CGPath, _ top: Int, _ bottom: Int, mid: Double = 0.55) {
    g.saveGState(); g.addPath(path); g.clip()
    let b = path.boundingBox
    let gr = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [rgb(top), rgb(bottom)] as CFArray, locations: [0, min(1, mid + 0.35)])!
    g.drawLinearGradient(gr, start: CGPoint(x: b.midX, y: b.minY), end: CGPoint(x: b.midX, y: b.maxY), options: [.drawsAfterEndLocation])
    g.restoreGState()
}
func line(_ pts: [(Double, Double)], _ w: Double, _ c: CGColor) {
    g.setStrokeColor(c); g.setLineWidth(w); g.setLineCap(.round); g.setLineJoin(.round)
    g.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
    if pts.count == 3 { g.addQuadCurve(to: CGPoint(x: pts[2].0, y: pts[2].1), control: CGPoint(x: pts[1].0, y: pts[1].1)) }
    else { pts.dropFirst().forEach { g.addLine(to: CGPoint(x: $0.0, y: $0.1)) } }
    g.strokePath()
}
/// 끝이 둥근 귀. 원점은 귀 뿌리 가운데
func earShape(_ w: Double, _ h: Double, inner: Bool) {
    func shape(_ k: Double) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -w * k, y: 3))
        p.addQuadCurve(to: CGPoint(x: -1.6 * k, y: -h * k), control: CGPoint(x: -w * 0.95 * k, y: -h * 0.6 * k))
        p.addQuadCurve(to: CGPoint(x: 1.6 * k, y: -h * k), control: CGPoint(x: 0, y: -h * k - 1.6))
        p.addQuadCurve(to: CGPoint(x: w * k, y: 3), control: CGPoint(x: w * 0.95 * k, y: -h * 0.6 * k))
        p.closeSubpath()
        return p
    }
    shade(shape(1), earTip, tan, mid: 0.5)
    if inner { g.saveGState(); g.translateBy(x: 0, y: 1.5); shade(shape(0.58), ear, light, mid: 0.6); g.restoreGState() }
}
func eye(_ x: Double, _ y: Double, open: Bool, r: Double = 2.5) {
    if open {
        oval(x, y, r, r * 1.12, rgb(ink)); oval(x + r * 0.3, y - r * 0.42, r * 0.36, r * 0.36, rgb(0xFFFFFF))
    } else { line([(x - r, y), (x, y + r * 0.9), (x + r, y)], 1.3, rgb(ink)) }
}

/// 겹겹이 난 털결
func tufts(_ list: [(Double, Double, Double)], _ c: CGColor, w: Double = 1.1) {
    for (x, y, r) in list { line([(x - r, y - r * 0.35), (x - r * 0.1, y + r * 0.75), (x + r, y - r * 0.1)], w, c) }
}
/// 두 겹 갈기
func mane(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) {
    shade(fluff(x, y, rx, ry, bumps: 15, puff: 0.075), light, 0xF6DDB4)
    shade(fluff(x + 1, y + 1.5, rx * 0.72, ry * 0.74, bumps: 12, puff: 0.08), 0xF6DDB4, cream)
    tufts([(x - rx * 0.62, y + 1, 2.6), (x - rx * 0.3, y + ry * 0.55, 2.6), (x + rx * 0.35, y + ry * 0.5, 2.4)], rgb(tan, 0.4))
}
/// 옆얼굴. 원점은 머리 가운데
func profile(open: Bool = true) {
    at(5, -9, rotate: 24) { earShape(5, 8.5, inner: false) }
    // 짧고 뭉툭한 주둥이
    let snout = CGMutablePath()
    snout.move(to: CGPoint(x: 7, y: -1))
    snout.addQuadCurve(to: CGPoint(x: 14.4, y: 3), control: CGPoint(x: 11.5, y: 0.3))
    snout.addQuadCurve(to: CGPoint(x: 13.2, y: 9), control: CGPoint(x: 16.2, y: 7))
    snout.addQuadCurve(to: CGPoint(x: 4, y: 11), control: CGPoint(x: 10, y: 12))
    snout.closeSubpath()
    shade(snout, 0x8C6A50, muzzle, mid: 0.3)
    // 귀를 반쯤 덮는 동그란 머리털
    at(-4.5, -8.5, rotate: -16) { earShape(6, 10, inner: true) }
    shade(fluff(-0.5, 0, 13.2, 12.6, bumps: 17, puff: 0.055), tan, light, mid: 0.6)
    oval(9, 5.4, 3.8, 3.6, rgb(muzzle, 0.35))
    line([(13.6, 7.2), (10.6, 9.3), (8, 6.4)], 1, rgb(ink, 0.8))
    oval(14.4, 3.1, 2.1, 1.8, rgb(ink)); oval(14.7, 2.4, 0.7, 0.45, rgb(0xFFFFFF, 0.6))
    shade(fluff(-5.5, 6, 9, 8.5, bumps: 12, puff: 0.08), light, cream)
    tufts([(-8, 5, 2.2), (-4, 9, 2.2)], rgb(tan, 0.4), w: 0.9)
    oval(6.6, -5.4, 2, 0.9, rgb(cream, 0.8))
    eye(6.6, -0.6, open: open, r: 2.6)
}
/// 이쪽을 보는 얼굴
func front(open: Bool = true) {
    at(-8.6, -7.5, rotate: -28) { earShape(5.8, 9.5, inner: true) }
    at(8.6, -7.5, rotate: 28) { earShape(5.8, 9.5, inner: true) }
    for s in [-1.0, 1.0] { shade(fluff(s * 9.5, 4.5, 9, 9.5, bumps: 12, puff: 0.08), light, cream) }
    shade(fluff(0, -0.5, 14, 12, bumps: 17, puff: 0.05), tan, light, mid: 0.65)
    tufts([(-12.5, 7, 2.2), (12.5, 7, 2.2), (0, -8.5, 2)], rgb(tanDark, 0.3), w: 0.9)
    oval(0, 5.8, 5.2, 4.2, rgb(muzzle, 0.8)); oval(-2.5, 5.4, 2.4, 1.9, rgb(0xB59A84, 0.7)); oval(2.5, 5.4, 2.4, 1.9, rgb(0xB59A84, 0.7))
    line([(-3, 7.2), (-1.4, 8.8), (0, 7.2)], 0.95, rgb(ink, 0.85)); line([(0, 7.2), (1.4, 8.8), (3, 7.2)], 0.95, rgb(ink, 0.85))
    oval(0, 3.4, 2.2, 1.7, rgb(ink)); oval(-0.5, 2.8, 0.7, 0.4, rgb(0xFFFFFF, 0.6))
    for s in [-1.0, 1.0] { oval(s * 5.8, -5.2, 1.9, 0.85, rgb(cream, 0.8)); eye(s * 6, -0.4, open: open, r: 2.6) }
}
/// 부채처럼 퍼진 꼬리
func tail(_ x: Double, _ y: Double, _ angle: Double) {
    at(x, y, rotate: angle) {
        shade(fluff(0, -10, 13, 13, bumps: 14, puff: 0.09), light, tan, mid: 0.7)
        shade(fluff(0, -11.5, 8.5, 8.5, bumps: 11, puff: 0.09), cream, light)
        tufts([(-4, -12, 2.4), (3, -8, 2.4)], rgb(tan, 0.4))
    }
}
func leg(_ x: Double, _ y: Double, swing: Double, lift: Double, far: Bool, bottom: Double = 78) {
    let fx = x + swing, fy = bottom - lift
    line([(x, y), (x + swing * 0.2 + (lift > 0 ? 1.5 : 0), (y + fy) / 2), (fx, fy - 1)], 7.5, rgb(far ? tanDark : tan))
    oval(fx + 1, fy, 4.5, 3, rgb(far ? light : cream))
}
func trunk(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) {
    shade(fluff(x, y, rx, ry, bumps: 18, puff: 0.06), 0xCD975A, light, mid: 0.6)
    tufts([(x - rx * 0.55, y + 1, 2.8), (x - rx * 0.2, y + ry * 0.5, 2.8), (x - rx * 0.65, y + ry * 0.5, 2.4)], rgb(tanDark, 0.35))
}
func walk(_ i: Int) {
    let p = Double(i) / 8 * 2 * .pi, bob = -abs(sin(p)) * 1.2
    func step(_ o: Double) -> (Double, Double) { (sin(p + o) * 4, max(0, cos(p + o)) * 2.6) }
    let a = step(0), b = step(.pi)
    leg(36, 70, swing: b.0, lift: b.1, far: true); leg(56, 70, swing: a.0, lift: a.1, far: true)
    leg(31, 70, swing: a.0, lift: a.1, far: false); leg(51, 70, swing: b.0, lift: b.1, far: false)
    trunk(41, 57 + bob, 21, 17.5)
    tail(25, 46 + bob, -6 + sin(p * 2) * 6)
    mane(55, 54 + bob, 15.5, 17.5)
    at(63, 36 + bob * 0.6, rotate: sin(p * 2) * 1.5) { g.scaleBy(x: 1.25, y: 1.25); profile() }
}
func sit(_ wag: Double, facing: Bool, open: Bool = true) {
    tail(27, 70, -42 + wag * 11)
    leg(56, 69, swing: 1, lift: 0, far: true)
    trunk(42, 62, 19, 17.5)
    oval(40, 78.4, 6, 2.8, rgb(cream))
    leg(50, 69, swing: 1, lift: 0, far: false)
    mane(51, 57, 16, 17)
    at(facing ? 52 : 57, 36) { g.scaleBy(x: 1.25, y: 1.25); facing ? front(open: open) : profile(open: open) }
}
func sleep(_ breath: Double) {
    trunk(40, 65.5 - breath, 24, 15 + breath)
    oval(68, 79, 8, 2.6, rgb(cream))
    at(22, 77, rotate: 40) { g.scaleBy(x: 0.9, y: 0.9); tail(0, 0, 0) }
    mane(55, 67 - breath * 0.3, 13, 13)
    at(64, 64 - breath * 0.3, rotate: 6) { g.scaleBy(x: 1.2, y: 1.2); profile(open: false) }
}
func held(_ s: Double) {
    tail(33, 62, -62 + s * 9)
    leg(56, 64, swing: 3 + s * 2, lift: 0, far: true, bottom: 74); leg(47, 69, swing: 3 + s * 2, lift: 0, far: true)
    trunk(44, 58, 16.5, 17)
    leg(38, 70, swing: 2 - s * 2, lift: 0, far: false); leg(50, 64, swing: 2 - s * 2, lift: 0, far: false, bottom: 74)
    mane(51, 54, 15.5, 14)
    at(52, 34) { g.scaleBy(x: 1.25, y: 1.25); front() }
}

var frames: [() -> Void] = (0..<8).map { i in { walk(i) } }                         // 0-7 걷기
let wags = [0.0, 1, 0, -1]
frames += wags.map { w in { sit(w, facing: false) } }                               // 8-11 옆을 보고 앉기
frames.append { sit(0, facing: false, open: false) }                                // 12 깜빡임
frames += wags.map { w in { sit(w, facing: true) } }                                // 13-16 이쪽 보기
frames.append { sit(0, facing: true, open: false) }                                 // 17 깜빡임
frames += [0.0, 0.7, 1.4, 0.7].map { b in { sleep(b) } }                            // 18-21 잠
frames += [-1.0, 1.0].map { s in { held(s) } }                                      // 22-23 들림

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
    g.setShadow(offset: .zero, blur: 4, color: rgb(0x3A2A1E, 0.45)); g.beginTransparencyLayer(auxiliaryInfo: nil)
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
        at(21, 23) { front() }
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
render(out + "/dog.png", w: cellW * 8, h: cellH * 3, k: scale) { sheet() }
render(out + "/icon.png", w: 96, h: 96, k: 1024 / 96) { at(4, 7) { cell(13) } }
if CommandLine.arguments.count > 2 {
    render(CommandLine.arguments[2], w: cellW * 8, h: cellH * 3, k: 2, bg: [rgb(0xFFFFFF), rgb(0xDCE6EE), rgb(0x2B2B30)]) { sheet() }
}
