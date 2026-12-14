.PHONY: hooks build run br clean test lint fmt check numbers-library

# Public dependencies need no login, so never ask the keychain for one.
SWIFTFLAGS = --disable-keychain
SOURCES = Package.swift Sources Tests

hooks:
	pre-commit install

APP = .build/Yappa.app

# The app is a release build: S1-mini is about eight times slower in a debug one.
build:
	swift build $(SWIFTFLAGS) -c release
	scripts/sign.sh .build/release/yappa
	scripts/bundle.sh .build/release/yappa $(APP)

# Arguments go in ARGS, for example: make br ARGS=--help
run:
	$(APP)/Contents/MacOS/yappa $(ARGS)

br: build run

clean:
	rm -rf .build

test:
	swift test $(SWIFTFLAGS)
	scripts/sign.sh .build/debug/yappa

lint:
	xcrun swift format lint --strict --recursive $(SOURCES)

fmt:
	xcrun swift format --in-place --recursive $(SOURCES)

check: lint test

# Rebuilds the number converter in Docker. Only needed when its rules change: see numbers/README.md.
numbers-library:
	numbers/build.sh
