import AppKit

/// Shows a grid overlay on the screen under the mouse; the user picks cells; the previously focused window is snapped there.
final class OverlayController {
    static let shared = OverlayController()
    private var panel: OverlayPanel?
    private var targetWindow: AXUIElement?

    func toggle() {
        if panel != nil { close() } else { show() }
    }

    func show() {
        guard panel == nil else { return }
        NSLog("MacSplit: hotkey fired, trusted=%d", WindowManager.isTrusted() ? 1 : 0)
        guard WindowManager.isTrusted(prompt: true),
              let screen = WindowManager.screenUnderMouse(),
              let window = WindowManager.windowUnderMouse() ?? WindowManager.focusedWindow()
        else { NSSound.beep(); return }

        targetWindow = window
        let area = screen.visibleFrame
        let s = AppSettings.shared
        let (cols, rows) = s.grid(for: screen)
        let view = GridView(frame: NSRect(origin: .zero, size: area.size), columns: cols, rows: rows,
                            color: s.overlayColor, opacity: CGFloat(s.overlayOpacity))
        view.onSelect = { [weak self] c1, r1, c2, r2 in self?.commit(area: area, cols: cols, rows: rows, c1: c1, r1: r1, c2: c2, r2: r2) }
        view.onCancel = { [weak self] in self?.close() }

        let p = OverlayPanel(contentRect: area, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .screenSaver
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = view
        p.setFrame(area, display: true)
        p.makeKeyAndOrderFront(nil)
        p.makeFirstResponder(view)
        panel = p
    }

    func close() {
        panel?.orderOut(nil)
        panel = nil
    }

    private func commit(area: NSRect, cols: Int, rows: Int, c1: Int, r1: Int, c2: Int, r2: Int) {
        let window = targetWindow
        close()
        guard let window else { return }
        let cw = area.width / CGFloat(cols), rh = area.height / CGFloat(rows)
        let rect = CGRect(x: area.minX + CGFloat(c1) * cw,
                          y: area.maxY - CGFloat(r2 + 1) * rh,   // row 0 is the top row
                          width: CGFloat(c2 - c1 + 1) * cw,
                          height: CGFloat(r2 - r1 + 1) * rh)
        WindowManager.setFrame(of: window, to: rect)
    }
}

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class GridView: NSView {
    let columns: Int, rows: Int
    let color: NSColor, opacity: CGFloat
    var onSelect: ((Int, Int, Int, Int) -> Void)?
    var onCancel: (() -> Void)?
    private var start: (c: Int, r: Int)?
    private var current: (c: Int, r: Int)?

    init(frame: NSRect, columns: Int, rows: Int, color: NSColor, opacity: CGFloat) {
        self.columns = max(1, columns); self.rows = max(1, rows)
        self.color = color; self.opacity = min(1, max(0.05, opacity))
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }   // row 0 at the top
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func cell(at event: NSEvent) -> (c: Int, r: Int) {
        let p = convert(event.locationInWindow, from: nil)
        let c = min(columns - 1, max(0, Int(p.x / (bounds.width / CGFloat(columns)))))
        let r = min(rows - 1, max(0, Int(p.y / (bounds.height / CGFloat(rows)))))
        return (c, r)
    }

    override func mouseMoved(with event: NSEvent) { if start == nil { current = cell(at: event); needsDisplay = true } }
    override func mouseDown(with event: NSEvent) { start = cell(at: event); current = start; needsDisplay = true }
    override func mouseDragged(with event: NSEvent) { current = cell(at: event); needsDisplay = true }
    override func mouseUp(with event: NSEvent) {
        guard let s = start else { return }
        let e = cell(at: event)
        onSelect?(min(s.c, e.c), min(s.r, e.r), max(s.c, e.c), max(s.r, e.r))
    }
    override func rightMouseDown(with event: NSEvent) { onCancel?() }
    override func keyDown(with event: NSEvent) { if event.keyCode == 53 { onCancel?() } else { super.keyDown(with: event) } }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.25).setFill()
        bounds.fill()

        let cw = bounds.width / CGFloat(columns), rh = bounds.height / CGFloat(rows)
        var sel: (c1: Int, r1: Int, c2: Int, r2: Int)?
        if let s = start, let c = current {
            sel = (min(s.c, c.c), min(s.r, c.r), max(s.c, c.c), max(s.r, c.r))
        } else if let c = current {
            sel = (c.c, c.r, c.c, c.r)
        }

        for r in 0..<rows {
            for c in 0..<columns {
                let rect = NSRect(x: CGFloat(c) * cw, y: CGFloat(r) * rh, width: cw, height: rh).insetBy(dx: 4, dy: 4)
                let path = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
                let selected = sel.map { c >= $0.c1 && c <= $0.c2 && r >= $0.r1 && r <= $0.r2 } ?? false
                color.withAlphaComponent(selected ? min(1, opacity + 0.35) : opacity).setFill()
                path.fill()
                color.withAlphaComponent(selected ? 1 : min(1, opacity + 0.3)).setStroke()
                path.lineWidth = 2
                path.stroke()
            }
        }
    }
}
