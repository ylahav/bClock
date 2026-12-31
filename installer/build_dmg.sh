#!/usr/bin/env bash
# Builds the bClock macOS installer (.dmg) from the Flutter release build:
#
#   ./installer/build_dmg.sh [--skip-build]
#
# --skip-build reuses the existing `flutter build macos --release`.
# Output: build/installer/bClock_<pubspec version>.dmg, which opens to
# bClock.app next to an Applications shortcut. CI runs this same script.
#
# The app is only ad-hoc signed: there is no Apple Developer ID yet, so
# macOS blocks the first launch until the user allows it.
set -euo pipefail
cd "$(dirname "$0")/.."

skip_build=false
case "${1:-}" in
  '') ;;
  --skip-build) skip_build=true ;;
  *) echo "Usage: $0 [--skip-build]" >&2; exit 2 ;;
esac

# Version from pubspec.yaml, with any test suffix (1.3.0-rc.1); the build
# number after '+' is dropped.
version=$(sed -nE 's/^version:[[:space:]]*([0-9][0-9A-Za-z.-]*).*/\1/p' pubspec.yaml)
[ -n "$version" ] || { echo 'No version found in pubspec.yaml.' >&2; exit 1; }

$skip_build || flutter build macos --release

app=build/macos/Build/Products/Release/bClock.app
[ -d "$app" ] || {
  echo "No release build at $app. Run without --skip-build." >&2; exit 1; }

# Apple silicon refuses to run an app whose signature is broken or missing.
codesign --verify --deep --strict "$app"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/bClock"
ditto "$app" "$work/bClock/bClock.app"
ln -s /Applications "$work/bClock/Applications"

mkdir -p build/installer
dmg=build/installer/bClock_$version.dmg
# hdiutil sometimes fails with "Resource busy" on CI; try a few times.
for attempt in 1 2 3; do
  if hdiutil create -volname bClock -srcfolder "$work/bClock" -fs HFS+ \
    -format UDZO -ov "$dmg"; then
    break
  fi
  [ "$attempt" -lt 3 ] || { echo 'hdiutil failed.' >&2; exit 1; }
  sleep 5
done
hdiutil verify -quiet "$dmg"
echo "Installer: $dmg ($(du -h "$dmg" | cut -f1))"
