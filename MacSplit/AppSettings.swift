import Foundation
import Combine
import AppKit

/// User settings, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    @Published var columns: Int { didSet { d.set(columns, forKey: "columns") } }
    @Published var rows: Int { didSet { d.set(rows, forKey: "rows") } }

    /// Per-monitor grid overrides: stable display UUID -> [columns, rows]. Monitors without an entry use columns/rows above.
    @Published var screenGrids: [String: [Int]] { didSet { d.set(screenGrids, forKey: "screenGrids") } }

    /// Remembered display names, so saved monitors can be listed while disconnected.
    @Published var screenNames: [String: String] { didSet { d.set(screenNames, forKey: "screenNames") } }

    static func id(of screen: NSScreen) -> String {
        guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return "unknown" }
        let displayID = CGDirectDisplayID(num.uint32Value)
        if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
           let str = CFUUIDCreateString(nil, uuid) as String? { return str }
        return "display-\(displayID)"
    }

    static func label(of screen: NSScreen) -> String {
        "\(screen.localizedName) (\(Int(screen.frame.width))×\(Int(screen.frame.height)))"
    }

    func grid(forID id: String) -> (columns: Int, rows: Int) {
        if let g = screenGrids[id], g.count == 2 { return (g[0], g[1]) }
        return (columns, rows)
    }
    func grid(for screen: NSScreen) -> (columns: Int, rows: Int) { grid(forID: Self.id(of: screen)) }
    func setGrid(forID id: String, columns c: Int, rows r: Int, name: String? = nil) {
        screenGrids[id] = [c, r]
        if let name { screenNames[id] = name }
    }
    func clearGrid(forID id: String) { screenGrids[id] = nil; screenNames[id] = nil }

    /// Overlay color as hex "RRGGBB" and opacity (0.1...1) of the grid cells.
    @Published var overlayColorHex: String { didSet { d.set(overlayColorHex, forKey: "overlayColorHex") } }
    @Published var overlayOpacity: Double { didSet { d.set(overlayOpacity, forKey: "overlayOpacity") } }

    static let colorPresets: [(name: String, hex: String)] = [
        ("Gray", "8E8E93"), ("Blue", "0A84FF"), ("Purple", "BF5AF2"), ("Pink", "FF375F"), ("Red", "FF453A"),
        ("Orange", "FF9F0A"), ("Green", "30D158"), ("Teal", "40C8E0"), ("White", "FFFFFF"),
    ]

    var overlayColor: NSColor { NSColor(hex: overlayColorHex) ?? .systemGray }

    @Published var hotKeyCode: Int { didSet { d.set(hotKeyCode, forKey: "hotKeyCode"); HotKeyManager.shared.register(self) } }
    @Published var hotKeyModifiers: Int { didSet { d.set(hotKeyModifiers, forKey: "hotKeyModifiers"); HotKeyManager.shared.register(self) } }
    @Published var hotKeyLabel: String { didSet { d.set(hotKeyLabel, forKey: "hotKeyLabel") } }

    private static let defaultValues: [String: Any] = [
        "columns": 2, "rows": 2,
        "hotKeyCode": 5,                // G
        "hotKeyModifiers": 4096 | 2048, // control + option
        "hotKeyLabel": "⌃⌥G",
        "overlayColorHex": "8E8E93", "overlayOpacity": 0.35,
    ]

    /// Back to factory defaults: grid, per-monitor grids and remembered names, color, opacity, shortcut.
    func resetAll() {
        let v = Self.defaultValues
        columns = v["columns"] as! Int
        rows = v["rows"] as! Int
        screenGrids = [:]
        screenNames = [:]
        overlayColorHex = v["overlayColorHex"] as! String
        overlayOpacity = v["overlayOpacity"] as! Double
        hotKeyLabel = v["hotKeyLabel"] as! String
        hotKeyModifiers = v["hotKeyModifiers"] as! Int
        hotKeyCode = v["hotKeyCode"] as! Int          // last: re-registers the hotkey
        // The assignments above wrote the defaults to disk; remove the keys so nothing stays stored.
        for key in v.keys + ["screenGrids", "screenNames"] { d.removeObject(forKey: key) }
    }

    private init() {
        d.register(defaults: Self.defaultValues)
        screenNames = d.dictionary(forKey: "screenNames") as? [String: String] ?? [:]
        screenGrids = d.dictionary(forKey: "screenGrids") as? [String: [Int]] ?? [:]
        overlayColorHex = d.string(forKey: "overlayColorHex") ?? "8E8E93"
        overlayOpacity = d.double(forKey: "overlayOpacity")
        columns = d.integer(forKey: "columns")
        rows = d.integer(forKey: "rows")
        hotKeyCode = d.integer(forKey: "hotKeyCode")
        hotKeyModifiers = d.integer(forKey: "hotKeyModifiers")
        hotKeyLabel = d.string(forKey: "hotKeyLabel") ?? "⌃⌥G"
    }
}

extension NSColor {
    convenience init?(hex: String) {
        guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
