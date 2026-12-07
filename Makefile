APP := build/Playlisted.app

.PHONY: build run install uninstall clean

build:
	./scripts/build-app.sh

run: build
	open "$(APP)"

install:
	./install.sh

uninstall:
	-pkill -x Playlisted
	rm -rf "$(HOME)/Applications/Playlisted.app"

clean:
	rm -rf .build build
