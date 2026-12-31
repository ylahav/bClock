#!/usr/bin/env bash
# Builds the bClock Linux installer (.deb) from the Flutter release build:
#
#   ./installer/build_deb.sh [--skip-build]
#
# --skip-build reuses the existing `flutter build linux --release`.
# Output: build/installer/bclock_<pubspec version>_<arch>.deb
# Needs dpkg-dev and patchelf. CI runs this same script.
#
# The package needs at least the glibc and libraries of the system it was
# built on, so build on the oldest distribution to support (CI: Ubuntu 24.04).
set -euo pipefail
cd "$(dirname "$0")/.."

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

arch=$(dpkg --print-architecture)
case "$arch" in
  amd64) flutter_arch=x64 ;;
  *) flutter_arch=$arch ;;
esac
bundle=build/linux/$flutter_arch/release/bundle
[ -x "$bundle/bclock" ] || {
  echo "No release build at $bundle. Run without --skip-build." >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
root=$work/root
lib=$root/usr/lib/bclock

mkdir -p "$lib" "$root/usr/bin" "$root/usr/share/applications" \
  "$root/usr/share/doc/bclock" "$root/DEBIAN"
cp -r "$bundle/." "$lib/"
ln -s ../lib/bclock/bclock "$root/usr/bin/bclock"
cp "installer/linux/$app_id.desktop" "$root/usr/share/applications/"
cp LICENSE "$root/usr/share/doc/bclock/copyright"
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

# Work out the library dependencies from the binaries themselves.
mkdir "$work/debian"
printf 'Source: bclock\n\nPackage: bclock\nArchitecture: any\n' \
  > "$work/debian/control"
elfs=("-e$lib/bclock")
for so in "$lib"/lib/*.so; do elfs+=("-e$so"); done
depends=$(cd "$work" && dpkg-shlibdeps -O --warnings=0 --ignore-missing-info \
  "-l$lib/lib" "${elfs[@]}" | sed -n 's/^shlibs:Depends=//p')
[ -n "$depends" ] || { echo 'dpkg-shlibdeps found nothing.' >&2; exit 1; }

# In a Debian version '~' sorts before the final release; '-' would sort after.
#
# GStreamer loads its plugins at run time, so shlibdeps can't see them:
# without base and good, alarms are silent. libav is for M4A alarm files.
cat > "$root/DEBIAN/control" <<CONTROL
Package: bclock
Version: ${version/-/\~}
Architecture: $arch
Maintainer: Yair Lahav <6532627+ylahav@users.noreply.github.com>
Installed-Size: $(du -sk "$root/usr" | cut -f1)
Depends: $depends, gstreamer1.0-plugins-base, gstreamer1.0-plugins-good
Recommends: gstreamer1.0-libav
Section: utils
Priority: optional
Homepage: https://github.com/ylahav/bClock
Description: minimalist desktop clock
 An analog or digital clock that sizes its window to fit, with a stopwatch,
 a countdown timer, world clocks and alarms. Alarms and the timer ring while
 bClock is running, which includes when it is hidden in the tray.
CONTROL

mkdir -p build/installer
deb=build/installer/bclock_${version}_${arch}.deb
# xz, not Ubuntu's zstd default, so older dpkg versions can read it.
dpkg-deb --root-owner-group -Zxz --build "$root" "$deb" >/dev/null
echo "Installer: $deb ($(du -h "$deb" | cut -f1))"
