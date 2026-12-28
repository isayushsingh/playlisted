APP := build/Playlisted.app

.PHONY: build run install uninstall clean test test-live downloads release

build:
	./scripts/build-app.sh

run: build
	open "$(APP)"

install:
	./install.sh

uninstall:
	-pkill -x Playlisted
	rm -rf "$(HOME)/Applications/Playlisted.app"

# Unit + integration tests (no Music needed; nothing in your library is touched).
test:
	swift test

# Also read (never change) your real Music library. Needs Music open and Automation permission.
test-live:
	PLAYLISTED_LIVE_TESTS=1 swift test

# How many times the release zips were downloaded, and recent git clones (needs the gh CLI).
downloads:
	./scripts/downloads.sh

# Build the zip here and attach it to the release (when CI's Mac runners are busy).
#   make release VERSION=1.10.1 NOTES=notes.md TITLE="v1.10.1: …"
release:
	./scripts/release.sh "$(VERSION)" "$(NOTES)" "$(TITLE)"

clean:
	rm -rf .build build
