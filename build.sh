#!/bin/bash
# Builds the Web Wallpaper macOS app.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Web Wallpaper"
APP_DIR="build/${APP_NAME}.app"
BIN_NAME="WebWallpaper"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

swiftc -O \
  -target arm64-apple-macos13.0 \
  -framework Cocoa -framework WebKit -framework ServiceManagement \
  -o "$APP_DIR/Contents/MacOS/$BIN_NAME" \
  Sources/main.swift

cp Resources/Info.plist "$APP_DIR/Contents/Info.plist"

# Ad-hoc sign so the app can keep security-scoped folder bookmarks and run stably.
codesign --force --deep --sign - "$APP_DIR" 2>/dev/null || true

echo "Built: $APP_DIR"
echo "Run with:  open \"$APP_DIR\""