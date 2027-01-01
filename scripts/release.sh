#!/bin/bash
# Test, build, sign and publish a GitHub release from main, then install it on this Mac.
# Usage: scripts/release.sh VERSION [--new-identity]
source "$(dirname "$0")/common.sh"

version=${1:-}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $# -le 2 && ( $# -eq 1 || $2 == --new-identity ) ]] ||
    fail "usage: scripts/release.sh VERSION [--new-identity]   (for example, 0.2.0)"
tag=v$version
[[ $(git branch --show-current) == main ]] || fail "releases are made from main."
[[ -z $(git status --porcelain) ]] || fail "commit or remove local changes first."
git fetch --quiet --tags origin main
commit=$(git rev-parse HEAD)
[[ $commit == $(git rev-parse origin/main) ]] || fail "main is not in sync with GitHub."
newest=$(git tag --list 'v[0-9]*' --sort=-v:refname | head -1)
[[ -z $newest || ( $tag != "$newest" && $(printf '%s\n' "$newest" "$tag" | sort -V | tail -1) == "$tag" ) ]] ||
    fail "$tag must be newer than $newest."

app=build/release/Grabit.app
run_tests
build_app "$app" "$version"
if [[ -d $installed && -z ${2:-} ]] && ! same_identity "$installed" "$app"; then
    fail "this build has a different identity from $installed. Nothing was published.
If you expected that, run again with --new-identity and approve Screen Recording once more."
fi
(
    cd build/release
    rm -f Grabit.zip Grabit.zip.sha256
    ditto -c -k --keepParent Grabit.app Grabit.zip
    shasum -a 256 Grabit.zip > Grabit.zip.sha256
)
gh release create "$tag" build/release/Grabit.zip build/release/Grabit.zip.sha256 --repo "$repo" \
    --target "$commit" --title "Grabit $version" --generate-notes --notes-file scripts/release-notes.md
/bin/bash scripts/install.sh ${2:+"$2"} "$version"
