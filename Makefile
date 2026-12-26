# LittleStarMusic ("小星星樂器") — iPad keyboard and guitar for children 5 and under.
#
#   make run      build, install and launch on the simulator
#   make device   install on the connected iPad
#   make check    everything a release needs green

SHELL       := /bin/bash
PROJECT     := LittleStarMusic.xcodeproj
SCHEME      := LittleStarMusic
OUT         := build
BUNDLE_ID   := com.zeyanlin.littlestarmusic
SIMULATOR   ?= iPad mini (A17 Pro)
STORE_SIM   ?= iPad Pro 13-inch (M5)
SIM_OS      ?= 27.0
-include docs/local.mk
DESTINATION := platform=iOS Simulator,name=$(SIMULATOR),OS=$(SIM_OS)
SOURCES     := LittleStarMusic LittleStarMusicTests LittleStarMusicUITests StressTests StressUITests
ICON        := LittleStarMusic/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png
ARCHIVE     := $(OUT)/$(SCHEME).xcarchive
XCODEBUILD  := xcodebuild -quiet -project $(PROJECT) -scheme $(SCHEME) -derivedDataPath $(OUT)

.DEFAULT_GOAL := help
.PHONY: help setup generate samples art icon build run device test test-ui lint fmt check screenshots release archive ipa open clean

help: ## Show this help
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z0-9_-]+:.*?## / {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

setup: ## Install tools and the pre-push hook
	brew install xcodegen ideviceinstaller librsvg imagemagick uv
	git config core.hooksPath .githooks

generate: ## Regenerate the Xcode project from project.yml
	xcodegen generate --quiet

samples: ## Rebuild the instrument samples from their CC0 sources
	uv run --quiet tools/build_samples.py

art: ## Fetch the song pictures (Fluent Emoji, MIT)
	uv run --quiet tools/fetch_art.py

icon: ## Render the app icon and the site's copy from tools/AppIcon.svg
	rsvg-convert -w 1024 -h 1024 tools/AppIcon.svg | magick - -alpha off '$(ICON)'
	magick '$(ICON)' -resize 256x256 site/img/icon.png

build: generate ## Build for the simulator
	$(XCODEBUILD) -destination 'generic/platform=iOS Simulator' build

run: build ## Install and launch on the simulator
	xcrun simctl boot '$(SIMULATOR)' 2>/dev/null || true
	open -a Simulator
	xcrun simctl install '$(SIMULATOR)' $(OUT)/Build/Products/Debug-iphonesimulator/$(SCHEME).app
	xcrun simctl launch '$(SIMULATOR)' $(BUNDLE_ID)

device: generate ## Build Release and install on the connected iPad (PROBE=1 adds measurements)
	$(XCODEBUILD) -configuration Release -destination 'generic/platform=iOS' -allowProvisioningUpdates \
		$(if $(PROBE),SWIFT_ACTIVE_COMPILATION_CONDITIONS=PROBE) build
	ideviceinstaller $(if $(IPAD_UDID),-u $(IPAD_UDID)) install $(OUT)/Build/Products/Release-iphoneos/$(SCHEME).app

test: generate ## Unit tests
	$(XCODEBUILD) -destination '$(DESTINATION)' -only-testing:LittleStarMusicTests test

test-ui: generate ## Play through the app; screenshots go to build/ui-shots
	rm -rf $(OUT)/ui.xcresult $(OUT)/ui-shots
	$(XCODEBUILD) -destination '$(DESTINATION)' -only-testing:LittleStarMusicUITests/PlayThroughTests \
		-resultBundlePath $(OUT)/ui.xcresult test
	xcrun xcresulttool export attachments --path $(OUT)/ui.xcresult --output-path $(OUT)/ui-shots >/dev/null
	python3 -I tools/name_shots.py $(OUT)/ui-shots

screenshots: generate ## App Store screenshots (13-inch iPad, 2752x2064) → screenshots/
	rm -rf $(OUT)/store.xcresult $(OUT)/store-shots screenshots
	xcrun simctl boot '$(STORE_SIM)' 2>/dev/null || true
	xcrun simctl bootstatus '$(STORE_SIM)' -b >/dev/null
	$(XCODEBUILD) -destination 'platform=iOS Simulator,name=$(STORE_SIM),OS=$(SIM_OS)' \
		-only-testing:LittleStarMusicUITests/StoreScreenshots -resultBundlePath $(OUT)/store.xcresult test
	xcrun xcresulttool export attachments --path $(OUT)/store.xcresult --output-path $(OUT)/store-shots >/dev/null
	python3 -I tools/name_shots.py $(OUT)/store-shots
	mkdir -p screenshots/zh-Hant screenshots/en
	for f in $(OUT)/store-shots/named/store-*.png; do \
		out=screenshots/$$(basename "$$f" | sed -E 's/^store-(en|zh-Hant)-/\1\//'); \
		magick "$$f" -alpha off "$$out"; \
		size=$$(magick identify -format '%wx%h' "$$out"); \
		[[ $$size == 2752x2064 ]] || { echo "$$out is $$size, want 2752x2064"; exit 1; }; \
	done

# The last line lets .githooks/pre-push skip a tree that already passed.
lint: ## Format check (here and in pre-push, not in CI)
	xcrun swift-format lint --strict --recursive $(SOURCES)
	@git diff --quiet HEAD && git rev-parse 'HEAD^{tree}' >"$$(git rev-parse --git-path lint-ok)" || true

fmt: ## Format in place
	xcrun swift-format format --in-place --recursive $(SOURCES)

check: lint test test-ui ## Everything a release needs green

release: check archive ipa ## Check, archive and export an uploadable .ipa

archive: generate ## Archive a signed Release build
	$(XCODEBUILD) -configuration Release -destination 'generic/platform=iOS' -archivePath $(ARCHIVE) \
		-allowProvisioningUpdates archive

ipa: ## Export the .ipa from the archive
	PATH="/usr/bin:/bin:/usr/sbin:/sbin:$$PATH" xcodebuild -quiet -exportArchive -archivePath $(ARCHIVE) \
		-exportOptionsPlist exportOptions.plist -exportPath $(OUT)/export -allowProvisioningUpdates
	@echo "$(OUT)/export/$(SCHEME).ipa"

open: generate ## Open in Xcode
	open $(PROJECT)

clean: ## Remove build output
	rm -rf $(OUT)
