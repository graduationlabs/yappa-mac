# The number converter

Yappa turns spoken numbers into digits with [text-processing-rs](https://github.com/FluidInference/text-processing-rs),
built with a cut-down set of rules ([what differs](CHANGES.md)). The built library is not kept in git: it is
attached to a release of this repository, and `Package.swift` downloads it and checks it when Yappa is built.
Building Yappa needs neither Docker nor Rust.

To change the rules:

1. Edit `trim.py` and `CHANGES.md`.
2. Run `make numbers-library` (needs Docker). It prints the zip it built and its checksum.
3. Publish the zip as a new release with its own tag, never a tag of a Yappa version, and marked
   as a pre-release so that it is not shown as the latest Yappa:
   `gh release create numbers-library-0.3.5-2 .build/numbers/YappaNumbers.xcframework.zip --prerelease`
4. Put the new address and checksum in `Package.swift`, and run `make test`.

The library is built for Apple Silicon only.
