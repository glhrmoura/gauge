APP := build.noindex/Gauge.app
CONTENTS := $(APP)/Contents
ICONSET := build.noindex/AppIcon.iconset
SIGN_ID ?= $(shell security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development|Developer ID Application/ {print $$2; exit}')

.PHONY: app run install server clean icon

server/node_modules:
	cd server && yarn install

Resources/AppIcon.icns: Resources/AppIcon.png
	mkdir -p $(ICONSET)
	for size in 16 32 128 256 512; do \
		sips -z $$size $$size Resources/AppIcon.png --out $(ICONSET)/icon_$${size}x$${size}.png >/dev/null; \
		sips -z $$((size * 2)) $$((size * 2)) Resources/AppIcon.png --out $(ICONSET)/icon_$${size}x$${size}@2x.png >/dev/null; \
	done
	iconutil -c icns $(ICONSET) -o Resources/AppIcon.icns
	rm -r $(ICONSET)

icon:
	rm -f Resources/AppIcon.icns
	$(MAKE) Resources/AppIcon.icns

app: server/node_modules Resources/AppIcon.icns
	swift build -c release
	rm -rf $(APP)
	mkdir -p $(CONTENTS)/MacOS $(CONTENTS)/Resources/server
	cp .build/release/Gauge $(CONTENTS)/MacOS/Gauge
	cp Resources/Info.plist $(CONTENTS)/Info.plist
	cp Resources/AppIcon.icns $(CONTENTS)/Resources/AppIcon.icns
	cp -R server/src server/package.json server/node_modules $(CONTENTS)/Resources/server/
	codesign --force --deep --sign "$(or $(SIGN_ID),-)" $(APP)

run: app
	open $(APP)

install: app
	rm -rf /Applications/Gauge.app
	cp -R $(APP) /Applications/Gauge.app

server: server/node_modules
	cd server && node src/server.mjs

clean:
	rm -rf build.noindex .build
