import AppKit
import ServiceManagement
import SwiftUI

/// 화면을 돌아다니는 강아지. 이 뷰는 클릭과 끌기만 받고, 그림은 화면 폭의 고정된 창에 표시
final class DogView: NSView {
    var onClick: () -> Void = {}
    var onPickUp: () -> Void = {}
    var onMove: () -> Void = {}
    var onDrop: () -> Void = {}
    var makeMenu: () -> NSMenu = { NSMenu() }
    private var startMouse = NSPoint.zero
    private var startOrigin = NSPoint.zero
    private var dragging = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { "메모 열기" }
    override func accessibilityPerformPress() -> Bool { onClick(); return true }

    let art = CALayer()
    private var frames: [CGImage] = []
    static let faces = [("웃음", "smile"), ("슬픔", "sad"), ("째림", "glare")]
    /// 고른 표정의 faces 순서
    var face = 0 { didSet { loadFrames() } }
    private var frameIndex = 0
    private var mirrored = false
    /// 그림이 놓일 가운데 위치
    private var center = CGPoint.zero

    /// 준비 중이거나 준비한 그림의 표정과 크기
    private var wanted = ""

    /// 그림을 뒤에서 준비하고 끝나면 교체. 준비하는 동안은 이전 그림으로 계속 동작
    func loadFrames() {
        guard let scale = window?.backingScaleFactor else { return }
        let w = Int(bounds.width * scale), h = Int(bounds.height * scale), name = "dog-" + Self.faces[face].1
        let key = "\(name) \(w)"
        guard key != wanted else { return }
        wanted = key
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let made = Self.makeFrames(name, w, h)
            DispatchQueue.main.async {
                guard let self, self.wanted == key, !made.isEmpty else { return }
                self.frames = made
                self.update()
            }
        }
    }

    /// 화면에 나올 크기로 한 장씩 축소. 시트를 통째로 줄이면 열마다 위치가 조금씩 어긋나 앉아 있을 때 좌우로 떨림
    private static func makeFrames(_ name: String, _ w: Int, _ h: Int) -> [CGImage] {
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let sheet = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return [] }
        // 한 장마다 원본을 다시 풀지 않도록 한 번만 풀어 두기
        let line = sheet.width * 4, cellW = sheet.width / 8, cellH = 189
        guard let full = CGContext(data: nil, width: sheet.width, height: sheet.height, bitsPerComponent: 8, bytesPerRow: line, space: space, bitmapInfo: info),
              let from = full.data else { return [] }
        full.draw(sheet, in: CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height))
        return withExtendedLifetime(full) {
            (0..<DogBrain.frameCount).compactMap { i in
                guard let cell = CGContext(data: from + i / 8 * cellH * line + i % 8 * cellW * 4, width: cellW, height: cellH,
                                           bitsPerComponent: 8, bytesPerRow: line, space: space, bitmapInfo: info)?.makeImage(),
                      let one = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: info) else { return nil }
                one.interpolationQuality = .high
                one.draw(cell, in: CGRect(x: 0, y: 0, width: w, height: h))
                return one.makeImage()
            }
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        loadFrames()
    }

    func show(frame: Int, mirrored: Bool, center: CGPoint) {
        guard frame != frameIndex || mirrored != self.mirrored || center != self.center else { return }
        self.center = center
        frameIndex = frame
        self.mirrored = mirrored
        update()
    }

    private func update() {
        guard frames.indices.contains(frameIndex) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        art.bounds = bounds
        art.position = center
        art.contents = frames[frameIndex]
        art.setAffineTransform(CGAffineTransform(scaleX: mirrored ? -1 : 1, y: 1))
        CATransaction.commit()
    }

    override func mouseDown(with event: NSEvent) {
        startMouse = NSEvent.mouseLocation
        startOrigin = window?.frame.origin ?? .zero
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        let now = NSEvent.mouseLocation
        let dx = now.x - startMouse.x, dy = now.y - startMouse.y
        if !dragging && hypot(dx, dy) < 4 { return }
        if !dragging { onPickUp() }
        dragging = true
        window?.setFrameOrigin(NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))
        onMove()
    }

    override func mouseUp(with event: NSEvent) { dragging ? onDrop() : onClick() }

    override func rightMouseDown(with event: NSEvent) {
        NSMenu.popUpContextMenu(makeMenu(), with: event, for: self)
    }
}

