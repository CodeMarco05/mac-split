# MacSplit

A small macOS menu bar app for tiling windows on a grid, inspired by [gTile](https://github.com/gTile/gTile) for GNOME.

Press a global shortcut and a grid overlay appears on the screen your mouse is on. Click a cell, or drag across several, and the window under your mouse cursor snaps to that area. The window does not need to be focused.

## Features

- Global shortcut (default `⌃⌥G`) that you can change in the app
- Grid overlay on the screen under the mouse pointer
- Tiles the window under the cursor, not just the focused window
- Different grid sizes per monitor, remembered by display, also while a monitor is unplugged
- Configurable overlay color and opacity
- Menu bar only, no Dock icon
- One button to reset the whole app

## Usage

1. Start MacSplit. An icon appears in the menu bar.
2. Click it, choose **Grant access…** and turn MacSplit on under System Settings → Privacy & Security → Accessibility. Restart the app once afterwards.
3. Hover over any window and press the shortcut.
4. Click a cell, or click and drag over several cells. Esc or right-click cancels.

Use the menu bar popup to set columns and rows (default and per monitor), the overlay color and opacity, and the shortcut.

## Requirements

- macOS 15.5 or later
- Xcode to build it
- Accessibility permission (needed to move and resize other apps' windows)

## Build

```sh
xcodebuild -project MacSplit.xcodeproj -scheme MacSplit -configuration Release -derivedDataPath build build
```

The app is in `build/Build/Products/Release/MacSplit.app`. Copy it to `/Applications`.

In Xcode, set your own team under Signing & Capabilities. The Accessibility permission is tied to the app's signature, so a stable signing identity means you don't have to grant it again after every build. An ad-hoc signature changes with each build and breaks the permission.

## How it works

- `HotKeyManager.swift`: global hotkey through Carbon `RegisterEventHotKey`
- `OverlayController.swift`: borderless panel with the grid, and the selection logic
- `WindowManager.swift`: finds the window under the mouse and moves it through the Accessibility API (`AXUIElement`)
- `AppSettings.swift`: settings stored in `UserDefaults`
- `MenuView.swift`: the menu bar popup

The app runs without the App Sandbox, because the Accessibility API doesn't work from a sandboxed app. It can't be shipped on the Mac App Store.

## Settings and data

Settings are stored in `~/Library/Preferences/com.marco-brandt.MacSplit.plist`. The app writes nothing else.

## Icon

The source is `Icon/AppIcon.svg`. The PNGs in the asset catalog are rendered from it.
