.PHONY: hooks build run br start clean test lint fmt check numbers-library

# Public dependencies need no login, so never ask the keychain for one.
SWIFTFLAGS = --disable-keychain
SOURCES = Package.swift Sources Tests

hooks:
	pre-commit install

APP = .build/Yappa.app

# The app is a release build: S1-mini is about eight times slower in a debug one. Only the newer build
# system compiles MLX's GPU shaders, and before Xcode 27 it has to be asked for. It then also builds for Intel
# Macs unless told not to, which Yappa does not run on.
RELEASE = $(SWIFTFLAGS) -c release --build-system swiftbuild --arch arm64

build:
	swift build $(RELEASE)
	bin=$$(swift build $(RELEASE) --show-bin-path) && \
		scripts/sign.sh "$$bin/yappa" && scripts/bundle.sh "$$bin/yappa" $(APP)

# Arguments go in ARGS, for example: make br ARGS=--help
run:
	$(APP)/Contents/MacOS/yappa $(ARGS)

br: build run

# Build, stop any running service, and start the new build.
start: build
	-$(APP)/Contents/MacOS/yappa stop
	$(APP)/Contents/MacOS/yappa start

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
