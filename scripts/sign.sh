#!/bin/sh
# Signs a local build, so that macOS sees the same program after a rebuild and keeps its permissions.
# Uses SIGN_IDENTITY, else the first "Apple Development" certificate, else an ad-hoc signature.
entitlements=$(cd "$(dirname "$0")/.." && pwd)/Sources/yappa/Yappa.entitlements
identity=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning |
    awk '/"Apple Development/ { print $2; exit }')}
if [ -n "$identity" ]; then
    exec codesign --force --options runtime --timestamp --entitlements "$entitlements" \
        --identifier co.graduationlabs.yappa --sign "$identity" "$1"
else
    exec codesign --force --entitlements "$entitlements" \
        --identifier co.graduationlabs.yappa --sign - "$1"
fi
