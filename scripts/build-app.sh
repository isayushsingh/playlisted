#!/bin/bash
# Builds "build/Playlisted.app" from source.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Playlisted"
APP="build/$APP_NAME.app"

if ! command -v swift >/dev/null 2>&1; then
  echo "Swift not found. Install Apple's command line tools first:  xcode-select --install"
  exit 1
fi

echo "→ Compiling (release)…"
swift build -c release --product Playlisted
BIN="$(swift build -c release --show-bin-path)/Playlisted"

echo "→ Assembling app bundle…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Playlisted"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if command -v iconutil >/dev/null 2>&1 && [ -d Resources/AppIcon.iconset ]; then
  iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
fi
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "✓ Built $APP"
