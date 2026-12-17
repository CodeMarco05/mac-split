import SwiftUI
import Carbon.HIToolbox

struct MenuView: View {
    @ObservedObject var settings = AppSettings.shared
    @State private var trusted = WindowManager.isTrusted()
    @State private var screens = NSScreen.screens
    @State private var target = MenuView.defaultTarget

    private static let defaultTarget = "default"

    private var grid: (columns: Int, rows: Int) {
        target == Self.defaultTarget ? (settings.columns, settings.rows) : settings.grid(forID: target)
    }
    private func setGrid(_ c: Int, _ r: Int) {
        if target == Self.defaultTarget { settings.columns = c; settings.rows = r }
        else {
            let name = screens.first { AppSettings.id(of: $0) == target }.map(AppSettings.label(of:))
            settings.setGrid(forID: target, columns: c, rows: r, name: name)
        }
    }
    private var columnsBinding: Binding<Int> { Binding(get: { grid.columns }, set: { setGrid($0, grid.rows) }) }
    private var rowsBinding: Binding<Int> { Binding(get: { grid.rows }, set: { setGrid(grid.columns, $0) }) }

    private func confirmReset() {
        let alert = NSAlert()
        alert.messageText = "Reset all settings?"
        alert.informativeText = "This restores the default grid, color, opacity and shortcut, and deletes all per-monitor grids, including those of monitors that are not connected."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            settings.resetAll()
            target = Self.defaultTarget
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MacSplit").font(.headline)

            if !trusted {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Accessibility access needed", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Button("Grant access…") { trusted = WindowManager.isTrusted(prompt: true) }
                    Button("Re-check") { trusted = WindowManager.isTrusted() }
                }
            }

            GroupBox("Tiles") {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Monitor", selection: $target) {
                        Text("Default (all monitors)").tag(Self.defaultTarget)
                        ForEach(Array(screens.enumerated()), id: \.offset) { _, screen in
                            let id = AppSettings.id(of: screen)
                            Text(AppSettings.label(of: screen) + (settings.screenGrids[id] != nil ? " •" : ""))
                                .tag(id)
                        }
                    }
                    Stepper("Columns: \(grid.columns)", value: columnsBinding, in: 1...12)
                    Stepper("Rows: \(grid.rows)", value: rowsBinding, in: 1...12)
                    HStack {
                        ForEach([(2, 1), (2, 2), (3, 2), (3, 3), (4, 2)], id: \.0) { c, r in
                            Button("\(c)×\(r)") { setGrid(c, r) }
                        }
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                    if target != Self.defaultTarget, settings.screenGrids[target] != nil {
                        Button("Use default for this monitor") { settings.clearGrid(forID: target) }
                            .controlSize(.small)
                    }
                    Text("Monitors with • have their own grid. The others use the default. Grids are remembered per monitor, also while it is unplugged.")
                        .font(.caption).foregroundStyle(.secondary)

                    let connected = Set(screens.map(AppSettings.id(of:)))
                    let offline = settings.screenGrids.keys.filter { !connected.contains($0) }.sorted()
                    if !offline.isEmpty {
                        Divider()
                        Text("Saved, not connected").font(.caption).foregroundStyle(.secondary)
                        ForEach(offline, id: \.self) { id in
                            let g = settings.grid(forID: id)
                            HStack {
                                Text("\(settings.screenNames[id] ?? "Unknown monitor") — \(g.columns)×\(g.rows)")
                                    .font(.caption).lineLimit(1)
                                Spacer()
                                Button("Forget") { settings.clearGrid(forID: id) }.controlSize(.mini)
                            }
                        }
                    }
                }
                .padding(4)
            }

            GroupBox("Overlay") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(AppSettings.colorPresets, id: \.hex) { preset in
                            let color = Color(nsColor: NSColor(hex: preset.hex) ?? .systemBlue)
                            Circle().fill(color)
                                .frame(width: 20, height: 20)
                                .overlay(Circle().stroke(Color.primary.opacity(0.35), lineWidth: 1))
                                .overlay(Circle().stroke(Color.primary, lineWidth: 2).padding(-3)
                                    .opacity(settings.overlayColorHex == preset.hex ? 1 : 0))
                                .onTapGesture { settings.overlayColorHex = preset.hex }
                                .help(preset.name)
                        }
                    }
                    HStack {
                        Text("Opacity")
                        Slider(value: $settings.overlayOpacity, in: 0.1...0.9)
                        Text("\(Int(settings.overlayOpacity * 100))%").monospacedDigit().frame(width: 40, alignment: .trailing)
                    }
                }
                .padding(4)
            }

            HStack {
                Text("Shortcut")
                Spacer()
                HotKeyRecorder()
            }

            Button("Show overlay now") {
                // Menu window is key now; the overlay needs the previously active app, so hide ours first.
                NSApp.hide(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { OverlayController.shared.show() }
            }
            .disabled(!trusted)

            Divider()
            Button("Quit MacSplit") { NSApplication.shared.terminate(nil) }

            Divider()
            Button { confirmReset() } label: {
                Text("Reset entire app (all settings & presets)…")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(width: 280)
        .onAppear {
            trusted = WindowManager.isTrusted()
            screens = NSScreen.screens
            // Start on the monitor the popup is on, so the common case is one click.
            if let current = NSScreen.main { target = AppSettings.id(of: current) }
        }
    }
}

/// Click, then press a modifier+key combination. Esc cancels.
struct HotKeyRecorder: View {
    @ObservedObject var settings = AppSettings.shared
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button(recording ? "Press shortcut…" : settings.hotKeyLabel) {
            recording ? stop() : start()
        }
        .frame(minWidth: 110)
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { stop(); return nil } // Esc
            let f = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            var carbon = 0
            var label = ""
            if f.contains(.control) { carbon |= controlKey; label += "⌃" }
            if f.contains(.option)  { carbon |= optionKey;  label += "⌥" }
            if f.contains(.shift)   { carbon |= shiftKey;   label += "⇧" }
            if f.contains(.command) { carbon |= cmdKey;     label += "⌘" }
            guard carbon != 0 else { NSSound.beep(); return nil } // require a modifier

            switch Int(event.keyCode) {
            case kVK_Space: label += "Space"
            case kVK_Return: label += "↩"
            case kVK_Tab: label += "⇥"
            default: label += (event.charactersIgnoringModifiers ?? "?").uppercased()
            }
            settings.hotKeyLabel = label
            settings.hotKeyModifiers = carbon
            settings.hotKeyCode = Int(event.keyCode)
            stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
    }
}
