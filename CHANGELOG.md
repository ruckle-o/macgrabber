# Changelog

All notable changes to MacGrabber are listed here.

## [1.10.0] — 2026-12-24

### Added
- Rectangle, rounded rectangle and circle/ellipse: choose a continuous, dotted, dashed or dash-dot line.
- Arrow: five head sizes, XS to XL, instead of three.
- Symbols: scissors (Edit), person (Human), server and database (Devices), filled heart and star (Shapes).

### Removed
- Symbols: the cable connector under Devices, which looked like a person.

## [1.9.0] — 2026-12-24

### Added
- **Symbols** tool (S): click to place one of 76 SF Symbols, grouped as Edit, Human, Devices, Connectivity, Media and Shapes. Any preset or custom colour, five sizes and drop shadow. Symbols that need a newer macOS than the Mac has are left out.
- Spotlight: a slider that blurs everything outside the spotlight. The grey layer can now be turned all the way off, so you can use grey, blur or both.
- Quick Save: a new **Active window** choice saves the window you are working in right away, without clicking it.

## [1.8.0] — 2026-12-23

### Added
- Rounded rectangle: a slider for the corners, from sharp to fully rounded, like the one for spotlights.
- Rectangle, rounded rectangle and circle/ellipse: a switch that fills the shape with its own colour.
- Pen, line, rectangle, rounded rectangle and circle/ellipse: an optional outline in any colour and five thicknesses, as for text, arrows and bullets.

### Changed
- Numbered bullets are twice as big at every preset size.
- The font settings of the Text tool are now above the colours.
- Picking a tool deselects an item made with a different one, so the panel always shows the options of the tool you picked.

## [1.7.0] — 2026-12-23

### Added
- Spotlight: the line around the area can be switched off, or given any of the preset colours or a custom one.

## [1.6.1] — 2026-12-23

### Changed
- Crop and Resize now sit together at the end of the Tools section, and are no longer in the Actions section.

### Fixed
- The green buttons are all the same height, with even gaps between them.

## [1.6.0] — 2026-12-23

### Added
- **Spotlight** tool (flashlight icon, F): drag around an area to keep it clear with a white border while a grey layer covers the rest of the image. Five border thicknesses, a slider for the corners (sharp to fully rounded) and one for the opacity of the grey layer. An image can have several spotlights, and each can be moved, reshaped or restyled later by clicking it; the watermark always stays on top.
- **Numbered bullet** tool (N): click to place a filled circle with a number from 1 to 99. The number counts up by itself; double-click a bullet to type another one. Separate colours for the circle and the number, five sizes, plus outline and drop shadow.
- The name of the chosen tool is shown under the tool icons.

## [1.5.0] — 2026-12-23

### Added
- MacGrabber checks GitHub for a new version at launch and every 24 hours. When there is one, the menu bar menu shows its version number and a download link. Nothing is installed automatically, and failed checks are silent.
- Setting to switch the check off (Settings › General › Updates).

## [1.4.1] — 2026-12-20

### Changed
- The Settings window uses the same green buttons and checkboxes as the editor, on the same near-black background. The shortcut field gets a green outline while it waits for a key combination.

## [1.4.0] — 2026-12-20

### Changed
- MacGrabber always uses dark mode, whatever the Mac is set to.
- New editor look: near-black panel, green softly rounded buttons, and tool and option bars where the chosen item is outlined in green.
- The Actions, Tools and Drop shadow sections can be folded; MacGrabber remembers which are folded. A folded Drop shadow section shows its state, such as "On · 45°".
- Selection handles and the window-picking highlight are green.

## [1.3.0] — 2026-12-18

### Added
- **Watermark** (optional, in Settings): stamp a PNG or GIF with transparency in any of the four corners of every capture, with padding in pixels. Watermarks are limited to 200 × 200 pixels. Shown in the editor, included when saving, copying, printing and in Quick Save; left out of text recognition.
- Setting for the menu bar icon: colour MG logo or a simple one-colour symbol.

### Changed
- The menu bar icon is now the colour MG logo by default.

## [1.2.1] — 2026-12-18

### Changed
- New app icon based on the MacGrabber "MG" artwork.
- The About window now shows the MacGrabber logotype, the version, the author and all shortcuts, including Quick Save.

## [1.2.0] — 2026-12-17

### Added
- **Settings** window (menu-bar icon › Settings…, or ⌘, in the editor).
- **Quick Save**: a configurable global shortcut (default ⌃⌥⌘D) that captures the entire screen, a region or a window straight to a folder, skipping the editor.
- Choice of Quick Save folder, file format (PNG, JPG, GIF, PDF, TIFF, HEIC) and quality.
- Quick Save file names `MacGrabber_<date>_<number>`, numbered from the highest existing file so nothing is overwritten.
- Menu items **Quick Save to Folder** and **Open Quick-Save Folder**.

## [1.1.1] — 2026-12-17

### Fixed
- Crash when the mouse moved just as a region or window selection closed.

## [1.1.0] — 2026-12-17

### Added
- Arrow head size: small, medium or large relative to the line.
- Tapered arrow shafts.
- Drop shadows on text, shapes, lines, strokes and arrows, with adjustable size, opacity and angle.
- **Written by: Oskar Ruckle** in the About window.

### Changed
- The editor toolbar moved into the left-hand panel as an **Actions** group; tool icons are larger.

## [1.0.0] — 2026-12-17

### Added
- First release: menu-bar capture of regions, windows and screens (multi-display), timed capture, the annotation editor, crop/resize/pixelate, export to PNG/JPEG/GIF/PDF/TIFF/HEIC, copy and print, and OCR.

### Fixed (during 1.0 development)
- Screen Recording permission loop caused by ad-hoc signing.
- Black captures on recent macOS, by capturing in-process with ScreenCaptureKit.
