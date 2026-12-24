<p align="center">
  <img src="docs/icon.png" width="128" alt="MacGrabber icon">
</p>

<h1 align="center">
  <img src="Resources/Branding/macgrabber-logo.png" width="520" alt="MacGrabber">
</h1>

<p align="center">
  A native macOS menu-bar app for screen captures, annotation and text recognition.<br>
  Written in Swift with AppKit — no third-party dependencies.
</p>

<p align="center">
  <img src="docs/editor.png" width="820" alt="The MacGrabber editor">
</p>

## Features

**Capture**
- Lives in the menu bar; no Dock icon until an editor window is open
- Capture a **region**, a **window**, the **entire screen** or a single display — multi-monitor setups are stitched in their real arrangement
- **Timed capture** (3, 5 or 10 seconds) to get windows in order first
- **Quick Save**: a configurable global shortcut that captures straight to a folder in your chosen format, skipping the editor — files are named `MacGrabber_2026-12-17_0001.png` with an ever-increasing number
- **Watermark** (optional): stamp a PNG or GIF logo, with transparency, in any of the four corners of every capture, with adjustable padding
- Global shortcuts that work in any app (see below)

**Edit** — everything stays movable, resizable and re-colourable until you save
- A dark editor with green controls; the Actions, Tools and Drop shadow sections fold away and stay folded
- Freehand pen and straight lines, with an optional outline
- Freehand and straight highlighter
- Rectangles, rounded rectangles and circles/ellipses: with a continuous, dotted, dashed or dash-dot line, or filled, with an optional outline and a slider for how round the corners are
- Arrows with a tapered shaft, five head sizes and an optional outline
- Text in any installed font (defaults to bold Arial), with an optional coloured outline
- Pixelate areas with an adjustable block size
- **Spotlight** an area: it stays clear, with sharp or rounded corners and an optional line in any colour, while the rest gets an adjustable grey layer, a Gaussian blur, or both
- **Numbered bullets** (1–99) that count up as you place them, with separate circle and number colours
- **Symbols**: 81 SF Symbols in six groups (Edit, Human, Devices, Connectivity, Media, Shapes), in any colour. Symbols that need a newer macOS than yours are left out
- Drop shadows with adjustable size, opacity and angle
- 5 thickness presets, 10 preset colours plus a custom colour picker
- Crop, resize the whole image, unlimited undo/redo

**Output**
- Save as **PNG, JPEG, GIF, PDF, TIFF or HEIC** with quality and scale options
- **Copy** (⌘C) the edited image and paste it into any app
- **Print** to any printer set up on the Mac
- **Text recognition (OCR)** with Apple's on-device Vision framework — nothing leaves the Mac. Copy the text or save it as TXT, RTF, PDF, ODT, DOCX, Markdown or HTML

## Requirements

### To run

| | |
|---|---|
| macOS | 13 Ventura or later (14 Sonoma or later recommended) |
| Hardware | Apple silicon or Intel (universal binary) |
| Permission | **Screen & System Audio Recording**, granted on first capture |

On macOS 14 and later MacGrabber captures in-process with ScreenCaptureKit. On macOS 13 it falls back to Apple's `screencapture` tool.

### To build

| | |
|---|---|
| macOS | 14 Sonoma or later |
| Tools | Xcode **or** just the Xcode Command Line Tools (`xcode-select --install`) |
| Swift | 5.9 or later (built in Swift 5 language mode) |

No Xcode project, Swift packages or other dependencies are needed — `build.sh` calls `swiftc` directly.

## Building

```bash
git clone https://github.com/ruckle-o/macgrabber.git
cd macgrabber
./build.sh
```

The script compiles for both Apple silicon and Intel, generates the app icon, signs the app and creates the installers in `build/`:

| File | What it is |
|---|---|
| `build/MacGrabber.app` | The app |
| `build/MacGrabber-<version>.dmg` | Disk image with an Applications shortcut and install notes |
| `build/MacGrabber-<version>.zip` | The app as a zip, as an alternative to the DMG |

### Signing

By default the app is **ad-hoc signed** with a designated requirement based on its bundle identifier, so the Screen Recording permission survives rebuilds and updates. To sign with an Apple Developer ID instead:

```bash
SIGN_ID="Developer ID Application: Your Name (TEAMID)" ./build.sh
```

Distributing outside your own Macs without Gatekeeper warnings also requires [notarising](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) the DMG with `xcrun notarytool`, which `build.sh` does not do yet.

## Installing

