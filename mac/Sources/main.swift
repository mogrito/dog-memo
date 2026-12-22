import AppKit
import ServiceManagement
import SwiftUI

/// 화면을 돌아다니는 강아지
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

    private static let sheet: CGImage? = {
        guard let url = Bundle.main.url(forResource: "dog", withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }()
    private var frameIndex = 0
    private var mirrored = false

    func show(frame: Int, mirrored: Bool) {
        guard frame != frameIndex || mirrored != self.mirrored else { return }
        frameIndex = frame
        self.mirrored = mirrored
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext,
              let image = Self.sheet?.cropping(to: CGRect(x: frameIndex % 8 * 288, y: frameIndex / 8 * 252, width: 288, height: 252)) else { return }
        context.interpolationQuality = .high
        if mirrored {
            context.translateBy(x: bounds.width, y: 0)
            context.scaleBy(x: -1, y: 1)
        }
        context.draw(image, in: bounds)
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
    private var timer: Timer?
    private var dog: NSPanel!
    private var dogView: DogView!
    private var panel: MemoPanel!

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
        dog.orderFrontRegardless()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.step() }
        timer.tolerance = 0.005
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func step() {
        guard let area = screen()?.visibleFrame else { return }
        brain.step(area: area, width: dogSize.width, height: dogSize.height, memoOpen: panel.isVisible)
        dogView.show(frame: brain.frame, mirrored: brain.facingLeft)
        let origin = NSPoint(x: brain.x.rounded(), y: brain.y.rounded())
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
        dogView.needsDisplay = true
        if panel.isVisible { placePanel() }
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
        guard let area = screen()?.visibleFrame else { return }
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
