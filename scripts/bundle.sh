#!/bin/sh
# Puts the built program into Yappa.app, so that macOS treats it as an app: its own name and permissions,
# and no Dock icon. Usage: bundle.sh <built program> <app to make>
set -eu
binary=$1
app=$2
version=$(sed -n 's/.*current = "\([^"]*\)".*/\1/p' Sources/YappaCore/Version.swift)

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/yappa"
cp Sources/yappa/Info.plist "$app/Contents/Info.plist"
cp Resources/brand/lockup-white.svg "$app/Contents/Resources/"
for key in CFBundleShortVersionString CFBundleVersion; do
    /usr/libexec/PlistBuddy -c "Add :$key string $version" "$app/Contents/Info.plist"
done
exec scripts/sign.sh "$app"
