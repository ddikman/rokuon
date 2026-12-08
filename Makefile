# Rokuon developer commands. Running `make` with no target prints this list.

.DEFAULT_GOAL := help

# Everything `swift format` covers. Derived data (build/) holds generated Swift, so it stays out of this list.
FORMAT_PATHS := Package.swift Sources Tests App/Sources scripts
DERIVED_DATA := build/DerivedData
APP_PATH := $(DERIVED_DATA)/Build/Products/Debug/Rokuon.app
# Naming the architecture avoids xcodebuild's "multiple matching destinations" warning (arm64 and x86_64 both match).
DESTINATION := platform=macOS,arch=$(shell uname -m)

.PHONY: help build test lint format project app run previews icon release-build clean

help: ## Show this list
	@echo "Usage: make <target>"
	@grep -E '^[a-zA-Z0-9_-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "} {printf "  %-14s %s\n", $$1, $$2}'

build: ## Build every package target (swift build); prints no warnings
	swift build

test: ## Run all tests (swift test)
	swift test

lint: ## Check formatting (swift format lint --strict); exits non-zero on any finding
	swift format lint --strict --recursive --parallel $(FORMAT_PATHS)

format: ## Fix formatting in place (swift format format --in-place)
	swift format format --in-place --recursive --parallel $(FORMAT_PATHS)

project: ## Regenerate App/Rokuon.xcodeproj and App/Info.plist from App/project.yml (needs XcodeGen)
	@command -v xcodegen >/dev/null || { echo "XcodeGen is not installed. Run: brew install xcodegen" >&2; exit 1; }
	cd App && xcodegen generate --spec project.yml

# Xcode prints one "appintentsmetadataprocessor ... warning: Metadata extraction skipped" line. It is harmless and
# cannot be switched off from the project (LM_FILTER_WARNINGS does not silence it).
app: ## Build the Debug app into build/DerivedData (uses the committed Xcode project)
	xcodebuild -project App/Rokuon.xcodeproj -scheme Rokuon -configuration Debug -destination '$(DESTINATION)' -derivedDataPath $(DERIVED_DATA) build

run: app ## Build the app and open it
	open $(APP_PATH)

previews: ## Render the UI preview scenes to .build/previews/*.png
	swift run PreviewRenderer .build/previews

icon: ## Regenerate the app icon set (scripts/generate-app-icon.swift)
	swift scripts/generate-app-icon.swift

# The signing settings are repeated here so that a Local.xcconfig set up for Developer ID cannot turn this into a
# signed build. The destination is this machine's architecture, as for `make app`; scripts/release.sh builds both.
release-build: ## Build the Release app, ad-hoc signed, into build/DerivedData (needs no Apple developer account)
	xcodebuild -project App/Rokuon.xcodeproj -scheme Rokuon -configuration Release -destination '$(DESTINATION)' -derivedDataPath $(DERIVED_DATA) CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build

clean: ## Remove .build and build (SwiftPM and xcodebuild output)
	rm -rf .build build
