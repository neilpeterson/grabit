#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $# -ne 0 && ( $# -ne 2 || $1 != --notarize || -z $2 ) ]]; then
    echo "Usage: $0 [--notarize KEYCHAIN_PROFILE]" >&2
    exit 2
fi

xcodegen generate
xcodebuild -quiet -scheme Grabit -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath build build
app=build/Build/Products/Release/Grabit.app
codesign --verify --strict --deep "$app"
architectures=$(xcrun lipo -archs "$app/Contents/MacOS/Grabit")
for arch in arm64 x86_64; do
    if [[ " $architectures " != *" $arch "* ]]; then
        echo "Release is missing $arch (found: $architectures)." >&2
        exit 1
    fi
done

if [[ $# -eq 0 ]]; then
    archive=build/Grabit-local.zip
else
    if ! codesign -dv --verbose=4 "$app" 2>&1 | grep '^Authority=Developer ID Application:'; then
        echo "Notarization requires a Developer ID Application signature. See README.md." >&2
        exit 1
    fi
    submission=build/Grabit-submission.zip
    ditto -c -k --keepParent "$app" "$submission"
    xcrun notarytool submit "$submission" --keychain-profile "$2" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl --assess --type execute "$app"
    archive=build/Grabit.zip
fi

ditto -c -k --keepParent "$app" "$archive"
unzip -tq "$archive"
echo "Created $archive"
