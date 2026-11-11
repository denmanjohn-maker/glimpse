.PHONY: build test generate app xcode clean

# xcodebuild needs full Xcode. If xcode-select points at the Command Line
# Tools (the default on many Macs), fall back to /Applications/Xcode.app.
# Permanent fix: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
DEVELOPER_DIR ?= $(shell if xcodebuild -version >/dev/null 2>&1; then xcode-select -p; else echo /Applications/Xcode.app/Contents/Developer; fi)
export DEVELOPER_DIR

build:
	swift build

test:
	swift test

# Generate App/Glimpse.xcodeproj from App/project.yml (requires: brew install xcodegen)
generate:
	xcodegen generate --spec App/project.yml --project App

# Ad-hoc signed Mac app in build/Build/Products/Release/Glimpse.app
app: generate
	xcodebuild -project App/Glimpse.xcodeproj -scheme Glimpse -configuration Release \
		-derivedDataPath build -destination 'generic/platform=macOS' \
		CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build

# Generate the project and open it in Xcode. Open THIS, not Package.swift:
# the Swift package only contains the core library, not the app target.
xcode: generate
	open App/Glimpse.xcodeproj

clean:
	rm -rf .build build dist App/Glimpse.xcodeproj
