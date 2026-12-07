#!/bin/bash
# Playlisted installer — builds from source and installs to ~/Applications.
#   From a clone:   ./install.sh
#   One-liner:      curl -fsSL https://raw.githubusercontent.com/YOUR_GITHUB_USERNAME/playlisted/main/install.sh | bash
set -euo pipefail

REPO="https://github.com/YOUR_GITHUB_USERNAME/playlisted.git"
APP_NAME="Playlisted"
DEST="$HOME/Applications/$APP_NAME.app"

DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
if [ -z "$DIR" ] || [ ! -f "$DIR/Package.swift" ]; then
  TMP="$(mktemp -d)"
  echo "→ Downloading source…"
  git clone --depth 1 "$REPO" "$TMP/playlisted" >/dev/null 2>&1
  DIR="$TMP/playlisted"
fi

"$DIR/scripts/build-app.sh"

echo "→ Installing to ~/Applications…"
pkill -x Playlisted 2>/dev/null || true
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$DIR/build/$APP_NAME.app" "$DEST"
open "$DEST"

echo ""
echo "✓ Playlisted is running — in your notch (Dynamic Island) or as ♪ in the menu bar."
echo "  First launch asks which you prefer; switch any time from the ⋯ menu."
echo "  When macOS asks to let it control Music, click Allow."
