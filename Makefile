.PHONY: hooks build run br clean test lint fmt check

# Public dependencies need no login, so never ask the keychain for one.
SWIFTFLAGS = --disable-keychain
SOURCES = Package.swift Sources Tests

hooks:
	pre-commit install

build:
	swift build $(SWIFTFLAGS)
	scripts/sign.sh .build/debug/yapper

# Arguments go in ARGS, for example: make br ARGS=--help
run:
	.build/debug/yapper $(ARGS)

br: build run

clean:
	rm -rf .build

test:
	swift test $(SWIFTFLAGS)
	scripts/sign.sh .build/debug/yapper

lint:
	xcrun swift format lint --strict --recursive $(SOURCES)

fmt:
	xcrun swift format --in-place --recursive $(SOURCES)

check: lint test
