#!/usr/bin/env bash
# Builds the bClock Linux installer for Fedora (.rpm) from the Flutter
# release build:
#
#   ./installer/build_rpm.sh [--skip-build]
#
# --skip-build reuses the existing `flutter build linux --release`.
# Output: dist/bClock-<pubspec version>-linux-<arch>.rpm
# Needs rpm-build (Debian and Ubuntu: rpm) and patchelf. CI runs this same
# script.
#
# The package needs at least the glibc of the system it was built on, so
# build on the oldest one to support (CI: Ubuntu 24.04).
set -euo pipefail
cd "$(dirname "$0")/.."

# shellcheck source=installer/linux/stage.sh
. installer/linux/stage.sh

arch=$(uname -m)
install -D -m 644 LICENSE "$root/usr/share/licenses/bclock/LICENSE"
# rpm only reads the library dependencies of files marked executable.
chmod 755 "$lib"/lib/*.so

# In an RPM version '~' sorts before the final release, and '-' isn't allowed.
# Some libraries are only loaded at run time, so rpm can't see them. Without
# EGL and GLESv2 bClock aborts at the start; without GStreamer's base and good
# plugins alarms are silent. libav is for M4A alarm files.
cat > "$work/bclock.spec" <<SPEC
# The app is built already: no debug package, and no stripping of libapp.so.
%global debug_package %{nil}
%global __os_install_post %{nil}
%global _binary_payload w7.xzdio
# The libraries in the app's own folder are its private copies.
%global __provides_exclude_from ^/usr/lib/bclock/.*\$
%global __requires_exclude ^($(cd "$lib/lib" && printf '%s\n' ./*.so | sed 's|^\./||; s|\.so$||' | paste -sd'|'))[.]so.*\$

Name: bclock
Version: ${version/-/\~}
Release: 1
Summary: Minimalist desktop clock
License: MIT
URL: https://github.com/ylahav/bClock
Requires: hicolor-icon-theme
Requires: libEGL.so.1()(64bit)
Requires: libGLESv2.so.2()(64bit)
Requires: gstreamer1-plugins-base
Requires: gstreamer1-plugins-good
Recommends: gstreamer1-plugin-libav

%description
An analog or digital clock that sizes its window to fit, with a stopwatch,
a countdown timer, world clocks and alarms. Alarms and the timer ring while
bClock is running, which includes when it is hidden in the tray.

%install
cp -a "$root/." "%{buildroot}/"

%files
/usr/bin/bclock
/usr/lib/bclock
/usr/share/applications/$app_id.desktop
/usr/share/icons/hicolor/*/apps/$app_id.png
%license /usr/share/licenses/bclock/LICENSE
SPEC

rpmbuild -bb --quiet --target "$arch" --define "_topdir $work/rpm" \
  --define '_build_id_links none' "$work/bclock.spec"

rpm=dist/bClock-$version-linux-$arch.rpm
cp "$work"/rpm/RPMS/"$arch"/*.rpm "$rpm"
echo "Installer: $rpm ($(du -h "$rpm" | cut -f1))"
