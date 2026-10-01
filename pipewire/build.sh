#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
build="$here/build"
mkdir -p "$build"
archive="$build/pipewire-1.2.4.tar.gz"
if [[ ! -f $archive ]]; then
    curl -fLSs https://codeload.github.com/PipeWire/pipewire/tar.gz/refs/tags/1.2.4 -o "$archive"
fi
printf 'b88b9c94548128f0078dc6d376389c2447c6c324ee6dda20d9037bc77a9dd4ee  %s\n' "$archive" | sha256sum -c -
source_dir="$build/pipewire-1.2.4"
[[ ! -e $source_dir ]] || { echo 'Use a clean build directory; rename or remove the old build/pipewire-1.2.4 first.'; exit 1; }
tar -xzf "$archive" -C "$build"
patch --batch --fuzz=0 -d "$source_dir" -p1 < "$here/v4l2loopback-backport.patch"
systemd_include=${SYSTEMD_INCLUDE_DIR:-/usr/include}
[[ -f $systemd_include/systemd/sd-login.h ]] || { echo 'Install libsystemd-dev, or set SYSTEMD_INCLUDE_DIR to extracted headers.'; exit 1; }
pkg-config --exists libudev || { echo 'Install libudev-dev.'; exit 1; }
printf '#define HAVE_LIBUDEV 1\n#define HAVE_SYSTEMD 1\n' > "$build/config.h"
# The SPA API is header-only; use the exact matching source headers.
cc -shared -fPIC -O2 -D_GNU_SOURCE -I"$build" -I"$systemd_include" \
    -I"$source_dir/spa/include" \
    "$source_dir/spa/plugins/v4l2/v4l2.c" \
    "$source_dir/spa/plugins/v4l2/v4l2-source.c" \
    "$source_dir/spa/plugins/v4l2/v4l2-device.c" \
    "$source_dir/spa/plugins/v4l2/v4l2-udev.c" \
    $(pkg-config --cflags --libs libudev) -l:libsystemd.so.0 \
    -o "$build/libspa-v4l2.so"
echo "Built $build/libspa-v4l2.so"
