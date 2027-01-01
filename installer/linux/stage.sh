# shellcheck shell=bash
# Shared by build_deb.sh and build_rpm.sh, which source it from the repository
# root with their own arguments: builds bClock and lays out the files to
# install under $root. Sets $version, $work (temporary), $root and $lib.
# Needs patchelf.

app_id=io.github.ylahav.bclock # APPLICATION_ID in linux/CMakeLists.txt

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

$skip_build || flutter build linux --release

case "$(uname -m)" in
  x86_64) flutter_arch=x64 ;;
  aarch64) flutter_arch=arm64 ;;
  *) echo "Flutter has no Linux build for $(uname -m)." >&2; exit 1 ;;
esac
bundle=build/linux/$flutter_arch/release/bundle
[ -x "$bundle/bclock" ] || {
  echo "No release build at $bundle. Run without --skip-build." >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
root=$work/root
lib=$root/usr/lib/bclock

mkdir -p "$lib" "$root/usr/bin" "$root/usr/share/applications" dist
cp -r "$bundle/." "$lib/"
ln -s ../lib/bclock/bclock "$root/usr/bin/bclock"
cp "installer/linux/$app_id.desktop" "$root/usr/share/applications/"
for px in 16 32 64 128 256 512; do
  dir=$root/usr/share/icons/hicolor/${px}x${px}/apps
  mkdir -p "$dir"
  cp "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$px.png" \
    "$dir/$app_id.png"
done

# Some plugin libraries keep a search path into the build machine's folders.
for so in "$lib"/lib/*.so; do
  # shellcheck disable=SC2016 # $ORIGIN is for the loader, not the shell
  if [ -n "$(patchelf --print-rpath "$so")" ]; then
    patchelf --set-rpath '$ORIGIN' "$so"
  fi
done

find "$root" -type d -exec chmod 755 {} +
find "$root" -type f -exec chmod 644 {} +
chmod 755 "$lib/bclock"
