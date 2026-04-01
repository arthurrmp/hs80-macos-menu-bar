APP_NAME = HS80Control
BUNDLE = $(APP_NAME).app
SWIFT_FILES = $(shell find Sources -name '*.swift')
FRAMEWORKS = -framework IOKit -framework CoreAudio -framework AppKit -framework SwiftUI

.PHONY: build clean run install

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

release:
	@mkdir -p $(BUNDLE)/Contents/MacOS
	@mkdir -p $(BUNDLE)/Contents/Resources
	swiftc $(SWIFT_FILES) \
		-o $(BUNDLE)/Contents/MacOS/$(APP_NAME) \
		$(FRAMEWORKS) \
		-target arm64-apple-macosx14.0 -target x86_64-apple-macosx14.0 \
		-parse-as-library \
		-O
	@cp Info.plist $(BUNDLE)/Contents/

clean:
	rm -rf $(BUNDLE)

run: build
	@open $(BUNDLE)

install: build
	cp -r $(BUNDLE) /Applications/
