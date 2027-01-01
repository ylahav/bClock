#!/usr/bin/env bash
# Builds the bClock Linux installer (.deb) from the Flutter release build:
#
#   ./installer/build_deb.sh [--skip-build]
#
# --skip-build reuses the existing `flutter build linux --release`.
# Output: dist/bClock-<pubspec version>-linux-<arch>.deb
# Needs dpkg-dev and patchelf. CI runs this same script.
#
# The package needs at least the glibc and libraries of the system it was
# built on, so build on the oldest distribution to support (CI: Ubuntu 24.04).
set -euo pipefail
cd "$(dirname "$0")/.."

# shellcheck source=installer/linux/stage.sh
. installer/linux/stage.sh

arch=$(dpkg --print-architecture)
mkdir -p "$root/DEBIAN" "$root/usr/share/doc/bclock"
install -m 644 LICENSE "$root/usr/share/doc/bclock/copyright"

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
# Some libraries are only loaded at run time, so shlibdeps can't see them.
# Without EGL and GLESv2 bClock aborts at the start; without GStreamer's base
# and good plugins alarms are silent. libav is for M4A alarm files.
cat > "$root/DEBIAN/control" <<CONTROL
Package: bclock
Version: ${version/-/\~}
Architecture: $arch
Maintainer: Yair Lahav <6532627+ylahav@users.noreply.github.com>
Installed-Size: $(du -sk "$root/usr" | cut -f1)
Depends: $depends, libegl1, libgles2, gstreamer1.0-plugins-base, gstreamer1.0-plugins-good
Recommends: gstreamer1.0-libav
Section: utils
Priority: optional
Homepage: https://github.com/ylahav/bClock
Description: minimalist desktop clock
 An analog or digital clock that sizes its window to fit, with a stopwatch,
 a countdown timer, world clocks and alarms. Alarms and the timer ring while
 bClock is running, which includes when it is hidden in the tray.
CONTROL

deb=dist/bClock-$version-linux-$arch.deb
# xz, not Ubuntu's zstd default, so older dpkg versions can read it.
dpkg-deb --root-owner-group -Zxz --build "$root" "$deb" >/dev/null
echo "Installer: $deb ($(du -h "$deb" | cut -f1))"
