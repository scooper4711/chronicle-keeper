.PHONY: build test lint lint-staged hooks coverage app run install dmg appstore icon artwork adventures items simulator uitest iphone-uitest ipad-install iphone-install archive clean

build:
	swift build

test:
	swift test

lint:
	swiftlint --strict --quiet

# Lints as CI does, and fails only for the files the commit holds; the pre-commit hook runs it.
lint-staged:
	@scripts/lint-staged.sh

# Turns on the pre-commit hook in .githooks for this clone and all its worktrees.
hooks:
	git config core.hooksPath .githooks

coverage:
	scripts/coverage.sh

app:
	scripts/build-app.sh

run: app
	open "build/Chronicle Keeper.app"

# Moves the built app into /Applications, replacing an earlier copy. The build copy is unregistered and
# removed so Finder and Spotlight launch the installed one.
LSREGISTER = /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
install: app
	rm -rf "/Applications/Chronicle Keeper.app"
	ditto "build/Chronicle Keeper.app" "/Applications/Chronicle Keeper.app"
	-$(LSREGISTER) -u "build/Chronicle Keeper.app" 2>/dev/null  # Fails when it was never registered, which is fine.
	rm -rf "build/Chronicle Keeper.app"

dmg: app
	scripts/make-dmg.sh

# Builds the Mac App Store package, build/appstore/Chronicle Keeper.pkg (see scripts/build-app.sh for the variables).
appstore:
	swift package resolve
	CHANNEL=appstore scripts/build-app.sh

# Redraws Resources/AppIcon.icns from scripts/make-icon.swift.
icon:
	scripts/make-icon.sh

# Writes the Rexard art into the package's resources, from the private Artwork submodule or the full packs
# (see scripts/add-artwork.sh). The app and archive builds do this themselves.
artwork:
	scripts/add-artwork.sh

# Rewrites the table of published adventures the app ships with, from Warhorn's catalog (see scripts/update-adventures.sh).
adventures:
	scripts/update-adventures.sh

# Writes the item price list the purchase ledger searches, from pf2e.release (see scripts/import-items.sh).
items:
	scripts/import-items.sh

# Builds the iPad app and starts it in a simulator (see scripts/run-simulator.sh).
simulator:
	scripts/run-simulator.sh

# Builds the app and installs it on a connected iPad or iPhone, then starts it (see scripts/install-device.sh).
# IPAD or IPHONE names the device; without one, the first connected of that kind.
ipad-install:
	DEVICE_KIND=iPad DEVICE="$(IPAD)" scripts/install-device.sh

iphone-install:
	DEVICE_KIND=iPhone DEVICE="$(IPHONE)" scripts/install-device.sh

# Runs the UI tests in an iPad or iPhone simulator, against the demo account, with tabletop-kit's script; its header
# lists the settings, such as IPAD_SIMULATOR and ONLY. SCREENSHOT_DIR names a folder for the tests' screenshots, in
# portrait and landscape. The result bundles, with each test's screen recording, are ios/build/UITests*.xcresult. The
# packages are resolved first, so that after a kit update the script isn't the old version's.
UITESTS = .build/checkouts/tabletop-kit/scripts/run-ipad-uitests.sh
UITEST_ARGUMENTS = ios/ChronicleKeeper.xcodeproj ChronicleKeeper-iOS ChronicleKeeperUITests

# xcodebuild hands TEST_RUNNER_-prefixed variables to the test runner without the prefix.
uitest:
	swift package resolve
	TEST_RUNNER_SCREENSHOT_DIR="$(SCREENSHOT_DIR)" $(UITESTS) $(UITEST_ARGUMENTS)

iphone-uitest:
	swift package resolve
	SIMULATOR_FAMILY=iPhone RESULT_BUNDLE=ios/build/UITests-iPhone.xcresult \
		TEST_RUNNER_SCREENSHOT_DIR="$(SCREENSHOT_DIR)" $(UITESTS) $(UITEST_ARGUMENTS)

# Archives the app for the App Store and exports build/ipad/export/*.ipa, versioned from git. Upload it with
# `make testflight`.
.PHONY: ipad-archive testflight
ipad-archive:
	scripts/add-artwork.sh
	scripts/import-items.sh
	swift package resolve
	.build/checkouts/tabletop-kit/scripts/archive-ios.sh ios/ChronicleKeeper.xcodeproj ChronicleKeeper-iOS build/ipad

# Uploads the newest build (the .ipa from ipad-archive or the .pkg from appstore) to TestFlight, with this release's
# notes from the tableside-store checkout next to this repository (TABLESIDE_STORE).
TABLESIDE_STORE ?= ../tableside-store
TESTFLIGHT_NOTES = $(TABLESIDE_STORE)/chronicle-keeper/testflight/what-to-test.txt
TESTFLIGHT_BUILD ?= $(shell ls -t build/ipad/export/*.ipa build/appstore/*.pkg 2>/dev/null | head -n 1)
testflight:
	@test -f "$(TESTFLIGHT_NOTES)" || { echo "testflight failed: $(TESTFLIGHT_NOTES) not found; set TABLESIDE_STORE"; exit 1; }
	@test -n "$(TESTFLIGHT_BUILD)" || { echo "testflight failed: no build; run make ipad-archive or make appstore"; exit 1; }
	swift package resolve
	.build/checkouts/tabletop-kit/scripts/testflight.sh io.github.scooper4711.ChronicleKeeper "$(TESTFLIGHT_BUILD)" "$(TESTFLIGHT_NOTES)"

# The old name of ipad-archive.
archive: ipad-archive

clean:
	rm -rf .build build ios/build
