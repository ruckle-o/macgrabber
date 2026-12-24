#!/bin/bash
# Builds MacGrabber.app (universal: Apple silicon + Intel) and MacGrabber-<version>.dmg/.zip.
# Requires Xcode or the Xcode Command Line Tools (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="MacGrabber"
VERSION="1.10.0"
MIN_MACOS="13.0"
BUILD="build"
APP="$BUILD/$APP_NAME.app"
DMG="$BUILD/$APP_NAME-$VERSION.dmg"
SIGN_ID="${SIGN_ID:--}"   # set SIGN_ID="Developer ID Application: …" to sign for distribution

SDK="$(xcrun --sdk macosx --show-sdk-path)"
rm -rf "$BUILD"
mkdir -p "$BUILD/arm64" "$BUILD/x86_64" "$BUILD/tools"

echo "▸ Compiling (arm64)…"
xcrun swiftc -O -swift-version 5 -sdk "$SDK" -target "arm64-apple-macos$MIN_MACOS" \
    Sources/*.swift -o "$BUILD/arm64/$APP_NAME"
echo "▸ Compiling (x86_64)…"
xcrun swiftc -O -swift-version 5 -sdk "$SDK" -target "x86_64-apple-macos$MIN_MACOS" \
    Sources/*.swift -o "$BUILD/x86_64/$APP_NAME"

echo "▸ Generating icon…"
xcrun swiftc -O -sdk "$SDK" Tools/MakeIcon.swift -o "$BUILD/tools/MakeIcon"
"$BUILD/tools/MakeIcon" Resources/Branding/macgrabber-icon.png "$BUILD/AppIcon.iconset"
iconutil -c icns "$BUILD/AppIcon.iconset" -o "$BUILD/AppIcon.icns"

echo "▸ Assembling $APP…"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "$BUILD/arm64/$APP_NAME" "$BUILD/x86_64/$APP_NAME" -output "$APP/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp "$BUILD/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp Resources/Branding/macgrabber-logo.png "$APP/Contents/Resources/Logo.png"
# Menu bar icon: the MG artwork, pre-shrunk so the app doesn't load the full-size file at launch.
sips -Z 128 Resources/Branding/macgrabber-icon.png --out "$APP/Contents/Resources/MenuBarIcon.png" >/dev/null
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "▸ Signing ($SIGN_ID)…"
if [ "$SIGN_ID" = "-" ]; then
    # Ad-hoc signatures normally tie macOS privacy permissions (Screen Recording) to the exact
    # build hash, so every rebuild loses the permission. An identifier-based designated
    # requirement keeps the permission valid across builds and updates.
    codesign --force --deep --sign - \
        -r='designated => identifier "app.macgrabber.MacGrabber"' "$APP"
else
    codesign --force --deep --options runtime --timestamp --sign "$SIGN_ID" "$APP"
fi
codesign --verify --verbose "$APP"

echo "▸ Building disk image…"
STAGE="$BUILD/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp "INSTALL.txt" "$STAGE/Read Me First.txt"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"

echo "▸ Building zip…"
ZIP="$BUILD/$APP_NAME-$VERSION.zip"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "✔ Done:"
echo "   App: $APP"
echo "   DMG: $DMG"
echo "   ZIP: $ZIP"
lipo -info "$APP/Contents/MacOS/$APP_NAME"
