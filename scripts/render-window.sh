#!/bin/bash
# Renders the window screenshots for the README (docs/assets/window-*.png) from the app's own
# window, with made-up songs and generated covers (WindowRenderTests), light and dark.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=.build/render-window
rm -rf "$OUT" && mkdir -p "$OUT"
PLAYLISTED_RENDER="$PWD/$OUT" swift test --filter WindowRenderTests >/dev/null
for s in artists genres playlists playlist copies overview repeats details; do
  for m in light dark; do
    sips -Z 1600 "$OUT/$s-$m.png" --out "docs/assets/window-$s-$m.png" >/dev/null
  done
done
echo "wrote docs/assets/window-{artists,genres,playlists,playlist,copies,overview,repeats,details}-{light,dark}.png"
