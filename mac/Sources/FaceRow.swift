import AppKit

/// 설정 메뉴의 표정 고르기 줄. 정면 얼굴을 나란히 표시
final class FaceRow: NSView {
    private let onPick: (Int) -> Void

    init(faces: [(name: String, image: NSImage?)], selected: Int, onPick: @escaping (Int) -> Void) {
        self.onPick = onPick
        super.init(frame: NSRect(x: 0, y: 0, width: 258, height: 74))
        autoresizingMask = .width
        let label = NSTextField(labelWithString: "표정")
        label.font = .menuFont(ofSize: 0)
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: 24, y: (74 - label.frame.height) / 2))
        addSubview(label)
        for (i, face) in faces.enumerated() {
            let button = NSButton(frame: NSRect(x: 66 + i * 62, y: 3, width: 58, height: 68))
            button.image = face.image
            button.image?.size = NSSize(width: 46, height: 46)
            button.isBordered = false
            button.imagePosition = .imageAbove
            button.title = face.name
            button.font = .menuFont(ofSize: 11)
            button.tag = i
            button.target = self
            button.action = #selector(pick)
            button.wantsLayer = true
            button.layer?.cornerRadius = 9
            if i == selected {
                button.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.25).cgColor
                button.layer?.borderColor = NSColor.controlAccentColor.cgColor
                button.layer?.borderWidth = 2
            }
            addSubview(button)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func pick(_ sender: NSButton) {
        enclosingMenuItem?.menu?.cancelTracking()
        onPick(sender.tag)
    }
}
