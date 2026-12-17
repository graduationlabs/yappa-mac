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
# Takes out the names only a debugger uses, which are about half of the program. The copy in the build
# folder keeps them.
xcrun strip -x "$app/Contents/MacOS/yappa"
# SwiftPM records the oldest macOS we run on as the SDK the program was built with, and macOS then draws it
# with that version's controls. This records the SDK that was really used.
xcrun vtool -set-build-version macos 26.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace \
    -output "$app/Contents/MacOS/yappa" "$app/Contents/MacOS/yappa"
# What the libraries load at run time, such as MLX's compiled GPU shaders.
cp -R "$(dirname "$binary")"/*.bundle "$app/Contents/Resources/"
[ -n "$(find "$app/Contents/Resources/mlx-swift_Cmlx.bundle" -name '*.metallib')" ] || {
    echo "the GPU shaders were not built, so S1-mini could not run: no .metallib in mlx-swift_Cmlx.bundle" >&2
    exit 1
}
cp Sources/yappa/Info.plist "$app/Contents/Info.plist"
cp Resources/brand/lockup-white.svg Resources/brand/bear.svg Resources/brand/wordmark-white.svg Resources/menubar.svg "$app/Contents/Resources/"
bundle_version=${version%%-*}
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $version" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $bundle_version" "$app/Contents/Info.plist"
# Compiles the Icon Composer file into the app's icon, with its default and dark appearances.
info=$(mktemp)
# Full paths: actool hands the work to a helper that stays running, and a relative path there is read from
# whichever folder first started it. The build then succeeds and the app has no icon.
resources=$(cd "$app/Contents/Resources" && pwd)
xcrun actool "$PWD/Resources/yappa.icon" --compile "$resources" --app-icon yappa \
    --platform macosx --minimum-deployment-target 26.0 --output-partial-info-plist "$info" \
    --errors --warnings --output-format human-readable-text >/dev/null
/usr/libexec/PlistBuddy -c "Merge $info" "$app/Contents/Info.plist" >/dev/null
rm "$info"
for file in yappa.icns Assets.car; do
    [ -f "$resources/$file" ] || { echo "the app icon was not built: $file is missing" >&2; exit 1; }
done
exec scripts/sign.sh "$app"
