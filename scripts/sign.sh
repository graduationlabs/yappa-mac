#!/bin/sh
# Signs a local build, so that macOS sees the same program after a rebuild and keeps its permissions.
# Uses SIGN_IDENTITY, else the first "Apple Development" certificate, else an ad-hoc signature.
identity=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning |
    awk '/"Apple Development/ { print $2; exit }')}
if [ -n "$identity" ]; then
    exec codesign --force --options runtime --timestamp --identifier co.graduationlabs.yappa --sign "$identity" "$1"
else
    exec codesign --force --identifier co.graduationlabs.yappa --sign - "$1"
fi
