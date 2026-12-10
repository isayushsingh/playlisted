#!/bin/bash
# Renders the full-screen player screenshots (docs/assets/player.jpg, player-light.jpg)
# from the app's own disc scene, with made-up songs and generated covers.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC=Sources/Playlisted
mkdir -p .build/render-player
swiftc -O -swift-version 5 -target arm64-apple-macos13.0 \
  scripts/render-player/main.swift \
  "$SRC/Discs/DiscScene.swift" "$SRC/Artwork.swift" "$SRC/Network.swift" "$SRC/MusicBridge.swift" "$SRC/Matching.swift" \
  -o .build/render-player/render
.build/render-player/render .build/render-player
# 2880x1800 PNGs -> 1800 px wide JPEGs (~190 KB each) for the README and website
for f in player player-light; do
  sips -Z 1800 ".build/render-player/$f.png" --out ".build/render-player/$f-small.png" >/dev/null
  sips -s format jpeg -s formatOptions 82 ".build/render-player/$f-small.png" --out "docs/assets/$f.jpg" >/dev/null
done
echo "wrote docs/assets/player.jpg, docs/assets/player-light.jpg"
