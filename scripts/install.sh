#!/bin/bash
# Install a GitHub release in /Applications, keeping settings and Screen Recording access.
# Usage: scripts/install.sh [--new-identity] [VERSION]    (default: the latest release)
source "$(dirname "$0")/common.sh"

new_identity=
if [[ ${1:-} == --new-identity ]]; then new_identity=1; shift; fi
[[ $# -le 1 && ${1:-} != -* ]] || fail "usage: scripts/install.sh [--new-identity] [VERSION]"
if [[ -n ${1:-} ]]; then release=download/v${1#v}; else release=latest/download; fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for file in Grabit.zip Grabit.zip.sha256; do
    curl -fsSL --retry 5 --retry-all-errors -o "$work/$file" "https://github.com/$repo/releases/$release/$file" ||
        fail "couldn't download $file."
done
(cd "$work" && shasum -a 256 -c Grabit.zip.sha256 >/dev/null) || fail "the download doesn't match its checksum."
ditto -x -k "$work/Grabit.zip" "$work/app"
app=$work/app/Grabit.app
codesign --verify --strict --deep "$app" || fail "the downloaded app's signature is not valid."
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")

if [[ -d $installed && -z $new_identity ]] && ! same_identity "$installed" "$app"; then
    fail "this release is signed by a different identity from $installed. Nothing was changed.
If you expected that, run again with --new-identity and approve Screen Recording once more."
fi

quit_grabit
previous=build/previous/Grabit.app
if [[ -d $installed ]]; then
    rm -rf "$previous"
    mkdir -p "$(dirname "$previous")"
    ditto "$installed" "$previous"
    rm -rf "$installed"
fi
if ! { ditto "$app" "$installed" && codesign --verify --strict --deep "$installed"; }; then
    rm -rf "$installed"
    [[ ! -d $previous ]] || ditto "$previous" "$installed"
    fail "the install failed, so the previous version was restored."
fi
launch "$installed"
echo "Installed Grabit $version. The previous version is in $previous."
