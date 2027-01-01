#!/bin/bash
# Run a test build in place of the installed app, using the same Screen Recording access.
# Usage: scripts/try.sh [--done]
source "$(dirname "$0")/common.sh"

case ${1:-} in
--done)
    quit_grabit
    launch "$installed"
    echo "Back to the installed Grabit."
    exit 0 ;;
'') ;;
*) fail "usage: scripts/try.sh [--done]" ;;
esac

# Settings > About shows this, so a test build is easy to tell from a release.
version=$(plutil -extract CFBundleShortVersionString raw "$installed/Contents/Info.plist" 2>/dev/null) || version=0
build_app "$test_app.new" "$version-test"
if [[ -d $installed ]] && ! same_identity "$installed" "$test_app.new"; then
    fail "this build has a different identity from $installed, so macOS would ask for Screen Recording
access again. Install a release with scripts/install.sh --new-identity first."
fi
quit_grabit
rm -rf "$test_app"
mv "$test_app.new" "$test_app"
launch "$test_app"
echo "Test build running. Go back to the installed app with: scripts/try.sh --done"
