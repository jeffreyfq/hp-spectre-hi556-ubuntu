#!/bin/bash
# Build in a temporary tree. No sudo, system installation or vendor binaries.
set -euo pipefail
umask 022
cd -- "$(dirname -- "$0")"
kernel=7.0.0-48-generic
[[ $(uname -r) == "$kernel" && $(dpkg --print-architecture) == amd64 ]]
out=$(realpath -m "${1:-dist}")
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
root="$work/package"
lib="$root/usr/lib/hp-hi556-camera"
doc="$root/usr/share/doc/hp-hi556-camera"
mkdir -p "$lib" "$doc" "$root/DEBIAN" "$root/usr/bin"
cp Makefile hi556.c "$work/"
make -s -C "$work" KCFLAGS="-fdebug-prefix-map=$work=."
strip --strip-debug -o "$lib/hi556.ko" "$work/hi556.ko"
[[ $(modinfo -F srcversion "$lib/hi556.ko") == 2313631B391A80AE6F270C5 ]]
[[ $(modinfo -F vermagic "$lib/hi556.ko") == "$kernel "* ]]
install -m 0644 Makefile hi556.c dkms.conf install.sh preflight.py check-webcam.py relay.py packages.sha256 "$lib/"
install -m 0755 hp-hi556-setup "$root/usr/bin/"
install -m 0644 README.md CHANGES.md hi556-startup-delay.patch build-deb.sh "$doc/"
install -m 0644 LICENSE "$doc/copyright"
cat > "$root/DEBIAN/control" <<'CONTROL'
Package: hp-hi556-camera
Version: 7.0.14.1-1
Section: contrib/video
Priority: optional
Architecture: amd64
Maintainer: Jeffrey Queisser <jeffreyfq@users.noreply.github.com>
Depends: python3, bash, dkms, build-essential, kmod, udev, systemd, linux-headers-7.0.0-48-generic, v4l2-relayd, v4l-utils, gstreamer1.0-tools, gstreamer1.0-plugins-base, gstreamer1.0-plugins-good, gstreamer1.0-pipewire, pipewire-bin, ca-certificates
Homepage: https://github.com/jeffreyfq/hp-spectre-hi556-ubuntu
Description: HI556 webcam trial and DKMS setup for HP Spectre 16-f1xxx
 Requires board 891D, Ubuntu 26.04, kernel 7.0.0-48-generic, existing
 IPU6EP relay and loopback camera. Run hp-hi556-setup check first.
 The trial module is unsigned. Intel packages are downloaded separately.
 Use sudo hp-hi556-setup undo before removing an activated installation.
CONTROL
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-1797724800}
dpkg-deb --root-owner-group -Zxz --build "$root" "$out/"
cd "$out"
deb=hp-hi556-camera_7.0.14.1-1_amd64.deb
sha256sum "$deb" > "$deb.sha256"