1. Open the DMG and drag **MacGrabber** to **Applications**.
2. The app is not notarised, so macOS blocks the first launch:
   - **macOS 15 and later:** try to open it once, then go to *System Settings › Privacy & Security* and click **Open Anyway**.
   - **macOS 13–14:** right-click MacGrabber › **Open** › **Open**.
3. Allow **Screen & System Audio Recording** in *System Settings › Privacy & Security*, then quit and reopen MacGrabber.

See [INSTALL.txt](INSTALL.txt) (also included in the DMG) for the full user guide.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌃⌥⌘4 | Capture a region (Space switches to window picking) |
| ⌃⌥⌘3 | Capture the entire screen (all displays) |
| ⌃⌥⌘5 | Capture a window |
| ⌃⌥⌘T | Capture text (OCR) — the text is also copied to the clipboard |
| ⌃⌥⌘D | Quick Save to folder (configurable in Settings) |

In the editor: **V** select · **P** pen · **L** line · **H** highlighter · **U** straight highlighter · **R** rectangle · **Q** rounded rectangle · **O** circle · **A** arrow · **T** text · **X** pixelate · **C** crop · **F** spotlight · **N** numbered bullet · **S** symbol. Hold **Shift** for 45° lines and perfect squares/circles; **⌘-click** selects an item with any tool.

## Settings

<img src="docs/settings.png" width="560" alt="MacGrabber Settings">

Open from the menu-bar icon › **Settings…** (or ⌘, in the editor) to set up:

- **Quick Save**: the folder, file format, quality, what to capture (entire screen, a region, a window you click, or the active window without clicking) and the shortcut.
- **Watermark**: a PNG or GIF (transparency is kept) stamped in one or more corners of every capture, a set number of pixels from the edges. Images larger than 200 × 200 pixels are scaled down to fit. The watermark shows in the editor and is included when you save, copy or print, and in Quick Save files; it is left out of text recognition. Images you open from a file or the clipboard are not stamped.
- **Menu bar icon**: the colour MG logo, or a simple one-colour symbol.
- **Updates**: check GitHub for a new version at launch and every 24 hours (on by default). A new version appears in the menu bar menu with a download link; nothing is installed automatically.

## Project layout

```
Sources/
  main.swift                   App entry point
  AppDelegate.swift            Menu-bar item, menus, captures, timers, Quick Save
  ScreenCapture.swift          Capture entry points; macOS 13 fallback via screencapture
  SCKCapture.swift             ScreenCaptureKit capture and the region/window selection overlay
  EditorWindowController.swift Editor window, commands, resize sheet
  CanvasView.swift             Drawing surface: tools, selection, handles, undo, crop
  Annotations.swift            Annotation types (strokes, lines, arrows, shapes, text, pixelate)
  Callouts.swift               Spotlight with its grey layer and blur, and numbered bullets
  Symbols.swift                The SF Symbols on offer, and drawing them in one colour
  Inspector.swift              The left-hand tool and style panel
  Exporter.swift               Save, copy and print
  TextRecognition.swift        OCR and the recognised-text window
  Settings.swift               Settings window, Quick Save naming, shortcut recorder
  UpdateChecker.swift          The daily check for a newer GitHub release
  Watermark.swift              The optional corner watermark
  Theme.swift                  Dark theme colours, green buttons, option bars and folding sections
  HotKeys.swift                Global shortcuts (Carbon, no Accessibility permission needed)
  Utilities.swift              Shared helpers
Sources/About.swift            The About window with the logotype
Resources/Info.plist           Bundle metadata and version
Resources/Branding/            Logotype and icon artwork
Tools/MakeIcon.swift           Builds the app icon from the icon artwork at build time
build.sh                       Build, sign and package
INSTALL.txt                    End-user install guide (copied into the DMG)
```

## Releasing a new version

1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. Update `VERSION` in `build.sh`.
3. Add an entry to [CHANGELOG.md](CHANGELOG.md).
4. Run `./build.sh` and attach the DMG and zip from `build/` to a GitHub release.

## Privacy

Captures, edits and recognised text stay on your Mac. The only network request MacGrabber makes is the update check: at launch and every 24 hours it asks GitHub's public API for the latest release number. No captures or personal data are sent, though GitHub sees your IP address, as with any web request. Switch it off in Settings › General.

## Author

Written by **Oskar Ruckle**.

## License

Copyright © 2026 Oskar Ruckle.

MacGrabber is free software: you can redistribute it and/or modify it under the terms of the
[GNU General Public License version 3](LICENSE) as published by the Free Software Foundation.
It is distributed in the hope that it will be useful, but **without any warranty**; see the license for details.
