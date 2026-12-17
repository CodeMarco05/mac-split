import AppKit
import ApplicationServices

enum WindowManager {
    /// True if the app has Accessibility permission. Pass prompt: true to show the system dialog.
    static func isTrusted(prompt: Bool = false) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    /// The screen currently containing the mouse cursor.
    static func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }

    /// The window directly under the mouse cursor (any app), or nil.
    static func windowUnderMouse() -> AXUIElement? {
        if let w = windowUnderMouseViaWindowList() { NSLog("MacSplit: target via window list"); return w }
        if let w = windowUnderMouseViaHitTest() { NSLog("MacSplit: target via AX hit-test"); return w }
        NSLog("MacSplit: no window under mouse found")
        return nil
    }

    /// Frontmost on-screen normal window containing the mouse (front-to-back list), matched to its AX window by frame.
    private static func windowUnderMouseViaWindowList() -> AXUIElement? {
        let mouse = NSEvent.mouseLocation
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let point = CGPoint(x: mouse.x, y: primaryHeight - mouse.y)   // CG/AX: top-left origin
        let me = ProcessInfo.processInfo.processIdentifier

        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }

        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let dict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dict),
                  bounds.width > 40, bounds.height > 40,
                  bounds.contains(point)
            else { continue }

            // First hit is the topmost window under the cursor. Find its AX counterpart.
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXWindowsAttribute as CFString, &value) == .success,
                  let windows = value as? [AXUIElement] else { return nil }
            return windows.min { distance(frame(of: $0), bounds) < distance(frame(of: $1), bounds) }
        }
        return nil
    }

    private static func frame(of window: AXUIElement) -> CGRect {
        var pos = CGPoint.zero, size = CGSize.zero
        var v: CFTypeRef?
        if AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &v) == .success, let v { AXValueGetValue(v as! AXValue, .cgPoint, &pos) }
        if AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &v) == .success, let v { AXValueGetValue(v as! AXValue, .cgSize, &size) }
        return CGRect(origin: pos, size: size)
    }

    private static func distance(_ a: CGRect, _ b: CGRect) -> CGFloat {
        abs(a.minX - b.minX) + abs(a.minY - b.minY) + abs(a.width - b.width) + abs(a.height - b.height)
    }

    private static func windowUnderMouseViaHitTest() -> AXUIElement? {
        let mouse = NSEvent.mouseLocation
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var element: AXUIElement?
        let err = AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(),
                                                   Float(mouse.x), Float(primaryHeight - mouse.y), &element)
        guard err == .success, let element else { return nil }

        // Walk up to the containing window.
        var window: AXUIElement?
        if role(of: element) == kAXWindowRole as String {
            window = element
        } else {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &value) == .success, let v = value {
                window = (v as! AXUIElement)
            }
        }
        guard let window else { return nil }

        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        return window
    }

    /// Fallback: the focused window of the frontmost app (other than us).
    static func focusedWindow() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(app.processIdentifier),
                                            kAXFocusedWindowAttribute as CFString, &value) == .success,
              let v = value else { return nil }
        return (v as! AXUIElement)
    }

    private static func role(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    /// `rect` is in Cocoa screen coordinates (origin bottom-left). Also brings the window to the front.
    @discardableResult
    static func setFrame(of axWindow: AXUIElement, to rect: CGRect) -> Bool {
        // Cocoa: origin bottom-left of primary screen. AX: origin top-left of primary screen.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var position = CGPoint(x: rect.minX, y: primaryHeight - rect.maxY)
        var size = rect.size

        // size -> position -> size: some apps clamp size when moved across screens.
        set(axWindow, kAXSizeAttribute, &size, .cgSize)
        set(axWindow, kAXPositionAttribute, &position, .cgPoint)
        set(axWindow, kAXSizeAttribute, &size, .cgSize)
        AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)
        return true
    }

    private static func set<T>(_ window: AXUIElement, _ attr: String, _ value: inout T, _ type: AXValueType) {
        guard let axValue = AXValueCreate(type, &value) else { return }
        AXUIElementSetAttributeValue(window, attr as CFString, axValue)
    }
}
