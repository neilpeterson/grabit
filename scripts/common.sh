# Shared by the other scripts. Source it; don't run it.
set -euo pipefail

# Some terminals on Apple silicon run under Rosetta, which breaks the build tools.
if [[ $(uname -m) == x86_64 && $(sysctl -n hw.optional.arm64 2>/dev/null || echo 0) == 1 ]]; then
    exec arch -arm64 /bin/bash "$0" "$@"
fi
cd "$(dirname "$0")/.."

repo=neilpeterson/grabit
identity_name="Grabit Self-Signed"
installed=${GRABIT_APP:-/Applications/Grabit.app}
test_app=$PWD/build/test/Grabit.app
keychain=${GRABIT_KEYCHAIN:-}

fail() { echo "Error: $*" >&2; exit 1; }

# The certificate isn't trusted by macOS, so look it up without find-identity's -v.
signing_identity() {
    security find-identity -p codesigning ${keychain:+"$keychain"} |
        awk -v name="\"$identity_name\"" 'index($0, name) { print $2; exit }'
}

requirement() { codesign -d -r- "$1" 2>/dev/null | sed -n 's/^.*designated => //p'; }

# macOS keeps Screen Recording access only while an app satisfies the signing
# requirement it was approved with. Checking first avoids the System Settings loop.
same_identity() { codesign --verify --strict --deep -R="$(requirement "$1")" "$2" 2>/dev/null; }

# build_app DESTINATION [VERSION]
build_app() {
    local identity product=build/Build/Products/Release/Grabit.app
    identity=$(signing_identity)
    [[ -n $identity ]] || fail "no '$identity_name' certificate. Run scripts/setup-signing.sh first."
    local settings=(CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= "CURRENT_PROJECT_VERSION=$(git rev-list --count HEAD)")
    [[ -z ${2:-} ]] || settings+=("MARKETING_VERSION=$2")
    xcodegen generate --quiet
    xcodebuild -quiet -scheme Grabit -configuration Release -destination 'generic/platform=macOS' \
        -derivedDataPath build build "${settings[@]}"
    rm -rf "$1"
    mkdir -p "$(dirname "$1")"
    ditto "$product" "$1"
    # A key that hasn't been approved waits on a hidden prompt, so give up after 20 seconds.
    perl -e 'alarm 20; exec @ARGV' codesign --force --options runtime --timestamp=none ${keychain:+--keychain "$keychain"} --sign "$identity" "$1" ||
        fail "signing failed. If macOS asked about a key, choose Deny, then run scripts/setup-signing.sh in Terminal."
    codesign --verify --strict --deep "$1"
    local architectures arch
    architectures=$(xcrun lipo -archs "$1/Contents/MacOS/Grabit")
    for arch in arm64 x86_64; do
        [[ " $architectures " == *" $arch "* ]] || fail "the build is missing $arch (found: $architectures)."
    done
}

run_tests() {
    xcodegen generate --quiet
    xcodebuild -quiet -scheme Grabit -derivedDataPath build test
}

running() { pgrep -f "^$1/Contents/MacOS/Grabit" || true; }

quit_grabit() {
    local app pid
    for app in "$installed" "$test_app"; do
        for pid in $(running "$app"); do kill "$pid"; done
        for _ in {1..40}; do
            [[ -n $(running "$app") ]] || continue 2
            sleep 0.25
        done
        fail "$app is still running."
    done
}

launch() {
    open "$1"
    for _ in {1..20}; do
        [[ -z $(running "$1") ]] || return 0
        sleep 0.25
    done
    fail "$1 did not start."
}
