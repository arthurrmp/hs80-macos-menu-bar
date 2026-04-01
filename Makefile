APP_NAME = HS80Control
BUNDLE = $(APP_NAME).app
SWIFT_FILES = $(shell find Sources -name '*.swift')
FRAMEWORKS = -framework IOKit -framework CoreAudio -framework AppKit -framework SwiftUI
ENTITLEMENTS = HS80Control.entitlements

# Set these for notarization (or pass on command line):
#   make release notarize DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE="hs80"
DEVELOPER_ID ?=
NOTARY_PROFILE ?=

.PHONY: build clean run install release notarize

build: $(BUNDLE)

$(BUNDLE): $(SWIFT_FILES) Info.plist
	@mkdir -p $(BUNDLE)/Contents/MacOS
	@mkdir -p $(BUNDLE)/Contents/Resources
	swiftc $(SWIFT_FILES) \
		-o $(BUNDLE)/Contents/MacOS/$(APP_NAME) \
		$(FRAMEWORKS) \
		-target arm64-apple-macosx14.0 -target x86_64-apple-macosx14.0 \
		-parse-as-library \
		-DDEBUG
	@cp Info.plist $(BUNDLE)/Contents/
	@codesign --force --sign - --entitlements $(ENTITLEMENTS) $(BUNDLE)

release:
	$(if $(DEVELOPER_ID),,$(error Set DEVELOPER_ID, e.g. DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)"))
	@mkdir -p $(BUNDLE)/Contents/MacOS
	@mkdir -p $(BUNDLE)/Contents/Resources
	swiftc $(SWIFT_FILES) \
		-o $(BUNDLE)/Contents/MacOS/$(APP_NAME) \
		$(FRAMEWORKS) \
		-target arm64-apple-macosx14.0 -target x86_64-apple-macosx14.0 \
		-parse-as-library \
		-O
	@cp Info.plist $(BUNDLE)/Contents/
	codesign --force --sign "$(DEVELOPER_ID)" --entitlements $(ENTITLEMENTS) --options runtime $(BUNDLE)

notarize: $(BUNDLE)
	$(if $(NOTARY_PROFILE),,$(error Set NOTARY_PROFILE — create one with: xcrun notarytool store-credentials "hs80" --apple-id YOU@EXAMPLE.COM --team-id TEAMID))
	ditto -c -k --keepParent $(BUNDLE) $(APP_NAME).zip
	xcrun notarytool submit $(APP_NAME).zip --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple $(BUNDLE)
	@rm $(APP_NAME).zip
	@echo "✓ $(BUNDLE) is notarized and stapled"

clean:
	rm -rf $(BUNDLE) $(APP_NAME).zip

run: build
	@open $(BUNDLE)

install: build
	cp -r $(BUNDLE) /Applications/
