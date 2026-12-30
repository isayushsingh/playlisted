#!/bin/bash
# Build the release zip on this Mac and attach it to the GitHub release.
# For when GitHub's macOS runners are too busy to pick up the CI job.
#
#   scripts/release.sh 1.10.1 path/to/notes.md "v1.10.1: Tidy up fixes"
#
# Push the tag first (git tag v1.10.1 && git push origin v1.10.1).
# Creates the release if it doesn't exist yet, otherwise replaces its zip.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: scripts/release.sh VERSION [notes.md] [title]}"
NOTES="${2:-}"
TAG="v$VERSION"
TITLE="${3:-$TAG}"

PLIST_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
if [ "$PLIST_VERSION" != "$VERSION" ]; then
  echo "Info.plist says $PLIST_VERSION, not $VERSION. Bump it first." >&2
  exit 1
fi
if ! git ls-remote --exit-code --tags origin "refs/tags/$TAG" >/dev/null; then
  echo "Tag $TAG isn't on GitHub yet: git tag $TAG && git push origin $TAG" >&2
  exit 1
fi
if [ "$(git rev-parse HEAD)" != "$(git rev-parse "$TAG^{commit}")" ]; then
  echo "You're not on $TAG (git checkout $TAG, or move the tag)." >&2
  exit 1
fi
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "Uncommitted changes: the zip wouldn't match $TAG." >&2
  exit 1
fi

swift test
./scripts/build-app.sh
cd build
rm -f Playlisted.zip Playlisted.zip.sha256
ditto -c -k --keepParent Playlisted.app Playlisted.zip
shasum -a 256 Playlisted.zip > Playlisted.zip.sha256
cd ..

if gh release view "$TAG" >/dev/null 2>&1; then
  gh release upload "$TAG" build/Playlisted.zip build/Playlisted.zip.sha256 --clobber
  if [ -n "$NOTES" ]; then gh release edit "$TAG" --title "$TITLE" --notes-file "$NOTES"; fi
else
  ARGS=(--verify-tag --title "$TITLE")
  if [ -n "$NOTES" ]; then ARGS+=(--notes-file "$NOTES"); else ARGS+=(--generate-notes); fi
  gh release create "$TAG" build/Playlisted.zip build/Playlisted.zip.sha256 "${ARGS[@]}"
fi
echo "Done: $(cat build/Playlisted.zip.sha256)"

# Point the Homebrew cask at this release (if the tap is checked out next to this repo).
CASK="../homebrew-tap/Casks/playlisted.rb"
if [ -f "$CASK" ]; then
  SHA=$(cut -d' ' -f1 build/Playlisted.zip.sha256)
  sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
  echo "Updated $CASK → commit and push it: cd ../homebrew-tap && git commit -am \"playlisted $VERSION\" && git push"
fi