/// 메모 창. 다른 앱을 비활성화하지 않고 키 입력을 받는 패널
final class MemoPanel: NSPanel {
    var onEscape: () -> Void = {}
    var onNew: () -> Void = {}
    var onFind: () -> Void = {}
    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        // 한글 조합 중 Esc 는 입력기로 전달
        let composing = (firstResponder as? NSTextView)?.hasMarkedText() ?? false
        if event.type == .keyDown, event.keyCode == 53, !composing {
            onEscape()
            return
        }
        super.sendEvent(event)
    }

    // 메뉴바가 없는 앱의 편집 단축키 처리. 한글 자판에서도 동작하도록 키 코드로 비교
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let responder = firstResponder
        if flags == .command {
            switch event.keyCode {
            case 0: return responder?.tryToPerform(#selector(NSText.selectAll(_:)), with: nil) ?? false
            case 7: return responder?.tryToPerform(#selector(NSText.cut(_:)), with: nil) ?? false
            case 8: return responder?.tryToPerform(#selector(NSText.copy(_:)), with: nil) ?? false
            case 9: return responder?.tryToPerform(#selector(NSTextView.pasteAsPlainText(_:)), with: nil) ?? false
            case 6: responder?.undoManager?.undo(); return true
            case 45: onNew(); return true
            case 3: onFind(); return true
            default: break
            }
        } else if flags == [.command, .shift], event.keyCode == 6 {
            responder?.undoManager?.redo()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = MemoStore()
    private let nav = Navigation()
    private static let widths: [(String, CGFloat)] = [("작게", 64), ("보통", 80), ("크게", 104)]
    private var dogSize: NSSize = {
        let saved = UserDefaults.standard.double(forKey: "dogWidth")
        return AppDelegate.size(width: saved > 0 ? saved : 80)
    }()
    private static func size(width: CGFloat) -> NSSize { NSSize(width: width, height: width * 0.875) }
    private var brain = DogBrain(x: 0, y: 0)
    private var link: CADisplayLink?
    private var activity: NSObjectProtocol?
    private var lastTime = 0.0, pending = 0.0
    private var dog: NSPanel!
    /// 강아지를 그리는 화면 폭의 투명 창. 걷는 동안 움직이지 않고 클릭은 통과
    private var stage: NSPanel!
    private var dogView: DogView!
    private var panel: MemoPanel!
    private var panelMoved = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        makePanel()
        makeDog()
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.removeBlanks()
        store.saveNow()
    }

    private func float(_ window: NSPanel) {
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
    }

    private func makeDog() {
        let area = NSScreen.main?.visibleFrame ?? .zero
        brain = DogBrain(x: area.midX, y: area.minY)
        brain.stayStill = UserDefaults.standard.bool(forKey: "stayStill")
        if brain.stayStill, let saved = UserDefaults.standard.string(forKey: "dogOrigin") {
            let origin = NSPointFromString(saved)
            brain.x = origin.x
            brain.y = origin.y
        }
        dog = NSPanel(contentRect: NSRect(origin: NSPoint(x: brain.x, y: brain.y), size: dogSize),
                      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        float(dog)
        dog.hasShadow = false
        dogView = DogView(frame: NSRect(origin: .zero, size: dogSize))
        dogView.face = min(max(UserDefaults.standard.integer(forKey: "face"), 0), DogView.faces.count - 1)
        dogView.onClick = { [weak self] in self?.toggle() }
        dogView.onPickUp = { [weak self] in self?.brain.pickUp() }
        dogView.onMove = { [weak self] in
            guard let self else { return }
            brain.x = dog.frame.minX
            brain.y = dog.frame.minY
            placePanel()
        }
        dogView.onDrop = { [weak self] in
            self?.brain.drop()
            self?.saveOrigin()
        }
        dogView.makeMenu = { [weak self] in self?.menu() ?? NSMenu() }
        dog.contentView = dogView
        // 보이는 것이 없는 창에서도 클릭 받기
        dog.ignoresMouseEvents = false
        stage = NSPanel(contentRect: NSRect(origin: dog.frame.origin, size: dogSize),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        float(stage)
        stage.hasShadow = false
        stage.ignoresMouseEvents = true
        let floor = NSView(frame: NSRect(origin: .zero, size: dogSize))
        floor.wantsLayer = true
        stage.contentView = floor
        floor.layer?.addSublayer(dogView.art)
        stage.orderFrontRegardless()
        dog.orderFrontRegardless()
        dogView.loadFrames()
        // 뒤에 떠 있어도 움직임이 느려지지 않도록 절전 대상에서 제외. 맥의 잠자기는 허용
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "강아지 움직임")
        // 모니터 주사율에 맞춘 갱신
        let link = dogView.displayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        // 주사율과 상관없이 초당 60번 진행. 절전 뒤에는 건너뛰기
        pending += min(link.timestamp - lastTime, 0.2) * 60
        lastTime = link.timestamp
        let count = Int(max(0, pending + 0.25))
        pending -= Double(count)
        if count > 0 { step(count) }
    }

    private func step(_ count: Int) {
        guard let screen = screen() else { return }
        let area = screen.visibleFrame
        let scale = dog.backingScaleFactor
        brain.pace = DogBrain.pace(width: dogSize.width, scale: scale)
        for _ in 0..<count {
            brain.step(area: area, width: dogSize.width, height: dogSize.height, memoOpen: panel.isVisible)
        }
        let origin = NSPoint(x: (brain.x * scale + 0.001).rounded(.down) / scale, y: (brain.y * scale + 0.001).rounded(.down) / scale)
        // 위아래로 움직이거나 모니터가 바뀔 때만 그리는 창 이동
        let floor = NSRect(x: screen.frame.minX - dogSize.width, y: origin.y, width: screen.frame.width + dogSize.width * 2, height: dogSize.height)
        if stage.frame != floor { stage.setFrame(floor, display: false) }
        dogView.show(frame: brain.frame, mirrored: brain.facingLeft,
                     center: CGPoint(x: brain.x - floor.minX + dogSize.width / 2, y: dogSize.height / 2))
        // 걷거나 떨어질 때만 초당 60번, 앉으면 30번, 자면 10번 갱신
        let rate: Float = brain.state == .walk || brain.state == .fall ? 60 : brain.isAsleep ? 10 : 30
        if link?.preferredFrameRateRange.preferred != rate {
            link?.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        }
        if brain.state != .held, origin != dog.frame.origin {
            dog.setFrameOrigin(origin)
            if panel.isVisible { placePanel() }
        }
    }

    private func saveOrigin() {
        UserDefaults.standard.set(NSStringFromPoint(NSPoint(x: brain.x, y: brain.y)), forKey: "dogOrigin")
    }

    @objc private func changeSize(_ sender: NSMenuItem) {
        dogSize = Self.size(width: CGFloat(sender.tag))
        UserDefaults.standard.set(Double(sender.tag), forKey: "dogWidth")
        dog.setFrame(NSRect(origin: dog.frame.origin, size: dogSize), display: true)
        dogView.loadFrames()
        if panel.isVisible { placePanel() }
    }

    private func changeFace(_ face: Int) {
        dogView.face = face
        UserDefaults.standard.set(face, forKey: "face")
    }
    @objc private func toggleStill() {
        brain.stayStill.toggle()
        UserDefaults.standard.set(brain.stayStill, forKey: "stayStill")
        brain.sitDown()
        saveOrigin()
    }

    private func makePanel() {
        var size = NSSize(width: 320, height: 420)
        if let saved = UserDefaults.standard.string(forKey: "panelSize") { size = NSSizeFromString(saved) }
        panel = MemoPanel(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
        float(panel)
        panel.minSize = NSSize(width: 240, height: 260)
        panel.delegate = self
        panel.onEscape = { [weak self] in self?.goBack() }
        nav.close = { [weak self] in self?.close() }
        nav.moved = { [weak self] in self?.panelMoved = true }
        nav.showSettings = { [weak self] in
            self?.menu().popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
        panel.onFind = { [weak self] in
            guard let self else { return }
            nav.openID = nil
            store.removeBlanks()
            // 목록이 그려진 뒤 검색 칸으로 커서 이동
            DispatchQueue.main.async { self.nav.searchRequest += 1 }
        }
        panel.onNew = { [weak self] in self?.newMemo() }
        let host = NSHostingView(rootView: MemoView(store: store, nav: nav))
        host.sizingOptions = []
        panel.contentView = host
    }

    private func screen() -> NSScreen? {
        let center = NSPoint(x: dog.frame.midX, y: dog.frame.midY)
        return NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main
    }

    /// 강아지 옆 빈 공간이 넓은 쪽에 메모 창 배치
    private func placePanel() {
        // 직접 옮긴 창은 닫을 때까지 그 자리 유지
        guard !panelMoved, let area = screen()?.visibleFrame else { return }
        let size = panel.frame.size
        let onLeft = dog.frame.midX > area.midX
        let x = onLeft ? dog.frame.minX - size.width - 8 : dog.frame.maxX + 8
        let y = min(max(dog.frame.maxY - size.height, area.minY), area.maxY - size.height)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func toggle() { panel.isVisible ? close() : open() }

    private func open(_ id: UUID? = nil) {
        nav.openID = id
        brain.sitDown()
        placePanel()
        panel.makeKeyAndOrderFront(nil)
    }

    private func close() {
        panel.orderOut(nil)
        panelMoved = false
        nav.openID = nil
        nav.query = ""
        store.removeBlanks()
        store.saveNow()
    }

    private func goBack() {
        guard nav.openID != nil else {
            if nav.query.isEmpty { close() } else { nav.query = "" }
            return
        }
        nav.openID = nil
        store.removeBlanks()
    }

    @objc private func newMemo() {
        store.removeBlanks()
        open(store.add())
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        UserDefaults.standard.set(NSStringFromSize(panel.frame.size), forKey: "panelSize")
    }

    private func menu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "새 메모", action: #selector(newMemo), keyEquivalent: "").target = self
        let still = menu.addItem(withTitle: "가만히 있기", action: #selector(toggleStill), keyEquivalent: "")
        still.target = self
        still.state = brain.stayStill ? .on : .off
        menu.addItem(withTitle: "표정", action: nil, keyEquivalent: "").view = FaceRow(
            faces: DogView.faces.map { ($0.0, NSImage(named: "face-" + $0.1)) },
            selected: dogView.face) { [weak self] in self?.changeFace($0) }
        let sizes = NSMenu()
        for (title, width) in Self.widths {
            let item = sizes.addItem(withTitle: title, action: #selector(changeSize), keyEquivalent: "")
            item.target = self
            item.tag = Int(width)
            item.state = dogSize.width == width ? .on : .off
        }
        menu.addItem(withTitle: "크기", action: nil, keyEquivalent: "").submenu = sizes
        let login = menu.addItem(withTitle: "로그인할 때 자동 실행", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
        return menu
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
