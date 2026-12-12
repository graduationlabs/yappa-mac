.PHONY: hooks build test lint fmt check

# Public dependencies need no login, so never ask the keychain for one.
SWIFTFLAGS = --disable-keychain
SOURCES = Package.swift Sources Tests

hooks:
	pre-commit install

build:
	swift build $(SWIFTFLAGS)

test:
	swift test $(SWIFTFLAGS)

lint:
	xcrun swift format lint --strict --recursive $(SOURCES)

fmt:
	xcrun swift format --in-place --recursive $(SOURCES)

check: lint test
