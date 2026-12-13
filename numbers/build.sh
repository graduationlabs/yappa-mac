#!/bin/sh
# Builds YappaNumbers.xcframework.zip in .build/numbers and prints the checksum Package.swift needs.
# Needs Docker for the build and Xcode to package the result.
set -eu
cd "$(dirname "$0")"
out="$(pwd)/../.build/numbers"
rm -rf "$out"
mkdir -p "$out"

docker build --output "type=local,dest=$out/files" .
xcodebuild -create-xcframework -library "$out/files/libtext_processing_rs.a" -headers "$out/files/include" \
    -output "$out/YappaNumbers.xcframework"
cp -R "$out/files/licences" "$out/YappaNumbers.xcframework/licences"
(cd "$out" && zip -qryX YappaNumbers.xcframework.zip YappaNumbers.xcframework)

echo "$out/YappaNumbers.xcframework.zip"
echo "checksum: $(swift package compute-checksum "$out/YappaNumbers.xcframework.zip")"
