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
# Icon: with Xcode 26+, compile the macOS 26 icon (light + dark) into Assets.car plus an .icns for
# older macOS. With only the command line tools, fall back to the classic light .icns.
if xcrun --find actool >/dev/null 2>&1 && \
   xcrun actool Resources/AppIcon.icon --compile "$APP/Contents/Resources" --platform macosx \
     --minimum-deployment-target 13.0 --app-icon AppIcon \
     --output-partial-info-plist build/icon-partial.plist >/dev/null 2>&1 && \
   [ -f "$APP/Contents/Resources/Assets.car" ]; then
  echo "→ Icon: light + dark (Assets.car)"
elif command -v iconutil >/dev/null 2>&1 && [ -d Resources/AppIcon.iconset ]; then
  iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
  echo "→ Icon: classic .icns (install Xcode 26 for the dark-mode icon)"
fi
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "✓ Built $APP"
