APP := build/Playlisted.app

.PHONY: build run install uninstall clean test test-live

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

clean:
	rm -rf .build build
