//
//  MacSplitApp.swift
//  MacSplit
//
//  Created by Marco Brandt on 16.12.26.
//

import SwiftUI

@main
struct MacSplitApp: App {
    init() {
        HotKeyManager.shared.onTrigger = { OverlayController.shared.toggle() }
        HotKeyManager.shared.register(AppSettings.shared)
    }

    var body: some Scene {
        MenuBarExtra("MacSplit", systemImage: "rectangle.split.2x2") {
            MenuView()
        }
        .menuBarExtraStyle(.window)
    }
}
